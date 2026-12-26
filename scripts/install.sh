#!/bin/bash
# 在目标卷准备并验证新版本。如果启动失败，恢复原来的应用。
set -euo pipefail
cd "$(dirname "$0")/.."
APP=/Applications/HoldQuit.app
PATTERN='^/Applications/HoldQuit[.]app/Contents/MacOS/HoldQuit( |$)'

# 避免两次安装同时移动同一个应用。文件描述符在脚本结束时释放。
mkdir -p dist
exec 9>dist/.install.lock
lockf -t 30 9
STAGE=$(mktemp -d /Applications/.HoldQuit.XXXXXXXX)
NEW="$STAGE/HoldQuit.app"
OLD="$STAGE/previous"
was_running=false
replacing=false

running() { pgrep -f "$PATTERN" >/dev/null; }

stop_app() {
  if running; then
    pkill -f "$PATTERN" || true
    for _ in {1..50}; do
      if ! running; then return 0; fi
      sleep 0.1
    done
    return 1
  fi
}

cleanup() {
  local status=$?
  if $replacing; then
    if [[ ! -e "$NEW" && -e "$APP" ]]; then
      stop_app || true
      mv "$APP" "$NEW" || { echo "请检查 $STAGE 中的备份" >&2; exit 1; }
    fi
    if [[ -e "$OLD" ]]; then
      mv "$OLD" "$APP" || { echo "请从 $OLD 恢复旧版" >&2; exit 1; }
    fi
    if $was_running && ! running; then open "$APP" || true; fi
  fi
  rm -rf "$STAGE"
  exit "$status"
}
trap cleanup EXIT
trap 'exit 1' INT TERM HUP

HOLDQUIT_BUILD_DIR="$STAGE" scripts/build.sh
codesign --verify --strict "$NEW"
if running; then was_running=true; fi
replacing=true
stop_app
if [[ -e "$APP" ]]; then mv "$APP" "$OLD"; fi
mv "$NEW" "$APP"
open "$APP"
for _ in {1..50}; do
  if running; then
    sleep 1
    if running; then
      replacing=false
      echo "已安装 $APP"
      exit 0
    fi
  fi
  sleep 0.1
done
echo "新版未能正常启动，正在回滚" >&2
exit 1
