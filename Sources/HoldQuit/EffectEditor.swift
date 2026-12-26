import HoldQuitCore
import SwiftUI

struct EffectEditor: View {
    let state: AppState
    let saved: (EffectManifest) -> Void
    @State private var original: EffectCatalog.Source?
    @State private var draft: EffectManifest
    @State private var holding = true
    @State private var playhead: Float = 0.78
    @State private var problem: String?
    @State private var saving = false
    @Environment(\.dismiss) private var dismiss

    init(state: AppState, draft: EffectManifest, saved: @escaping (EffectManifest) -> Void) {
        self.state = state
        self.saved = saved
        // 保存打开弹窗时的版本，目录刷新后仍能检测外部修改。
        _original = State(initialValue: state.library.catalog.source(for: draft.id))
        _draft = State(initialValue: draft)
    }

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Text(original == nil ? tr("创建动画", "Create Effect") : tr("编辑动画", "Edit Effect")).font(.title3.bold())
                Spacer()
                TextField(tr("动画名称", "Effect name"), text: Binding(
                    get: { draft.displayName },
                    set: { draft.name = $0; draft.nameZh = nil }
                )).frame(width: 230)
            }
            .padding(18)
            Divider()
            HStack(alignment: .top, spacing: 18) {
                ScrollView {
                    VStack(spacing: 10) {
                        EffectThumbnail(effect: draft, phase: holding ? .hold(playhead) : .burst(playhead))
                            .frame(height: 162)
                        Button(tr("播放完整动画", "Play Full Effect"), systemImage: "play.fill") { state.previewEffect(draft) }
                        HStack {
                            ColorPicker(tr("主题色", "Color"), selection: color, supportsOpacity: false)
                            Spacer()
                            Button(tr("自动取色", "Auto")) { draft.color = nil }.disabled(draft.color == nil)
                        }
                        adjustment(tr("光效强度", "Glow"), value: intensity, range: 0...2, step: 0.05, unit: "×")
                        adjustment(tr("动效速度", "Speed"), value: speed, range: 0.25...3, step: 0.05, unit: "×")
                            .help(tr("调节光轨、粒子等的运动速度。退出所需时间由通用设置控制。", "Adjust animation speed. Change the hold duration in General."))
                        adjustment(tr("收尾时长", "Finish duration"), value: $draft.burstDuration, range: 0.1...1.5, step: 0.05, unit: tr(" 秒", " s"))
                    }
                    .padding(.horizontal, 3)
                }
                .frame(width: 216)
                Divider()
                VStack(spacing: 12) {
                    Picker(tr("动画阶段", "Phase"), selection: $holding) {
                        Text(tr("按住时", "Hold")).tag(true)
                        Text(tr("按满后", "Finish")).tag(false)
                    }
                    .labelsHidden().pickerStyle(.segmented)
                    ScrollView {
                        VStack(spacing: 9) {
                            if holding {
                                LayerList(layers: $draft.hold, holding: true)
                            } else {
                                LayerList(layers: $draft.burst, holding: false)
                            }
                        }.padding(2)
                    }
                }
                .frame(maxWidth: .infinity)
            }
            .padding(18)
            Divider()
            TimelineEditor(layers: holding ? $draft.hold : $draft.burst, playhead: $playhead)
                .id(holding)
            Divider()
            HStack {
                if let problem {
                    Text(problem).foregroundStyle(.red).lineLimit(2).font(.callout)
                }
                Spacer()
                Button(tr("取消", "Cancel")) { dismiss() }.keyboardShortcut(.cancelAction)
                Button(tr("保存并使用", "Save and Use")) { save() }
                    .buttonStyle(.borderedProminent).keyboardShortcut(.defaultAction)
            }
            .padding(16)
        }
        .frame(width: 684, height: min(712, max(450, (NSScreen.main?.visibleFrame.height ?? 800) - 112)))
        .onChange(of: holding) { playhead = holding ? 0.78 : 0.19 }
        .disabled(saving)
        .interactiveDismissDisabled(saving)
    }

    private var color: Binding<Color> {
        Binding {
            let rgb = draft.tint ?? SIMD3<Float>(0.3, 0.7, 1)
            return Color(.sRGB, red: Double(rgb.x), green: Double(rgb.y), blue: Double(rgb.z))
        } set: { color in
            guard let value = NSColor(color).usingColorSpace(.sRGB) else { return }
            let channels = [value.redComponent, value.greenComponent, value.blueComponent]
            draft.color = "#" + channels.map { String(format: "%02X", Int((min(1, max(0, $0)) * 255).rounded())) }.joined()
        }
    }

    private var intensity: Binding<Double> {
        Binding { draft.intensity ?? 1 } set: { draft.intensity = $0 }
    }

    private var speed: Binding<Double> {
        Binding { draft.speed ?? 1 } set: { draft.speed = $0 }
    }

    private func adjustment(_ title: String, value: Binding<Double>, range: ClosedRange<Double>, step: Double, unit: String) -> some View {
        VStack(spacing: 3) {
            HStack {
                Text(title)
                Spacer()
                Text(value.wrappedValue.formatted(.number.precision(.fractionLength(1...2))) + unit)
                    .monospacedDigit().foregroundStyle(.secondary)
            }
            Slider(value: Binding(
                get: { value.wrappedValue },
                set: { value.wrappedValue = ($0 * 100).rounded() / 100 }
            ), in: range, step: step) { Text(title) }.labelsHidden()
        }
    }

    private func save() {
        draft.name = draft.name.trimmingCharacters(in: .whitespacesAndNewlines)
        saving = true
        Task {
            do {
                try await state.library.save(draft, replacing: original)
                dismiss()
                saved(draft)
            } catch {
                problem = error.localizedDescription
                saving = false
            }
        }
    }
}

