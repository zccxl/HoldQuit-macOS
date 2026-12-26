import HoldQuitCore
import SwiftUI
import UniformTypeIdentifiers

struct EffectPicker: View {
    let state: AppState
    @State private var search = ""
    @State private var filter = Filter.all
    @State private var editing: EffectManifest?
    @State private var deleting: EffectManifest?
    @State private var showIssues = false
    private var library: EffectLibrary { state.library }

    private enum Filter: String, CaseIterable {
        case all = "全部"
        case builtin = "内置"
        case custom = "我的动画"
    }

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 12) {
                Picker("动画来源", selection: $filter) {
                    ForEach(Filter.allCases, id: \.self) { Text($0.rawValue).tag($0) }
                }
                .labelsHidden().pickerStyle(.segmented).frame(width: 216)
                Spacer()
                TextField("搜索动画", text: $search)
                    .textFieldStyle(.roundedBorder).frame(width: 150)
                Button("新建动画", systemImage: "plus") { create() }
            }
            .padding(.horizontal, 20).padding(.vertical, 14)
            ScrollView {
                if filtered.isEmpty {
                    ContentUnavailableView(search.isEmpty ? "还没有自定义动画" : "找不到这个动画",
                        systemImage: "square.stack.3d.up",
                        description: Text(search.isEmpty ? "新建动画，或从内置动画复制一份。" : "试试其他名称。"))
                        .frame(height: 246)
                }
                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 12), count: 4), spacing: 8) {
                    ForEach(filtered) { effect in
                        card(effect)
                    }
                }
                .padding(.horizontal, 20).padding(.vertical, 6)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            Divider()
            HStack {
                Button("导入…", systemImage: "square.and.arrow.down") { importFile() }
                Button("打开动画文件夹", systemImage: "folder") {
                    NSWorkspace.shared.open(library.directory)
                }
                Button { library.reload() } label: { Image(systemName: "arrow.clockwise") }
                    .help("重新载入动画")
                if !library.catalog.issues.isEmpty {
                    Button { showIssues = true } label: {
                        Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(.orange)
                    }
                    .help("查看加载问题")
                    .popover(isPresented: $showIssues) {
                        ScrollView {
                            Text(library.catalog.issues.joined(separator: "\n"))
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .textSelection(.enabled).padding()
                        }
                        .frame(width: 340, height: 150)
                    }
                }
                Spacer()
                Text(state.selectedEffect.name).lineLimit(1).foregroundStyle(.secondary)
                Button(library.catalog.source(for: state.selectedEffect.id) == nil ? "复制并编辑" : "编辑动画") {
                    edit(state.selectedEffect)
                }
            }
            .padding(.horizontal, 20).padding(.vertical, 14)
        }
        .sheet(item: $editing) { effect in
            EffectEditor(state: state, draft: effect) { saved in
                search = ""
                filter = .custom
                choose(saved)
            }
        }
        .alert("将动画移到废纸篓？", isPresented: Binding(
            get: { deleting != nil }, set: { if !$0 { deleting = nil } }
        ), presenting: deleting) { effect in
            Button("取消", role: .cancel) {}
            Button("移到废纸篓", role: .destructive) {
                Task {
                    do {
                        try await library.remove(effect)
                        state.settings.forgetEffect(effect.id)
                    } catch { library.message = error.localizedDescription }
                }
            }
        } message: { effect in
            Text("使用“\(effect.name)”的应用将恢复默认动画。")
        }
    }

    private var filtered: [EffectManifest] {
        let all: [EffectManifest]
        switch filter {
        case .all: all = library.catalog.custom + library.catalog.builtins
        case .builtin: all = library.catalog.builtins
        case .custom: all = library.catalog.custom
        }
        return all.filter { search.isEmpty || $0.name.localizedCaseInsensitiveContains(search) || $0.id.localizedCaseInsensitiveContains(search) }
    }

    private func card(_ effect: EffectManifest) -> some View {
        let selected = state.selectedEffect.id == effect.id
        let editable = library.catalog.source(for: effect.id) != nil
        return VStack(spacing: 5) {
            Button { choose(effect) } label: {
                EffectThumbnail(effect: effect)
                    .frame(height: 76)
                    .padding(3)
                    .overlay(RoundedRectangle(cornerRadius: 13, style: .continuous)
                        .strokeBorder(selected ? Color.accentColor : .clear, lineWidth: 2))
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(effect.name)
            .accessibilityAddTraits(selected ? .isSelected : [])
            .help("设为默认动画并预览")
            HStack(spacing: 4) {
                if selected { Image(systemName: "checkmark.circle.fill").foregroundStyle(Color.accentColor) }
                Text(effect.name).fontWeight(selected ? .semibold : .regular).lineLimit(1)
                Spacer(minLength: 0)
                Menu {
                    actions(effect, editable: editable)
                } label: { Image(systemName: "ellipsis.circle") }
                    .menuStyle(.borderlessButton).menuIndicator(.hidden).fixedSize()
                    .accessibilityLabel("\(effect.name)的操作")
            }
            .padding(.horizontal, 5)
        }
        .contextMenu { actions(effect, editable: editable) }
    }

    @ViewBuilder private func actions(_ effect: EffectManifest, editable: Bool) -> some View {
        Button("预览") { state.previewEffect(effect) }
        Button("设为默认动画") { choose(effect) }
        Divider()
        if editable { Button("编辑参数…") { editing = effect } }
        Button("复制并编辑…") { copy(effect) }
        Button("导出 JSON…") { export(effect) }
        if let url = library.catalog.source(for: effect.id)?.file {
            Button("在访达中显示") { NSWorkspace.shared.activateFileViewerSelecting([url]) }
            Divider()
            Button("删除动画…", role: .destructive) { deleting = effect }
        }
    }

    private func choose(_ effect: EffectManifest) {
        state.settings.effectID = effect.id
        state.previewEffect(effect)
    }

    private func edit(_ effect: EffectManifest) {
        if library.catalog.source(for: effect.id) == nil { copy(effect) } else { editing = effect }
    }

    private func copy(_ original: EffectManifest) {
        editing = original.duplicate()
    }

    private func create() {
        var effect = library.catalog.find("orbit") ?? EffectManifest(preset: .charge)
        effect.name = "新动画"
        effect.id = EffectManifest.makeID()
        editing = effect
    }

    private func importFile() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.json]
        panel.canChooseDirectories = true
        panel.canChooseFiles = true
        panel.prompt = "导入"
        panel.message = "选择 JSON 文件或包含 effect.json 的动画文件夹。"
        guard panel.runModal() == .OK, let url = panel.url else { return }
        Task {
            do {
                let effect = try await library.importEffect(from: url)
                search = ""
                filter = .custom
                choose(effect)
            } catch { library.message = error.localizedDescription }
        }
    }

    private func export(_ effect: EffectManifest) {
        let panel = NSSavePanel()
        panel.allowedContentTypes = [.json]
        panel.nameFieldStringValue = effect.name.replacingOccurrences(of: "/", with: "-") + ".json"
        guard panel.runModal() == .OK, let url = panel.url else { return }
        Task {
            do { try await library.export(effect, to: url) }
            catch { library.message = error.localizedDescription }
        }
    }
}

