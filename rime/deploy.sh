#!/bin/bash
# 重新部署 Rime（鼠须管），等部署完成后再退出。
# 用法：rime/deploy.sh            部署（等于菜单里的「重新部署」）
#       rime/deploy.sh --restart  先退出 Squirrel 进程再启动，然后部署；部署后行为仍不对时用
set -euo pipefail

SQUIRREL_APP="/Library/Input Methods/Squirrel.app"
SQUIRREL="$SQUIRREL_APP/Contents/MacOS/Squirrel"
RIME_DIR="$HOME/Library/Rime"
TIMEOUT=120

last_build_time() {
  awk '/last_build_time:/ {print $2}' "$RIME_DIR/user.yaml" 2>/dev/null || true
}

if [[ "${1:-}" == "--restart" ]]; then
  echo "quit Squirrel"
  "$SQUIRREL" --quit || true
  while pgrep -qf "$SQUIRREL"; do sleep 0.5; done
  open "$SQUIRREL_APP"
  until pgrep -qf "$SQUIRREL"; do sleep 0.5; done
  echo "Squirrel started (pid $(pgrep -f "$SQUIRREL"))"
fi

before=$(last_build_time)
"$SQUIRREL" --reload
echo "deploying..."

for ((i = 1; i <= TIMEOUT * 2; i++)); do
  sleep 0.5
  after=$(last_build_time)
  if [[ -n "$after" && "$after" != "$before" ]]; then
    echo "deployed in $((i / 2))s, last_build_time=$after ($(date -r "$after" '+%F %T'))"
    exit 0
  fi
  # 刚启动的 Squirrel 还没开始监听时会漏掉 --reload，每 5 秒重发一次
  if ((i % 10 == 0)); then "$SQUIRREL" --reload; fi
done

echo "timeout: last_build_time not updated after ${TIMEOUT}s (still $before)" >&2
exit 1
