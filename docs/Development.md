# HoldQuit 开发与测试

[返回首页](../README.zh-CN.md) · [动画包格式](Effects.md)

从仓库根目录执行命令。项目使用 Swift 6、Swift Package Manager 和 macOS 14 以上 SDK。构建应用包前先运行一次 `scripts/make-cert.sh`，在当前 Mac 上创建签名证书。

| 命令 | 作用 |
| --- | --- |
| `swift build` | 编译调试版可执行文件。直接从仓库根目录运行时读取 `Resources/Effects` |
| `scripts/build.sh --dev` | 生成 `dist/HoldQuit Dev.app`，测试开关、偏好、动画目录和日志与正式应用分开 |
| `scripts/build.sh` | 在 `dist/` 生成本机架构的正式版 `HoldQuit.app` |
| `scripts/install.sh` | 构建并替换 `/Applications/HoldQuit.app`，启动失败时尝试恢复原版 |
| `scripts/package.sh` | 构建 Apple 芯片和 Intel 通用版，生成并校验 `dist/HoldQuit-版本号.dmg` |
| `swift test`、`swift test -c release` | 检查按键判断、日志清理和动画包读写 |
| `scripts/community-previews.sh` | 从[社区目录](community/README.md)生成网页预览图，需 Metal 和 cwebp |
| `scripts/e2e.sh` | 测试真实窗口和快捷键，输出截图与日志到 `dist/e2e/` |

端到端测试会等待键鼠空闲，再短暂使用前台。终端和 HoldQuit Dev 需要辅助功能权限。脚本采用 ⌘F20，只向专用测试应用和设置窗口发出测试按键。它还会验证应用专属动画、例外列表、试按和暂停拦截。

## 发布更新

SwiftPM 按 `Package.resolved` 获取 Sparkle，构建脚本将框架与许可证放入应用。调试版使用独立的包标识。正式版使用 `Resources/Info.plist` 中的 `SUFeedURL` 和 `SUPublicEDKey`。只有选择自动检查或手动检查时才会请求更新。项目的签名私钥保存在发布机的登录钥匙串。

1. 递增 `CFBundleVersion`，设置 `CFBundleShortVersionString`，更新首页与说明中的下载地址。
2. 执行 `scripts/package.sh`。在发布机执行 `scripts/appcast.sh`，它用 Sparkle 官方工具生成、签名并验证 `docs/appcast.xml` 及其对应的 DMG 签名。
3. 在 GitHub Releases 发布同一份 DMG，标签为 `v版本号`。保证下载地址可用后上线签名目录。对线上 XML 和 DMG 回下载校验。修改 XML 或重新打包后需要重新签名。

独立发布的分支应使用自己的包标识、更新地址和公钥，并在 `AppUpdates.swift` 与发布脚本中设置对应的标识和仓库。详见 [Sparkle 发布文档](https://sparkle-project.org/documentation/publishing/)。

## 检查动画

调试版可以离屏画图或在屏幕中央播放。下面的命令用备忘录图标分别绘制每种动画的 8 个时刻，随后只播放星轨和熔金，打印帧间隔、CPU、GPU 时间及内存。

```sh
swift build
mkdir -p dist
HOLDQUIT_TEST_SNAPSHOTS=dist HOLDQUIT_TEST_ICONS="/System/Applications/Notes.app" .build/debug/HoldQuit
HOLDQUIT_TEST_STYLES=orbit,ember HOLDQUIT_TEST_PLAY=1 .build/debug/HoldQuit
```

`HOLDQUIT_TEST_STYLES` 接受逗号分隔的内置动画 ID，省略时使用全部内置包。`HOLDQUIT_TEST_CALM=1` 可检查减弱动态效果时的显示。

## 代码结构

- `Sources/HoldQuitCore/HoldMachine.swift` 判断按住、松手、取消和退出条件。`Sources/HoldQuit/EventTap.swift` 在独立线程上处理事件。
- `AppState.swift` 连接权限、监听、设置和动画库，每 2 秒核对运行状态。`QuitController.swift` 在按下时解析应用规则，按满后请求退出并跟踪进程。
- `EffectManifest.swift` 校验 JSON，`EffectCatalog.swift` 选择动画、处理重复 ID 与损坏文件。`EffectLibrary.swift` 在后台串行读写磁盘，并用 FSEvents 监听文件夹。
- `HUD.swift` 管理屏幕中央的窗口和图标缓存。`Effects/EffectView.swift` 控制播放进度，`IconArt.swift` 提取图标颜色和碎片。
- `Effects/EffectScene+Layers.swift` 组合图层，旧版绘图算法由 `EffectScene`、`EffectScene+Progress` 和 `EffectScene+Styles` 提供。`EffectRenderer` 和 `EffectShaders` 使用 Metal 绘制。

## 修改时注意

- Q 被拦下后，`CGEventSource.keyState` 可能持续返回松开。其他软件合成的事件也会干扰 ⌘ 的状态。松手判断以事件流为准。
- 系统中断监听时可能漏掉松手事件，当前手势要随之取消。按满前还要核对目标进程、前台应用、权限和例外列表。
- 文字会盖在全屏视频等任意内容上，深色实底有助于保持可读性。
- 帧数和重复绘制的面积决定大部分渲染开销。高刷屏会限制绘制频率，圆环和光轨通过 `arcVertex` 只铺窄带。
- 着色器作为字符串随可执行文件一起构建。首次准备动画素材时在后台编译，编译失败会记录「动画初始化失败」，并使用原生文字和进度条。
- 新的内置组合可以放进 `Resources/Effects/<id>/effect.json`，目录名与 ID 保持一致。运行 `swift test` 校验全部资源，重新打包后即可在应用里使用。
