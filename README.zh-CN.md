# HoldQuit

[English](README.md) · [官网](https://zccxl.github.io/HoldQuit-macOS/zh/) · [动画包创作指南](docs/Effects.md) · [开发与测试](docs/Development.md) · [MIT](LICENSE)

**按住 ⌘Q 才退出，提前松手就能撤回。** HoldQuit 是一款防止误触退出的免费 macOS 菜单栏应用。按下快捷键时，屏幕中央会出现当前应用的图标，动画跟随按住进度播放。按满后，应用收到正常的退出请求，仍可弹出保存对话框。

**[下载 HoldQuit 2.7.4 · 通用 DMG](https://github.com/zccxl/HoldQuit-macOS/releases/download/v2.7.4/HoldQuit-2.7.4.dmg)** · [在线动画编辑器](https://zccxl.github.io/HoldQuit-macOS/zh/editor/) · [社区动画商店](https://zccxl.github.io/HoldQuit-macOS/zh/#store) · [体验 22 种内置动画](https://zccxl.github.io/HoldQuit-macOS/zh/#effects) · [观看 22 秒演示](https://zccxl.github.io/HoldQuit-macOS/media/holdquit-zh.mp4) · [所有版本](https://github.com/zccxl/HoldQuit-macOS/releases)

![星轨、熔金、锁定和像素四种动画随按住进度播放，再分别收尾](docs/images/effects.gif)

*图中用 HoldQuit 自身图标并排演示四种动画，按住时长设为 1 秒。实际使用时只显示当前应用的动画。*

## 下载与首次使用

需要 macOS 14 或更新版本，支持 Apple 芯片和 Intel。应用默认跟随系统语言，可在「通用 → 界面语言」手动切换简体中文和英文。

1. 打开下载的 `HoldQuit-2.7.4.dmg`，把 HoldQuit 拖到「应用程序」，再从「应用程序」打开它。
2. 当前版本使用自签名证书，尚未经过 Apple 公证。如果 macOS 提示无法验证开发者或无法检查软件，先关闭提示。确认安装包来自本项目后，在「系统设置 → 隐私与安全性」里向下滚动，找到 HoldQuit，点「仍要打开」并确认。此操作只为 HoldQuit 添加例外。[Apple 操作说明](https://support.apple.com/zh-cn/102445)
3. 选择是否自动检查更新。如果你在旧版中已经做过选择，HoldQuit 会沿用你的设置，跳过询问。
4. 在「系统设置 → 隐私与安全性 → 辅助功能」里打开 HoldQuit，允许它拦截 ⌘Q。
5. 在菜单栏打开 HoldQuit 设置。在「通用」里试按 ⌘Q，这里会显示按住时间和判断结果。默认时长为 0.3 秒，可调到 0.2–1 秒。
6. 在「动画库」点一张卡片即可预览并设为默认。只想看效果，可以在卡片的「…」菜单里选「预览」。

<p align="center">
  <img src="docs/images/library.png" width="570" alt="HoldQuit 动画库里的 22 款内置动画，当前选中「星轨」">
</p>

按住期间切换应用、按下其他键或改变 Q 的键位都会取消这次退出。系统开启「减弱动态效果」时，HoldQuit 改用静态图标、进度条和淡出。

从 2.6 或更早的版本升级时，请先用 DMG 安装一次 2.7.4。从 2.7 开始，可在菜单栏或「设置 → 通用」中手动检查更新，也可在「通用」中开启或关闭「自动检查更新」。发现新版时，HoldQuit 会提示你确认，然后下载并重启安装。Sparkle 从 GitHub Pages 获取签名更新目录，从 GitHub Releases 下载安装包，并在解压前验证签名。

## 社区动画商店

打开「设置 → 动画商店」，点预览图试看，再点「添加到动画库」。可选「设为默认」，或者在「应用规则」里单独分配。首批有极光、类星体、日耀、冰暴、蔷薇石英和余晖。

也可以在[网页商店](https://zccxl.github.io/HoldQuit-macOS/zh/#store)长按预览图，点击「在 HoldQuit 中打开」定位到对应动画。浏览器也可直接下载 JSON，再从动画库导入。[提交你自己的作品](docs/community/README.md)

打开或刷新商店时，应用从 GitHub Pages 请求公开的 JSON 目录。请求只获取目录，按键、规则和本地动画都保留在 Mac 上。离线时可使用随应用附带的目录。已安装的本地版本会保留。

<p align="center">
  <img src="docs/images/store-zh.png" width="485" alt="在动画商店里预览和添加六个社区动画">
</p>

## 让不同的应用有不同的退出动画

在「应用规则」里添加应用，选择动画，点播放按钮即可用该应用的图标预览。比如给 Safari 选「黑洞」，给终端选「熔金」，其他应用用「星轨」。

「不拦截的应用」优先级最高，默认包含访达。把应用移出例外列表，会恢复之前为它指定的动画。移除动画规则则会跟随默认设置。

<p align="center">
  <img src="docs/images/rules.png" width="485" alt="Safari 和终端的动画规则以及访达例外">
</p>

## 做一个自己的动画

[在线动画编辑器](https://zccxl.github.io/HoldQuit-macOS/zh/editor/)支持手机和桌面浏览器。点商店里的「编辑」改编现有效果，也可以导入 JSON。选择图层和属性，拖动时间轴，添加关键帧，再设置数值和到下一帧的缓动曲线。按住和按满后各有一条时间轴。草稿保存在当前浏览器中。下载后，在 Mac 的「动画库 → 导入」中选择文件。

打开「动画库 → 新建动画」，或选中喜欢的效果，点「复制并编辑」。试试把「星轨」的光轨从 3 条改到 5 条，再在「按满后」加一层火花。可以实时调整主题色、光效、速度、半径、线宽和数量，点「播放完整动画」试看，满意后再保存。

<p align="center">
  <img src="docs/images/editor.png" width="570" alt="HoldQuit 关键帧编辑器中的图标缩放曲线和光轨">
</p>

每个动画包是一个包含 `effect.json` 的文件夹。卡片的「…」菜单可导出 JSON，收到文件的人可以直接导入。也可以点「打开动画文件夹」，把整个包放进去。保存后会自动刷新，下次按键即生效。

```text
~/Library/Application Support/HoldQuit/Effects/
└── my.aurora/
    └── effect.json
```

22 款内置动画都使用这套格式，包括雷达回波、日全食、磁带倒带、潮汐回涌、快门斩和双响礼花。可以在「动画库 → 内置」中选中它们，点「复制并编辑」调整关键帧。可以从[星轨](Resources/Effects/orbit/effect.json)和[熔金](Resources/Effects/ember/effect.json)开始，查看[完整字段、范围和示例](docs/Effects.md)。

## 从源码安装

在装有 Xcode 和 Swift 6 工具链的 Mac 上，从仓库根目录运行以下命令。

```sh
scripts/make-cert.sh
scripts/install.sh
```

第一条命令在登录钥匙串中创建本机代码签名证书 `HoldQuit Dev`，每台 Mac 执行一次。第二条命令编译、安装并启动 `/Applications/HoldQuit.app`。若只想生成应用，可用 `scripts/build.sh`，产物在 `dist/`。

运行 `scripts/package.sh` 可在 `dist/` 生成通用 DMG。编译和使用本机签名均可免费完成。

## 权限与数据

辅助功能权限用于识别和拦截快捷键。按键判断、应用规则和动画渲染均在本机完成。动画包只能描述绘图参数，不能执行脚本、监听键盘或发出退出请求。日志保存在 `~/Library/Logs/HoldQuit.log`，包括应用名称、进程号、按住时长和退出结果等诊断信息，按 30 天清理。

## 参与项目

欢迎提交动画包、错误报告和代码改进。提交动画包时，请附上 `effect.json`、预览和素材来源。反馈问题时，请说明 macOS 版本、键盘布局、目标应用和复现步骤。开发说明包含测试命令和渲染器结构。[开发与测试](docs/Development.md)

[MIT License](LICENSE) · Copyright © 2026 zccxl
