# HoldQuit Community Effects · 社区动画

[Try the effects](https://zccxl.github.io/HoldQuit-macOS/#store) · [中文体验](https://zccxl.github.io/HoldQuit-macOS/zh/#store) · [Catalog](catalog.json)

## Publish an effect

1. Create or duplicate an effect in **Library**, preview both phases and export the JSON from its card menu.
2. Pick a unique, permanent ID such as `community.moonrise`. Use lowercase ASCII letters, digits and hyphens after `community.` and keep the full ID within 80 characters. Give the effect an English `name` and optionally a Simplified Chinese `nameZh`. Each name fits on one line and has up to 40 characters and 200 UTF-8 bytes.
3. [Open an issue](https://github.com/zccxl/HoldQuit-macOS/issues/new) with your GitHub username, the JSON in a code block, a preview and credits. Confirm you can contribute it under the [MIT license](../../LICENSE). A maintainer can generate the website images.
4. For a pull request, add an entry to the `items` array in [catalog.json](catalog.json). Use your GitHub username for `author` and the complete exported JSON object for `effect`. The first entry is a working example. Follow the [effect format](../Effects.en.md).
5. With Xcode and `cwebp` installed, run `scripts/community-previews.sh` from the repository root, then `swift test`. Include the new effect’s two WebP files. The script renders the hold and finish phases on a Mac with Metal.

After review and merge, the website and the app’s Store read the same catalog from GitHub Pages. Refresh the Store to see new effects. Opening a link selects an effect. Click **Add to Library** to install it. You can edit the local copy, set it as your default or assign it to an app. To publish a variation that should coexist with an existing effect, use a new ID.

## 提交自己的动画

1. 在「动画库」中新建或复制一款动画，预览按住和按满两个阶段，再从卡片菜单导出 JSON。
2. 取一个唯一且稳定的 ID，例如 `community.moonrise`。前缀后面可以用英文小写字母、数字和短横线，完整 ID 最多 80 个字符。`name` 填英文名，`nameZh` 可填简体中文名。每个名字限单行 1–40 个字符，最多 200 个 UTF-8 字节。
3. [提交 Issue](https://github.com/zccxl/HoldQuit-macOS/issues/new)，写上 GitHub 用户名，把 JSON 粘贴到代码块，附上预览和素材来源，并确认可以按 [MIT 协议](../../LICENSE) 分享。维护者可以代为生成官网预览图。
4. 也可以直接提 PR。在 [catalog.json](catalog.json) 的 `items` 数组里新增一项。`author` 填 GitHub 用户名，`effect` 填完整的动画对象。可参考第一项和[动画格式说明](../Effects.md)。
5. 在支持 Metal 且装有 Xcode 和 `cwebp` 的 Mac 上，从仓库根目录运行 `scripts/community-previews.sh`，再运行 `swift test`。把新效果对应的两张 WebP 图片一起提交。

审核合并后，官网和应用内商店会从 GitHub Pages 读取同一份目录。点商店的刷新即可获取新动画。从网页打开链接时，应用会定位到对应卡片。点「添加到动画库」保存到本机，随后可以编辑、设为默认或分配给某个应用。本地修改会保留。希望改版和原版并存时，请使用新 ID。