extension EffectManifest.Kind {
    var title: String {
        switch self {
        case .preset: tr("内置预设", "Preset")
        case .icon: tr("应用图标", "App icon")
        case .progressRing: tr("环形进度", "Progress ring")
        case .segments: tr("分段刻度", "Segments")
        case .progressBar: tr("横向进度条", "Progress bar")
        case .orbits: tr("旋转光轨", "Orbits")
        case .wave: tr("冲击波", "Waves")
        case .sparks: tr("火花粒子", "Sparks")
        case .shatter: tr("图标碎裂", "Shatter")
        case .glow: tr("光晕", "Glow")
        }
    }

    var isBody: Bool { self == .icon || self == .shatter || self == .preset }
}

private struct LayerList: View {
    @Binding var layers: [EffectManifest.Layer]
    let holding: Bool

    var body: some View {
        ForEach(Array(layers.enumerated()), id: \.offset) { index, layer in
            VStack(spacing: 7) {
                HStack {
                    Menu {
                        choices(replacing: index)
                    } label: {
                        Text(layer.type.title)
                    }
                    .menuStyle(.borderlessButton)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    HStack(spacing: 8) {
                        Button { layers.swapAt(index, index - 1) } label: { Image(systemName: "chevron.up") }
                            .disabled(index == 0).help(tr("上移", "Move up"))
                        Button { layers.swapAt(index, index + 1) } label: { Image(systemName: "chevron.down") }
                            .disabled(index + 1 == layers.count).help(tr("下移", "Move down"))
                        Button { layers.remove(at: index) } label: { Image(systemName: "minus.circle") }
                            .disabled(layers.count == 1 || (holding && layer.type.isBody)).help(tr("移除图层", "Remove layer"))
                    }
                    .buttonStyle(.borderless)
                }
                if layer.type == .preset {
                    Picker(tr("样式", "Style"), selection: Binding(
                        get: { layer.style ?? .charge },
                        set: { layers[index].style = $0 }
                    )) {
                        ForEach(EffectStyle.allCases) { Text($0.displayName).tag($0) }
                    }
                }
                if let radius = layer.type.defaultRadius, layer.track(.radius) == nil {
                    parameter(tr("半径", "Radius"), at: index, key: \.radius, initial: radius, range: 0.1...1.5, step: 0.01)
                }
                if let width = layer.type.defaultWidth, layer.track(.width) == nil {
                    parameter(tr("线宽", "Width"), at: index, key: \.width, initial: width, range: 0.005...0.25, step: 0.005)
                }
                if let range = layer.type.countRange {
                    HStack {
                        Text(tr("数量", "Count")).foregroundStyle(.secondary)
                        Slider(value: Binding(
                            get: { Double(layer.amount) },
                            set: { layers[index].count = Int($0.rounded()) }
                        ), in: Double(range.lowerBound)...Double(range.upperBound), step: 1)
                        Text("\(layer.amount)").frame(width: 28).monospacedDigit()
                    }
                }
            }
            .padding(11)
            .background(Color.primary.opacity(0.04), in: RoundedRectangle(cornerRadius: 10))
        }
        Menu(tr("添加图层…", "Add Layer…")) { choices(replacing: nil) }
            .disabled(layers.count >= 8)
    }

    private func parameter(
        _ title: String, at index: Int, key: WritableKeyPath<EffectManifest.Layer, Float?>,
        initial: Float, range: ClosedRange<Double>, step: Double
    ) -> some View {
        let value = Double(layers[index][keyPath: key] ?? initial)
        return HStack {
            Text(title).foregroundStyle(.secondary)
            Slider(value: Binding(
                get: { value },
                set: { layers[index][keyPath: key] = Float($0) }
            ), in: range, step: step) { Text(title) }.labelsHidden()
            Text(value.formatted(.number.precision(.fractionLength(2...3))))
                .frame(width: 42, alignment: .trailing).monospacedDigit()
        }
    }

    @ViewBuilder private func choices(replacing index: Int?) -> some View {
        let bodyInUse = layers.indices.contains { $0 != index && layers[$0].type.isBody }
        ForEach(EffectManifest.Kind.allCases, id: \.self) { kind in
            let needsBody = holding && !bodyInUse
            if !(holding && (kind == .wave || kind == .shatter))
                && !(kind.isBody && bodyInUse) && (!needsBody || kind.isBody) {
                Button(kind.title) {
                    var layer = EffectManifest.Layer(kind, style: kind == .preset ? .charge : nil)
                    if kind == .icon && !holding {
                        layer.scale = [1, 0.02]
                        layer.opacity = [1, 0]
                    }
                    if let index {
                        guard layers.indices.contains(index), layers[index].type != kind else { return }
                        layers[index] = layer
                    } else {
                        layers.append(layer)
                    }
                }
            }
        }
    }
}
