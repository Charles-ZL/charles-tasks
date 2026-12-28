#!/usr/bin/env bash
# Supabase 项目状态实时检测
# 用法: bash check-supabase.sh
# 连续检测 5 分钟（每 10 秒一次），一旦恢复立即通知

REF="wfmlhlrrxdbyhkfydvwi"
HOST="${REF}.supabase.co"
KEY="sb_publishable_kYUKIaSPgs0lgW49ZLdOWw_TUnyrahS"
IP="104.18.38.10"   # Supabase 平台网关 IP，用于绕过 DNS 直接问平台项目状态

echo "═══════════════════════════════════════════════"
echo "  Supabase 项目状态检测: ${REF}"
echo "  间隔 10 秒，共检测 5 分钟"
echo "═══════════════════════════════════════════════"
echo ""

check_once() {
  # 1) DNS 是否已恢复
  dns_status=$(curl -s --max-time 10 "https://dns.google/resolve?name=${HOST}&type=A" \
    | python -c "import json,sys; print(json.load(sys.stdin).get('Status'))" 2>/dev/null)

  # 2) 平台是否还报 paused（绕过 DNS 直连网关问项目状态）
  platform_msg=$(curl -s --max-time 12 --noproxy '*' \
    --resolve "${HOST}:443:${IP}" \
    "https://${HOST}/rest/v1/" 2>/dev/null | head -c 120)

  # 3) 实际接口能否取数
  api_code=$(curl -s -o /dev/null -w "%{http_code}" --max-time 12 \
    -H "apikey: ${KEY}" -H "Authorization: Bearer ${KEY}" \
    "https://${HOST}/rest/v1/app_state?id=eq.main&select=data" 2>/dev/null)

  echo "[$(date '+%H:%M:%S')] DNS=${dns_status}  API=${api_code}"
  if [ -n "$platform_msg" ]; then echo "           平台: ${platform_msg}"; fi

  # 判定恢复成功：DNS 有解析 且 API 返回 2xx
  if [ "$dns_status" = "0" ] && [ "${api_code:0:1}" = "2" ]; then
    return 0    # 已恢复
  fi
  return 1        # 尚未恢复
}

for i in $(seq 1 30); do
  if check_once; then
    echo ""
    echo "═══════════════════════════════════════════════"
    echo "  ✅ 项目已恢复！DNS 正常，接口返回 2xx"
    echo "═══════════════════════════════════════════════"
    echo ""
    echo "现在可以打开 https://charles-zl.github.io/charles-tasks/ 验证。"
    exit 0
  fi
  [ $i -lt 30 ] && sleep 10
done

echo ""
echo "═══════════════════════════════════════════════"
echo "  ⏱️  5 分钟内未检测到恢复"
echo "  请回到 Dashboard 确认 Restore 是否成功点击"
echo "═══════════════════════════════════════════════"
exit 1
