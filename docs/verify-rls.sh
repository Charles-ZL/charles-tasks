#!/usr/bin/env bash
# ============================================================
# RLS 加固效果验证脚本
#
# 用法：bash verify-rls.sh
#
# 判定标准：
#   匿名访问 app_state 返回 401/403  →  ✓ 加固已生效（安全）
#   匿名访问 app_state 返回 200       →  ✗ 加固未生效（仍可被读取）
# ============================================================

KEY="sb_publishable_kYUKIaSPgs0lgW49ZLdOWw_TUnyrahS"
BASE="https://wfmlhlrrxdbyhkfydvwi.supabase.co/rest/v1"

echo "═══════════════════════════════════════════════════"
echo "  RLS 加固验证"
echo "═══════════════════════════════════════════════════"
echo ""

# 1) 匿名读取（关键检测项）
CODE=$(curl -s -o /tmp/rls_body.txt -w '%{http_code}' --max-time 20 \
  -H "apikey: ${KEY}" \
  -H "Authorization: Bearer ${KEY}" \
  "${BASE}/app_state?id=eq.main&select=id")

echo "【1】匿名读取 app_state（攻击者视角）"
echo "    HTTP 状态码: ${CODE}"
echo "    响应: $(head -c 200 /tmp/rls_body.txt)"
echo ""

# 2) 数据完整性确认
echo "【2】数据完整性"
ROW=$(curl -s --max-time 20 -H "apikey: ${KEY}" -H "Authorization: Bearer ${KEY}" \
  "${BASE}/app_state?id=eq.main&select=id" 2>/dev/null)
if [ -n "$ROW" ] && echo "$ROW" | grep -q "main"; then
  echo "    ✓ 数据仍在（id=main 存在）"
  echo "    注意：加固后匿名将读不到数据，这一步是在策略尚未收紧时执行的"
else
  echo "    · 匿名读不到数据（可能已加固，或数据异常）"
  echo "      如需确认数据完整，请在登录状态下打开页面查看任务数是否为 66"
fi
echo ""

# 3) 结论
echo "═══════════════════════════════════════════════════"
case "$CODE" in
  401|403)
    echo "  ✅ 加固已生效"
    echo ""
    echo "  匿名访问已被拒绝（${CODE}）。"
    echo "  现在只有登录后的指定用户才能读取数据。"
    echo ""
    echo "  接下来可以做的："
    echo "   1. 在 GitHub Secrets 把 SUPABASE_KEY 换成 service_role key"
    echo "      （RLS 收紧后，publishable key 已无法查询，保活任务需要 service_role）"
    echo "   2. 删除前端过渡代码：verifyLocalFallback() 与 LOCAL_FALLBACK_* 常量"
    echo "   3. 旧密码 Charles#001 已公开过，建议不再使用"
    ;;
  200)
    echo "  ❌ 加固尚未生效"
    echo ""
    echo "  匿名仍能读取数据。回到 Supabase Dashboard → SQL Editor"
    echo "  执行 docs/01-rls-hardening.sql 的主脚本段。"
    echo ""
    echo "  常见原因："
    echo "   · 只执行了第一步的查询语句，忘了执行主脚本"
    echo "   · PLACEHOLDER_UUID 没替换干净，导致策略创建失败"
    echo "   · 还有其他残留策略（用脚本第三步的 pg_policies 查询确认）"
    ;;
  *)
    echo "  ⚠️  状态异常（${CODE}）"
    echo "  请检查网络，或确认项目是否又被暂停"
    ;;
esac
echo "═══════════════════════════════════════════════════"
