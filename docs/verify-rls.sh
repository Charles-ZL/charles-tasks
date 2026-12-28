#!/usr/bin/env bash
# ============================================================
# RLS 加固效果验证脚本
#
# 用法：bash verify-rls.sh
#
# 判定标准：
#   读取返回 401/403              →  ✓ 加固已生效（完全拦截）
#   读取返回 200 但内容为 []       →  ✓ 加固已生效（行级过滤，看不到数据）
#   读取返回 200 且有数据          →  ✗ 加固未生效
#   写入返回 401 + RLS 报错        →  ✓ 加固已生效（写操作被拒）
# ============================================================

KEY="sb_publishable_kYUKIaSPgs0lgW49ZLdOWw_TUnyrahS"
BASE="https://wfmlhlrrxdbyhkfydvwi.supabase.co/rest/v1"
PROBE_ID="__rls_verify_probe__"

echo "═══════════════════════════════════════════════════"
echo "  RLS 加固验证"
echo "═══════════════════════════════════════════════════"
echo ""

# ------------------------------------------------------------
# 检测 1：匿名读取（攻击者视角）
# ------------------------------------------------------------
READ_CODE=$(curl -s -o /tmp/rls_read.txt -w '%{http_code}' --max-time 20 \
  -H "apikey: ${KEY}" \
  -H "Authorization: Bearer ${KEY}" \
  "${BASE}/app_state?id=eq.main&select=id")
READ_BODY=$(head -c 200 /tmp/rls_read.txt)

echo "【1】匿名读取 app_state"
echo "    HTTP: ${READ_CODE}"
echo "    响应: ${READ_BODY}"
echo ""

# ------------------------------------------------------------
# 检测 2：匿名写入（用可自清理的标记行）
# ------------------------------------------------------------
WRITE_CODE=$(curl -s -o /tmp/rls_write.txt -w '%{http_code}' --max-time 20 -X POST \
  -H "apikey: ${KEY}" \
  -H "Authorization: Bearer ${KEY}" \
  -H "Content-Type: application/json" \
  -H "Prefer: return=representation" \
  -d "{\"id\":\"${PROBE_ID}\",\"data\":{\"probe\":true}}" \
  "${BASE}/app_state")
WRITE_BODY=$(head -c 200 /tmp/rls_write.txt)

echo "【2】匿名写入 app_state"
echo "    HTTP: ${WRITE_CODE}"
echo "    响应: ${WRITE_BODY}"

# 若意外写入成功，立即清理
CLEANED=""
if [ "$WRITE_CODE" = "201" ]; then
  curl -s -o /dev/null --max-time 15 -X DELETE \
    -H "apikey: ${KEY}" -H "Authorization: Bearer ${KEY}" \
    "${BASE}/app_state?id=eq.${PROBE_ID}"
  CLEANED="（已自动清理测试行）"
fi
echo ""

# ------------------------------------------------------------
# 结论
# ------------------------------------------------------------
echo "═══════════════════════════════════════════════════"

READ_OK=0
WRITE_OK=0

# 读取判定
case "$READ_CODE" in
  401|403)
    READ_OK=1 ;;
  200)
    # 200 但内容为空数组 → 行级过滤生效，看不到数据也算加固成功
    if echo "$READ_BODY" | grep -q '^\[\]'; then
      READ_OK=1
    fi ;;
esac

# 写入判定
case "$WRITE_CODE" in
  401|403) WRITE_OK=1 ;;
  400|409)
    # 400 也可能是 RLS 拒绝（PostgREST 对写操作的拒绝形式不一）
    if echo "$WRITE_BODY" | grep -qi "row-level security\|policy"; then
      WRITE_OK=1
    fi ;;
esac

if [ "$READ_OK" = "1" ] && [ "$WRITE_OK" = "1" ]; then
  echo "  ✅ 加固已生效"
  echo ""
  echo "  读取：匿名看不到数据"
  echo "  写入：匿名操作被 RLS 拒绝"
  echo "  → 只有登录后的你才能读写 ${CLEANED}"
  echo ""
  echo "  剩下几件事："
  echo "   1. GitHub Secrets 的 SUPABASE_KEY 换成 service_role key"
  echo "      （RLS 收紧后 publishable key 查不到数据，保活需要 service_role）"
  echo "   2. 删除前端过渡代码：verifyLocalFallback() 与 LOCAL_FALLBACK_* 常量"
  echo "   3. 旧密码 Charles#001 已公开过，建议不再使用"
elif [ "$READ_OK" = "1" ]; then
  echo "  ⚠️  读取已受保护，但写入判定不明确（HTTP ${WRITE_CODE}）"
  echo ""
  echo "  响应: ${WRITE_BODY}"
  echo "  若响应含 'row-level security' 则写入同样被拦截"
  echo "  建议在 SQL Editor 确认策略列表只有一行："
  echo "    select policyname, cmd, roles from pg_policies where tablename = 'app_state';"
else
  echo "  ❌ 加固尚未生效"
  echo ""
  echo "  匿名仍能读取数据（HTTP ${READ_CODE}，响应 ${READ_BODY}）"
  echo ""
  echo "  请回到 Supabase Dashboard → SQL Editor"
  echo "  执行 docs/01-rls-hardening.sql 的第 2 段。"
  echo ""
  echo "  常见原因："
  echo "   · 只执行了备份段，忘了执行第 2 段的 create policy"
  echo "   · YOUR_EMAIL 没替换干净，导致策略创建失败"
  echo "   · 还有残留策略（用第 3 段的 pg_policies 查询确认）"
fi
echo "═══════════════════════════════════════════════════"
