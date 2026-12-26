import HoldQuitCore
import SwiftUI
import UniformTypeIdentifiers

/// 同一应用仅显示一条规则。不拦截具有最高优先级，恢复拦截后保留原来的动画。
struct AppRules: View {
    let state: AppState
    private var settings: Settings { state.settings }

    var body: some View {
        Form {
            Section {
                HStack {
                    Text("默认动画")
                    Spacer()
                    Text(state.selectedEffect.name).foregroundStyle(.secondary)
                }
            }
            Section {
                ForEach(settings.appEffects.keys.sorted().filter { !settings.isExcluded($0) }, id: \.self) { id in
                    HStack {
                        AppLabel(bundleID: id)
                        Spacer()
                        Picker("退出动画", selection: selection(id)) {
                            if let assigned = settings.appEffects[id], state.library.catalog.find(assigned) == nil {
                                Text("已缺失 · 跟随默认").tag(assigned)
                            }
                            ForEach(state.library.catalog.builtins + state.library.catalog.custom) { effect in
                                Text(effect.name).tag(effect.id)
                            }
                        }
                        .labelsHidden()
                        .frame(width: 145)
                        Button {
                            let effect = state.library.catalog.resolve(
                                defaultID: settings.effectID, appID: id, assignments: settings.appEffects)
                            state.previewEffect(effect, appID: id)
                        } label: { Image(systemName: "play.fill") }
                        .help("预览动画")
                        Button("移除") { settings.assign(nil, to: id) }.buttonStyle(.borderless)
                    }
                }
                addMenu(excluding: false)
            } header: {
                Text("按应用指定动画")
            } footer: {
                Text("移除规则后，应用会使用默认动画。")
            }
            Section {
                ForEach(settings.excluded, id: \.self) { id in
                    HStack {
                        AppLabel(bundleID: id)
                        Spacer()
                        Button("移除") { settings.include(id) }.buttonStyle(.borderless)
                    }
                }
                addMenu(excluding: true)
            } header: {
                Text("不拦截的应用")
            } footer: {
                Text("这些应用自行处理 ⌘Q。移除后会恢复原来的动画规则。")
            }
        }
        .formStyle(.grouped)
    }

    private func selection(_ id: String) -> Binding<String> {
        Binding {
            settings.appEffects[id] ?? state.selectedEffect.id
        } set: { newID in
            settings.assign(newID, to: id)
        }
    }

    private func addMenu(excluding: Bool) -> some View {
        Menu(excluding ? "添加例外…" : "添加应用…") {
            ForEach(runningApps(excluding: excluding), id: \.id) { app in
                Button(app.name) { add(app.id, excluding: excluding) }
            }
            Divider()
            Button("从“应用程序”文件夹选择…") {
                let panel = NSOpenPanel()
                panel.directoryURL = URL(filePath: "/Applications")
                panel.allowedContentTypes = [.application]
                panel.prompt = "添加"
                guard panel.runModal() == .OK, let url = panel.url,
                    let id = Bundle(url: url)?.bundleIdentifier else { return }
                add(id, excluding: excluding)
            }
        }
        .menuStyle(.button)
        .fixedSize()
    }

    private func add(_ id: String, excluding: Bool) {
        if !Settings.canExclude(id) {
            state.library.message = "HoldQuit 自身用于试按。"
        } else if excluding {
            settings.exclude(id)
        } else if settings.isExcluded(id) {
            state.library.message = "请先把这个应用移出不拦截列表。"
        } else if settings.appEffects[id] == nil {
            settings.assign(state.selectedEffect.id, to: id)
        }
    }

    private func runningApps(excluding: Bool) -> [(id: String, name: String)] {
        var seen = Set<String>()
        return NSWorkspace.shared.runningApplications
            .filter { $0.activationPolicy == .regular && $0.processIdentifier != getpid() }
            .compactMap { app in app.bundleIdentifier.map { ($0, app.localizedName ?? $0) } }
            .filter { Settings.canExclude($0.0) && !settings.isExcluded($0.0)
                && (excluding || settings.appEffects[$0.0] == nil) && seen.insert($0.0).inserted }
            .sorted { $0.1.localizedStandardCompare($1.1) == .orderedAscending }
    }
}

private struct AppLabel: View {
    let bundleID: String

    var body: some View {
        let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundleID)
        HStack(spacing: 8) {
            if let url {
                Image(nsImage: NSWorkspace.shared.icon(forFile: url.path(percentEncoded: false)))
                    .resizable()
                    .frame(width: 24, height: 24)
                    .accessibilityHidden(true)
            }
            Text(url.map(Self.name) ?? bundleID).lineLimit(1)
        }
    }

    private static func name(of url: URL) -> String {
        let name = FileManager.default.displayName(atPath: url.path(percentEncoded: false))
        return name.hasSuffix(".app") ? String(name.dropLast(4)) : name
    }
}
