# Create a HoldQuit effect

[Back to the project](../README.md) · [简体中文](Effects.md) · [Publish to the Store](community/README.md)

## Start in the editor

1. In **动画库** (Effect Library), select **星轨** (Orbit) and click **复制并编辑** (Duplicate and Edit). The copy gets its own ID.
2. Under **按住时** (Hold), change the trail count and ring width. Switch to **按满后** (Finish) for a wave or shattering icon. Layers draw from top to bottom in the list. Later layers cover earlier ones.
3. Choose a theme color or **自动取色** (Sample from Icon). Use **播放完整动画** to watch the full effect, then **保存并使用** to save and set it as the default.
4. To use the new effect for just one app, assign it under **应用规则** (App Rules) and select your previous default again in the library.
5. Share a file using **… → 导出 JSON**. The recipient can choose **导入…** (Import) and select the JSON file or its folder. Importing an ID already in use creates a separate copy.

## Timeline and keyframes

In the Mac app or the [web editor](https://zccxl.github.io/HoldQuit-macOS/editor/), choose Hold or Finish, then a layer and property. Scrub to 45%, add a keyframe and set the icon scale to 1.3. Select a diamond to edit its value and easing to the next frame. Reset Track restores the base parameters. The browser keeps one local draft. You can remix Store templates or import and download JSON. The Canvas preview uses a sample icon. Check final colors, materials and particles in the Metal preview on your Mac.

HoldQuit 2.7 adds optional `tracks` to schema version 1. Each property can have one track per layer. Each track contains 2–12 frames. Frame `time` runs from 0 to 1 within its phase. Include both endpoints and space frames at least 0.01 apart. Older builds use base parameters and discard tracks when saving edits.

- All layers support `progress` (0–1), including reverse playback. The hold threshold still comes from General.
- Icons support `scale` (0–1.5) and `opacity` (0–1). Layers with a radius or width support the corresponding `radius` (0.1–1.5) or `width` (0.005–0.25) track. Each samples the original phase time and overrides the base parameter.
- Each frame requires `easing` for the interval to the next frame. Choose `linear`, `easeIn`, `easeOut`, `easeInOut` or `step`. Use `linear` for the final frame.

This icon grows and then shrinks.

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

## Write a pack by hand

Click **打开动画文件夹** (Open Effects Folder). Create a folder named `my.aurora` inside it and save this UTF-8 file as `effect.json`. Look for Aurora in the library. Change the orbit count from 5 to 8 and save to see the extra trails.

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

The full path is `~/Library/Application Support/HoldQuit/Effects/my.aurora/effect.json`. The development app uses `HoldQuit Dev/Effects`. Each immediate subfolder holds one `effect.json`. The limit is 64 KiB per file and 128 custom folders containing manifests. App updates replace bundled effects. Personal packs live in your user directory.

## Format version 1

| Field | Rules |
| --- | --- |
| `schemaVersion` | Required. Integer `1` |
| `id` | Required, case-sensitive. Start with an ASCII letter, then use ASCII letters, digits, dots, underscores or hyphens. Maximum 80 characters. Keep the ID when renaming an effect to preserve app rules |
| `name` | Required. One line of 1–40 characters, up to 200 UTF-8 bytes |
| `nameZh` | Optional Simplified Chinese label with the same limits as `name`. Omit it to use `name` in both languages. |
| `hold` | Required. 1–8 layers with exactly one `icon` or `preset`. An early release uses these layers to animate back |
| `burst` | Required. 1–8 layers with at most one subject. Subjects are `icon`, `preset`, and `shatter` |
| `burstDuration` | Required. 0.1–1.5 seconds. The quit request starts when the hold completes, while the finish plays |
| `color` | Optional `#RRGGBB` tint. Omit to sample the app icon. Presets retain original artwork and some fixed colors |
| `intensity` | Optional. Additive light intensity from 0 to 2, default 1 |
| `speed` | Optional. Motion multiplier from 0.25 to 3, default 1. Affects trails, sparks, waves, and other movement. The progress indicator follows the hold timer in General |

### Layers

Every layer requires a `type`. Counts are integers. Radius and width are fractions of the app icon’s side length. Use `radius` from 0.1 to 1.5 and `width` from 0.005 to 0.25 where supported.

| `type` | Appearance | Parameters and defaults |
| --- | --- | --- |
| `icon` | Current app icon | `scale` and `opacity` are linear `[start, end]` pairs. Scale ranges from 0 to 1.5 and opacity from 0 to 1. Both default to `[1, 1]` |
| `progressRing` | Continuous progress ring | `radius` 0.8, `width` 0.04 |
| `segments` | Segmented dial | `count` 4–64, default 32. `radius` 0.8, `width` 0.047 |
| `progressBar` | Bar below the icon | `width` 0.07 |
| `orbits` | Rotating light trails | `count` 1–12, default 3. `radius` 0.98 |
| `glow` | Soft light | `radius` 1.2. Place before the icon for a backdrop |
| `sparks` | Floating lights during hold, outward sparks on finish | `count` 1–160, default 48 |
| `wave` | Shock waves, finish only | `count` 1–6, default 3 |
| `shatter` | Shattered app icon, finish only | Fragments come from the current app icon |
| `preset` | A native effect with optional extra layers | Requires `style` from the list below |

You can select a different `preset` style for each phase. These 14 identifiers are available.

```text
shatter  slash   hole   warp   lightning  burn  dust  crt
charge   overload   flood   lock   fuse   pixel
```

For example, place `{"type":"preset","style":"hole"}` followed by `{"type":"progressBar"}` in `hold` to add a bar to Black Hole. Orbit and Ember are layer compositions. Copy their JSON to remix them. [Bundled packs](../Resources/Effects)

## Reloading and troubleshooting

- Saving in place or replacing a file triggers a reload. An active gesture keeps its original settings until the next hold.
- Folder installs need unique IDs. Bundled IDs are reserved. When two custom packs share an ID, the loaded pack wins. On a fresh launch, folders are sorted by path.
- Click the library warning icon for details. Check the JSON syntax, version, required fields, number of subjects, and parameter ranges. During the current session, a broken edit keeps its last valid version until you fix it.
- If you move a pack out in Finder, affected app rules fall back to the default. If the default is also missing, HoldQuit uses Shatter. Restoring the same ID restores those rules. Deleting through the library clears matching assignments.
- Packs supply drawing data. Adding a new drawing primitive requires a Swift change. See [EffectManifest.swift](../Sources/HoldQuitCore/EffectManifest.swift) for validation and [EffectScene+Layers.swift](../Sources/HoldQuit/Effects/EffectScene+Layers.swift) for rendering.
