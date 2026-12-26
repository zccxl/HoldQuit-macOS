import HoldQuitCore
import SwiftUI

struct EffectEditor: View {
    let state: AppState
    let saved: (EffectManifest) -> Void
    @State private var original: EffectCatalog.Source?
    @State private var draft: EffectManifest
    @State private var holding = true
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
                Text(original == nil ? "创建动画" : "编辑动画").font(.title3.bold())
                Spacer()
                TextField("动画名称", text: $draft.name).frame(width: 230)
            }
            .padding(18)
            Divider()
            HStack(alignment: .top, spacing: 18) {
                ScrollView {
                    VStack(spacing: 10) {
                        EffectThumbnail(effect: draft, phase: holding ? .hold : .burst)
                            .frame(height: 162)
                        Button("播放完整动画", systemImage: "play.fill") { state.previewEffect(draft) }
                        HStack {
                            ColorPicker("主题色", selection: color, supportsOpacity: false)
                            Spacer()
                            Button("自动取色") { draft.color = nil }.disabled(draft.color == nil)
                        }
                        adjustment("光效强度", value: intensity, range: 0...2, step: 0.05, unit: "×")
                        adjustment("动效速度", value: speed, range: 0.25...3, step: 0.05, unit: "×")
                            .help("调节光轨、粒子等的运动速度。退出所需时间由通用设置控制。")
                        adjustment("收尾时长", value: $draft.burstDuration, range: 0.1...1.5, step: 0.05, unit: " 秒")
                    }
                    .padding(.horizontal, 3)
                }
                .frame(width: 216)
                Divider()
                VStack(spacing: 12) {
                    Picker("动画阶段", selection: $holding) {
                        Text("按住时").tag(true)
                        Text("按满后").tag(false)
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
            HStack {
                if let problem {
                    Text(problem).foregroundStyle(.red).lineLimit(2).font(.callout)
                }
                Spacer()
                Button("取消") { dismiss() }.keyboardShortcut(.cancelAction)
                Button("保存并使用") { save() }
                    .buttonStyle(.borderedProminent).keyboardShortcut(.defaultAction)
            }
            .padding(16)
        }
        .frame(width: 586, height: min(542, max(350, (NSScreen.main?.visibleFrame.height ?? 800) - 112)))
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

private extension EffectManifest.Kind {
    var title: String {
        switch self {
        case .preset: "内置预设"
        case .icon: "应用图标"
        case .progressRing: "环形进度"
        case .segments: "分段刻度"
        case .progressBar: "横向进度条"
        case .orbits: "旋转光轨"
        case .wave: "冲击波"
        case .sparks: "火花粒子"
        case .shatter: "图标碎裂"
        case .glow: "光晕"
        }
    }

    var isBody: Bool { self == .icon || self == .shatter || self == .preset }
}

private struct LayerList: View {
    @Binding var layers: [EffectManifest.Layer]
    let holding: Bool

    var body: some View {
        ForEach(layers.indices, id: \.self) { index in
            let layer = layers[index]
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
                            .disabled(index == 0).help("上移")
                        Button { layers.swapAt(index, index + 1) } label: { Image(systemName: "chevron.down") }
                            .disabled(index + 1 == layers.count).help("下移")
                        Button { layers.remove(at: index) } label: { Image(systemName: "minus.circle") }
                            .disabled(layers.count == 1 || (holding && layer.type.isBody)).help("移除图层")
                    }
                    .buttonStyle(.borderless)
                }
                if layer.type == .preset {
                    Picker("样式", selection: Binding(
                        get: { layer.style ?? .charge },
                        set: { layers[index].style = $0 }
                    )) {
                        ForEach(EffectStyle.allCases) { Text($0.title).tag($0) }
                    }
                }
                if let radius = layer.type.defaultRadius {
                    parameter("半径", at: index, key: \.radius, initial: radius, range: 0.1...1.5, step: 0.01)
                }
                if let width = layer.type.defaultWidth {
                    parameter("线宽", at: index, key: \.width, initial: width, range: 0.005...0.25, step: 0.005)
                }
                if let range = layer.type.countRange {
                    HStack {
                        Text("数量").foregroundStyle(.secondary)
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
        Menu("添加图层…") { choices(replacing: nil) }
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
                    if let index { layers[index] = layer } else { layers.append(layer) }
                }
            }
        }
    }
}