struct EffectThumbnail: View {
    let effect: EffectManifest
    enum Phase: Hashable { case highlight, hold, burst }
    var phase: Phase = .highlight
    @State private var image: CGImage?

    private struct Request: Hashable {
        let effect: EffectManifest
        let phase: Phase
    }

    var body: some View {
        LinearGradient(colors: [Color(red: 0.13, green: 0.14, blue: 0.22), Color(red: 0.05, green: 0.05, blue: 0.09)],
            startPoint: .top, endPoint: .bottom)
            .overlay {
                if let image {
                    Image(decorative: image, scale: 2).resizable().scaledToFit()
                }
            }
            .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
            .task(id: Request(effect: effect, phase: phase)) {
                guard let bitmap = IconArt.bitmap(EffectIcon.sampleImage) else { return }
                let result: CGImage?
                if phase == .highlight {
                    result = await Thumbnails.shared.image(for: effect, bitmap: bitmap)
                } else {
                    // 拖动滑块时合并相邻更新，草稿不进入动画库缓存。
                    do { try await Task.sleep(for: .milliseconds(32)) } catch { return }
                    let moment: EffectMoment = phase == .hold ? .hold(0.78) : .burst(0.19)
                    result = await Thumbnails.shared.preview(effect, moment: moment, bitmap: bitmap)
                }
                if !Task.isCancelled { image = result }
            }
    }
}

/// 只为可见卡片请求预览。将同一轮的请求合并为一个 Metal 命令缓冲区。
private actor Thumbnails {
    static let shared = Thumbnails()
    private var icon: EffectIcon?
    private var cache: [String: (EffectManifest, CGImage)] = [:]
    private var pending: [EffectManifest: [CheckedContinuation<CGImage?, Never>]] = [:]

    func preview(_ effect: EffectManifest, moment: EffectMoment, bitmap: CGImage) -> CGImage? {
        if icon == nil { icon = EffectIcon(art: IconArt(icon: bitmap, seed: "com.apple.finder")) }
        guard let icon, let renderer = EffectRenderer.shared else { return nil }
        let size = min(54, effect.previewSize * 1.8)
        let frame = EffectScene.frame(effect, moment, art: icon.art, size: size, time: 0.37)
        return renderer.images([frame], icon: icon.texture, side: 162, scale: 2).first
    }

    func image(for effect: EffectManifest, bitmap: CGImage) async -> CGImage? {
        if let (saved, preview) = cache[effect.id], saved == effect { return preview }
        return await withCheckedContinuation { continuation in
            if pending.isEmpty {
                Task {
                    try? await Task.sleep(for: .milliseconds(12))
                    draw(bitmap)
                }
            }
            pending[effect, default: []].append(continuation)
        }
    }

    private func draw(_ bitmap: CGImage) {
        if icon == nil { icon = EffectIcon(art: IconArt(icon: bitmap, seed: "com.apple.finder")) }
        let effects = Array(pending.keys)
        var rendered: [CGImage] = []
        if let icon, let renderer = EffectRenderer.shared {
            let frames = effects.map {
                EffectScene.frame($0, $0.highlight, art: icon.art, size: $0.previewSize, time: 0.37)
            }
            rendered = renderer.images(frames, icon: icon.texture, side: 90, scale: 2)
        }
        for (i, effect) in effects.enumerated() {
            let image = rendered.count == effects.count ? rendered[i] : nil
            if let image {
                if cache.count >= 160 { cache.removeAll(keepingCapacity: true) }
                cache[effect.id] = (effect, image)
            }
            for continuation in pending[effect] ?? [] { continuation.resume(returning: image) }
        }
        pending.removeAll(keepingCapacity: true)
    }
}
