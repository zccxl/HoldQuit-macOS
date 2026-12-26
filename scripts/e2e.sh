#!/bin/bash
# 端到端测试，约 30 秒，期间会占用前台，等键盘鼠标空闲后才开始。按键用 ⌘F20，只对测试应用生效。
# 终端需要有辅助功能权限。截图和日志在 dist/e2e/。
set -euo pipefail
cd "$(dirname "$0")/.."
OUT=dist/e2e
FIXTURE="$OUT/HQFixture.app"
rm -rf "$OUT"
mkdir -p "$FIXTURE/Contents/MacOS"

scripts/build.sh --dev >/dev/null &
swiftc -swift-version 5 -o "$FIXTURE/Contents/MacOS/HQFixture" scripts/e2e/Fixture.swift &
swiftc -swift-version 5 -o "$OUT/driver" scripts/e2e/Driver.swift &
for job in $(jobs -p); do wait "$job"; done
/usr/libexec/PlistBuddy -c 'Add :CFBundleIdentifier string com.holdquit.fixture' \
  -c 'Add :CFBundleExecutable string HQFixture' -c 'Add :CFBundleName string 测试应用' \
  -c 'Add :CFBundlePackageType string APPL' "$FIXTURE/Contents/Info.plist" >/dev/null
codesign --force --sign - "$FIXTURE" 2>/dev/null

LOG="$HOME/Library/Logs/HoldQuit Dev.log"
if [[ -f "$LOG" ]]; then mv "$LOG" "$OUT/previous.log"; fi
PID=
trap '[[ -n "$PID" ]] && kill $PID 2>/dev/null; pkill -f "$PWD/$FIXTURE/Contents/MacOS/HQFixture" || true; if [[ -e "$OUT/previous.log" ]]; then mv "$OUT/previous.log" "$LOG"; fi' EXIT

ready() { grep -c '状态：' "$LOG" 2>/dev/null || true; }

run() {
  if [[ "$STATUS" == 2 ]]; then return; fi
  local before; before=$(ready)
  local enabled=YES excluded='(com.apple.finder)'
  case "${1:-}" in
    --paused) enabled=NO ;;
    --excluded) excluded='(com.holdquit.fixture)' ;;
  esac
  HOLDQUIT_TEST_KEYCODE=90 HOLDQUIT_TEST_TARGET=com.holdquit.fixture \
    "dist/HoldQuit Dev.app/Contents/MacOS/HoldQuit" -HoldQuit.enabled "$enabled" \
      -HoldQuit.settingsVersion 2 -HoldQuit.holdDuration 0.3 -HoldQuit.excludedBundleIDs "$excluded" \
      -HoldQuit.effectStyle shatter -HoldQuit.appEffects '{"com.holdquit.fixture" = orbit;}' &
  PID=$!
  for _ in $(seq 50); do
    if [[ "$(ready)" != "$before" ]]; then break; fi
    sleep 0.1
  done
  sleep 0.2
  "$OUT/driver" "$PWD/$FIXTURE" "$PWD/$OUT" "$PID" "$@" || STATUS=$?
  kill $PID; wait $PID 2>/dev/null || true
  PID=
}

STATUS=0
if [[ $# -gt 0 ]]; then
  run "$@"
else
  run
  run --excluded
  run --practice
  run --paused
fi
mv "$LOG" "$OUT/HoldQuit.log"
if [[ $# == 0 && $STATUS == 0 ]]; then
  if grep -q '动画 #.* · orbit' "$OUT/HoldQuit.log" && grep -q '动画 #.* · shatter' "$OUT/HoldQuit.log"; then
    echo "✓ 测试应用使用星轨，设置窗口试按使用默认碎裂"
  else
    echo "✗ 没有检测到应用专属动画和默认动画"
    STATUS=1
  fi
fi
if grep -A8 "动画初始化失败" "$OUT/HoldQuit.log"; then echo "✗ 着色器没有编译成功"; STATUS=1; fi
exit $STATUS
