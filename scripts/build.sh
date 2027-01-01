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
if [[ "$CONFIG" == release ]]; then
  # 保留 Release 的速度优化。动画包只含数据，无需向外部代码导出应用符号。
  ARGS+=(-Xlinker -exported_symbol -Xlinker __mh_execute_header)
fi

swift build "${ARGS[@]}" --product HoldQuit -Xlinker -rpath -Xlinker @executable_path/../Frameworks
OUT_DIR=${HOLDQUIT_BUILD_DIR:-dist}
mkdir -p "$OUT_DIR"
STAGE=$(mktemp -d "$OUT_DIR/.build.XXXXXXXX")
trap 'rm -rf "$STAGE"' EXIT
APP="$STAGE/$NAME.app"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp "$(swift build "${ARGS[@]}" --show-bin-path)/HoldQuit" "$APP/Contents/MacOS/HoldQuit"
SPARKLE=.build/artifacts/sparkle/Sparkle
FRAMEWORK="$APP/Contents/Frameworks/Sparkle.framework"
mkdir -p "$APP/Contents/Frameworks"
ditto "$SPARKLE"/Sparkle.xcframework/macos-*/Sparkle.framework "$FRAMEWORK"
# 只留运行时用得到的部分。XPC 服务供沙盒应用使用，Sparkle 文档允许其他应用移除；头文件只用于开发。
# 更新界面的语言受 Info.plist 的 CFBundleLocalizations 限制，只会用到英文（Base）和简体中文。
for item in XPCServices Headers PrivateHeaders Modules; do
  rm -rf "$FRAMEWORK/$item" "$FRAMEWORK/Versions/Current/$item"
done
find "$FRAMEWORK/Versions/Current/Resources" -name '*.lproj' ! -name Base.lproj ! -name zh_CN.lproj -prune -exec rm -rf {} +
for language in Base zh_CN; do
  if [[ ! -s "$FRAMEWORK/Versions/Current/Resources/$language.lproj/Sparkle.strings" ]]; then
    echo "Sparkle 缺少 $language 译文，请核对它的目录结构" >&2
    exit 1
  fi
done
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

# 框架内容变了，要先重签。Autoupdate 和 Updater 没有改动，沿用官方签名。
codesign --force --options runtime --sign "HoldQuit Dev" "$FRAMEWORK"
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
