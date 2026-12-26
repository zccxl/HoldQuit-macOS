# 创作 HoldQuit 动画包

[返回首页](../README.zh-CN.md) · [English](Effects.en.md) · [提交社区动画](community/README.md)

## 用编辑器制作

1. 在「动画库」里选择「星轨」，点「复制并编辑」。副本会获得独立的 ID。
2. 在「按住时」调整光轨数量、半径和进度环的线宽。切到「按满后」，加入冲击波或碎裂。图层列表从上到下依次绘制，后画的内容会覆盖先画的内容。
3. 选择主题色或点「自动取色」，用「播放完整动画」试看。点「保存并使用」会把它设成默认动画。
4. 想限定在某个应用上使用，先在「应用规则」里给该应用选刚保存的动画，再到动画库选回原先的默认动画。
5. 通过卡片「… → 导出 JSON」分享。对方点「导入…」选文件或整个文件夹即可。导入重名 ID 时会创建独立副本。

## 时间轴与关键帧

在 Mac 的编辑器或[在线编辑器](https://zccxl.github.io/HoldQuit-macOS/zh/editor/)中，选择「按住时」或「按满后」，再选图层和属性。拖到 45%，点「添加关键帧」，把图标缩放调为 1.3。点击菱形可以调整该帧和到下一帧的缓动，重置轨道可恢复原始参数。网页可直接编辑商店模板、导入和下载 JSON。浏览器在本机存一份草稿。网页使用示例图标和 Canvas 预览，实际应用图标、材质、取色与粒子以 Mac 上的 Metal 渲染为准。

HoldQuit 2.7 在格式版本 1 中加入了可选的 `tracks`。每个图层的每种属性最多一条轨道，每条轨道包含 2 到 12 帧，`time` 是该阶段的时间比例，首尾为 0 和 1，相邻两帧至少相隔 0.01。旧版读取基础参数，保留这些参数有助于兼容。使用旧版再次保存会丢失关键帧。

- 所有图层支持 `progress`（0–1），可以反向播放。它只影响该层的绘制，实际退出时机由用户设置决定。
- 图标支持 `scale`（0–1.5）和 `opacity`（0–1）。带半径或线宽的图层分别支持 `radius`（0.1–1.5）或 `width`（0.005–0.25）。这些轨道按原始阶段时间取值，覆盖同名基础参数。
- 每一帧的 `easing` 必填，对当前帧到下一帧生效。可选 `linear`、`easeIn`、`easeOut`、`easeInOut`、`step`。末帧可填 `linear`。

下面的图标图层先放大再缩小。

```json
{
  "type": "icon",
  "scale": [1, 0.82],
  "tracks": [{
    "property": "scale",
    "frames": [
      {"time": 0, "value": 1, "easing": "easeOut"},
      {"time": 0.45, "value": 1.3, "easing": "easeInOut"},
      {"time": 1, "value": 0.82, "easing": "linear"}
    ]
  }]
}
```

## 直接写 JSON

点击「打开动画文件夹」，在里面新建 `my.aurora` 文件夹，把下面的内容保存为 UTF-8 编码的 `effect.json`。动画库会出现名为 Aurora 的动画。把 `count` 从 5 改成 8，保存后就能看到光轨数量变化。

```json
{
  "schemaVersion": 1,
  "id": "my.aurora",
  "name": "Aurora",
  "color": "#AD83FF",
  "intensity": 1.1,
  "speed": 1.4,
  "hold": [
    { "type": "glow", "radius": 1.2 },
    { "type": "icon", "scale": [1, 0.85] },
    { "type": "progressRing", "radius": 0.75, "width": 0.055 },
    { "type": "orbits", "count": 5 }
  ],
  "burstDuration": 0.65,
  "burst": [
    { "type": "icon", "scale": [0.85, 0.02], "opacity": [1, 0] },
    { "type": "wave", "count": 3 },
    { "type": "sparks", "count": 72 }
  ]
}
```

正式版位置是 `~/Library/Application Support/HoldQuit/Effects/my.aurora/effect.json`。调试应用使用 `HoldQuit Dev/Effects`。每个文件夹只读取第一层的 `effect.json`，一个文件最大 64 KiB，最多扫描 128 个含配置的自定义动画目录。内置包随应用更新，自定义包放在用户目录。

## 格式版本 1

| 字段 | 规则 |
| --- | --- |
| `schemaVersion` | 必填，整数 `1` |
| `id` | 必填，区分大小写。首位英文字母，其余可用英文、数字、点、下划线和短横线，最多 80 个字符。改名时保留 ID，应用规则靠它关联 |
| `name` | 必填，1–40 个字符，单行，最多 200 个 UTF-8 字节 |
| `nameZh` | 可选简体中文显示名，长度限制同 `name`。为空缺时使用 `name` |
| `hold` | 必填，按住阶段的 1–8 个图层，必须有一个 `icon` 或 `preset`。提前松手会沿这组图层弹回 |
| `burst` | 必填，按满阶段的 1–8 个图层，可包含一个主体。`icon`、`preset`、`shatter` 都是主体 |
| `burstDuration` | 必填，收尾时长，0.1–1.5 秒。达到按住时长就会请求退出，收尾动画可同时播放 |
| `color` | 可选，`#RRGGBB`。省略时从应用图标取色。预设中保留原图或固定颜色的部分会继续使用原色 |
| `intensity` | 可选，0–2，默认 1，控制叠加光效亮度 |
| `speed` | 可选，0.25–3，默认 1，调节光轨、粒子、波纹等的运动。按住进度始终对应「通用」里的退出时长 |

### 图层

每个图层都要有 `type`。`count` 取整数，`radius` 和 `width` 以应用图标边长为单位，范围分别是 0.1–1.5 和 0.005–0.25。只给支持它们的图层填写对应字段。

| `type` | 绘制内容 | 参数与默认值 |
| --- | --- | --- |
| `icon` | 当前应用的图标 | `scale`、`opacity` 各为 `[起点, 终点]`，在阶段中线性插值。缩放 0–1.5，透明度 0–1，均默认 `[1, 1]` |
| `progressRing` | 连续进度环 | `radius` 0.8，`width` 0.04 |
| `segments` | 分段刻度 | `count` 4–64，默认 32。`radius` 0.8，`width` 0.047 |
| `progressBar` | 图标下方的进度条 | `width` 0.07 |
| `orbits` | 旋转光轨 | `count` 1–12，默认 3。`radius` 0.98 |
| `glow` | 光晕 | `radius` 1.2。放在图标前面即可用作背景 |
| `sparks` | 按住时发光，按满后向外飞散 | `count` 1–160，默认 48 |
| `wave` | 冲击波，仅限按满阶段 | `count` 1–6，默认 3 |
| `shatter` | 图标碎裂，仅限按满阶段 | 取当前图标生成碎片 |
| `preset` | 复用一套原生绘制效果 | 必填 `style`，可叠加其他非主体图层 |

`preset` 支持以下 14 个 `style` 值。两个阶段可分别指定样式。

```text
shatter  slash   hole   warp   lightning  burn  dust  crt
charge   overload   flood   lock   fuse   pixel
```

例如在 `hold` 里用 `{"type":"preset","style":"hole"}`，后面加一个 `{"type":"progressBar"}`，就能给「黑洞」配横向进度条。星轨、熔金是完整的图层组合，可以直接复制它们的 JSON。[内置动画目录](../Resources/Effects)

## 更新和排错

- 普通文件保存和原子替换都会触发刷新。正在播放的动画沿用按下时的配置，下一次按键使用新版本。
- 直接放入文件夹时，ID 需唯一。内置 ID 保留，重复的自定义 ID 优先使用已加载的包。首次启动按路径排序。
- 点动画库下方的警告图标查看出错的目录。检查 JSON 语法、版本、必填字段、主体数量和参数范围。配置暂时写坏时，本次运行会沿用上一份有效内容，修正后自动更新。
- 从访达移走包时，引用它的应用回退到默认动画。默认动画也缺失时使用「碎裂」。放回相同 ID 即可恢复。用动画库的删除按钮会同时清理相关规则。
- 动画包只读取声明式绘图数据。新增绘图类型需要修改 Swift 渲染器。格式校验和实际绘制分别在 [EffectManifest.swift](../Sources/HoldQuitCore/EffectManifest.swift) 和 [EffectScene+Layers.swift](../Sources/HoldQuit/Effects/EffectScene+Layers.swift)。
