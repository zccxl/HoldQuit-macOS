#!/bin/bash
# 编译并打包到 dist/。
#   scripts/build.sh         正式版 HoldQuit.app
#   scripts/build.sh --universal  正式版，苹果芯片和 Intel 通用
#   scripts/build.sh --dev   调试版 HoldQuit Dev.app，带测试开关，设置和日志与正式版分开
set -euo pipefail
cd "$(dirname "$0")/.."

NAME="HoldQuit" CONFIG=release ARGS=(-c release)
case "${1:-}" in
  --dev) NAME="HoldQuit Dev" CONFIG=debug ARGS=(-c debug) ;;
  --universal) ARGS+=(--arch arm64 --arch x86_64) ;;
esac

swift build "${ARGS[@]}" --product HoldQuit -Xlinker -rpath -Xlinker @executable_path/../Frameworks
OUT_DIR=${HOLDQUIT_BUILD_DIR:-dist}
mkdir -p "$OUT_DIR"
STAGE=$(mktemp -d "$OUT_DIR/.build.XXXXXXXX")
trap 'rm -rf "$STAGE"' EXIT
APP="$STAGE/$NAME.app"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp "$(swift build "${ARGS[@]}" --show-bin-path)/HoldQuit" "$APP/Contents/MacOS/HoldQuit"
SPARKLE=.build/artifacts/sparkle/Sparkle
mkdir -p "$APP/Contents/Frameworks"
ditto "$SPARKLE"/Sparkle.xcframework/macos-*/Sparkle.framework "$APP/Contents/Frameworks/Sparkle.framework"
cp "$SPARKLE/LICENSE" "$APP/Contents/Resources/Sparkle-LICENSE.txt"
cp Resources/Info.plist "$APP/Contents/Info.plist"
cp Resources/AppIcon.icns "$APP/Contents/Resources/"
cp docs/community/catalog.json "$APP/Contents/Resources/community.json"
cp LICENSE "$APP/Contents/Resources/LICENSE.txt"
for effect in Resources/Effects/*/effect.json; do
  folder=$(basename "$(dirname "$effect")")
  mkdir -p "$APP/Contents/Resources/Effects/$folder"
  cp "$effect" "$APP/Contents/Resources/Effects/$folder/"
done

if [[ "$CONFIG" == debug ]]; then
  plutil -replace CFBundleURLTypes.0.CFBundleURLSchemes.0 -string holdquit-dev "$APP/Contents/Info.plist"
  plutil -replace CFBundleIdentifier -string com.holdquit.app.dev "$APP/Contents/Info.plist"
  plutil -replace CFBundleName -string "$NAME" "$APP/Contents/Info.plist"
  plutil -replace CFBundleDisplayName -string "$NAME" "$APP/Contents/Info.plist"
else
  # 发布包移除带本机绝对路径的调试符号，构建目录保留原始符号。
  xcrun strip -S -x "$APP/Contents/MacOS/HoldQuit"
fi

codesign --force --sign "HoldQuit Dev" "$APP"
codesign --verify --deep --strict "$APP"
DEST="$OUT_DIR/$NAME.app"
# 构建结果在完整签名后发布，拷贝和签名失败时原有产物仍在。
if [[ -e "$DEST" ]]; then mv "$DEST" "$STAGE/previous"; fi
if ! mv "$APP" "$DEST"; then
  if [[ -d "$STAGE/previous" ]] && ! mv "$STAGE/previous" "$DEST"; then
    trap - EXIT
    echo "旧版本保存在 $STAGE/previous" >&2
  fi
  exit 1
fi
echo "已生成 $DEST"
