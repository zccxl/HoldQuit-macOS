#!/bin/bash
# 打包成 dist/HoldQuit-版本号.dmg，打开后把应用拖进“应用程序”就能安装。
set -euo pipefail
cd "$(dirname "$0")/.."
VERSION=$(plutil -extract CFBundleShortVersionString raw Resources/Info.plist)
DMG="dist/HoldQuit-$VERSION.dmg"
mkdir -p dist
TMP=$(mktemp -d dist/.package.XXXXXXXX)
trap 'rm -rf "$TMP"' EXIT

HOLDQUIT_BUILD_DIR="$TMP/HoldQuit" scripts/build.sh --universal
ln -s /Applications "$TMP/HoldQuit/应用程序"
cat > "$TMP/HoldQuit/安装说明.txt" <<'TXT'
HoldQuit · macOS 14+ · Apple 芯片 / Intel

1. 将 HoldQuit 拖到旁边的「应用程序」，再从「应用程序」中打开。
2. 本版本使用自签名证书，尚未经过 Apple 公证。如 macOS 提示无法验证开发者
   或无法检查应用，请先关闭提示。确认来源可信后，打开「系统设置 → 隐私与安全性」，
   向下滚动找到 HoldQuit，点「仍要打开」并确认。该例外只适用于 HoldQuit。
3. 首次打开时可选择是否自动检查更新，以后可在「设置 → 通用」中更改。
   发现新版后，经你确认才会下载安装。也可以随时从菜单栏手动检查。
4. 在「系统设置 → 隐私与安全性 → 辅助功能」中打开 HoldQuit，允许拦截 ⌘Q。
5. 在菜单栏打开 HoldQuit 设置，可在「通用」中试按 ⌘Q 或切换语言。
6. 打开「动画商店」预览社区动画，添加到自己的动画库。

HoldQuit · macOS 14+ · Apple silicon / Intel

1. Drag HoldQuit to Applications and launch it from there.
2. This app is self-signed and has not been notarized by Apple. If macOS cannot
   verify the developer or check the app, dismiss the alert. After confirming
   the source, go to System Settings → Privacy & Security, scroll to HoldQuit,
   choose Open Anyway, and confirm. This exception applies only to HoldQuit.
3. On first launch, choose whether to check for updates automatically. Change this
   in Settings → General or check manually from the menu bar. HoldQuit asks before
   downloading and installing an update.
4. Enable HoldQuit in System Settings → Privacy & Security → Accessibility.
5. Open Settings from the menu bar. Try ⌘Q in General and choose your language.
6. Open Store to preview community effects and add them to your library.
TXT

# LZMA 需要 macOS 10.15，低于应用的最低系统。省去分区表并收紧 HFS+ 元数据，卷里不留空洞，分块压缩更有效。
hdiutil create -quiet -volname "HoldQuit $VERSION" -srcfolder "$TMP/HoldQuit" -fs HFS+ \
  -fsargs "-c c=8,a=8,e=8" -layout NONE -format ULMO "$TMP/new.dmg"
hdiutil verify -quiet "$TMP/new.dmg"
# 同一卷内完成替换，生成或校验失败时保留上一个镜像。
mv -f "$TMP/new.dmg" "$DMG"
echo "已生成 $DMG"
