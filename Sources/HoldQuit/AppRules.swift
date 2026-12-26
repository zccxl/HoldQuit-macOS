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
                    Text(tr("默认动画", "Default effect"))
                    Spacer()
                    Text(state.selectedEffect.displayName).foregroundStyle(.secondary)
                }
            }
            Section {
                ForEach(settings.appEffects.keys.sorted().filter { !settings.isExcluded($0) }, id: \.self) { id in
                    HStack {
                        AppLabel(bundleID: id)
                        Spacer()
                        Picker(tr("退出动画", "Quit effect"), selection: selection(id)) {
                            if let assigned = settings.appEffects[id], state.library.catalog.find(assigned) == nil {
                                Text(tr("已缺失 · 跟随默认", "Missing · Default")).tag(assigned)
                            }
                            ForEach(state.library.catalog.builtins + state.library.catalog.custom) { effect in
                                Text(effect.displayName).tag(effect.id)
                            }
                        }
                        .labelsHidden()
                        .frame(width: 145)
                        Button {
                            let effect = state.library.catalog.resolve(
                                defaultID: settings.effectID, appID: id, assignments: settings.appEffects)
                            state.previewEffect(effect, appID: id)
                        } label: { Image(systemName: "play.fill") }
                        .help(tr("预览动画", "Preview effect"))
                        Button(tr("移除", "Remove")) { settings.assign(nil, to: id) }.buttonStyle(.borderless)
                    }
                }
                addMenu(excluding: false)
            } header: {
                Text(tr("按应用指定动画", "Per-app effects"))
            } footer: {
                Text(tr("移除规则后，应用会使用默认动画。", "Remove a rule to restore the default effect."))
            }
            Section {
                ForEach(settings.excluded, id: \.self) { id in
                    HStack {
                        AppLabel(bundleID: id)
                        Spacer()
                        Button(tr("移除", "Remove")) { settings.include(id) }.buttonStyle(.borderless)
                    }
                }
                addMenu(excluding: true)
            } header: {
                Text(tr("不拦截的应用", "Excluded apps"))
            } footer: {
                Text(tr("这些应用自行处理 ⌘Q。移除后会恢复原来的动画规则。", "These apps handle ⌘Q themselves. Removing an exception restores its previous rule."))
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
        Menu(excluding ? tr("添加例外…", "Add Exception…") : tr("添加应用…", "Add App…")) {
            ForEach(runningApps(excluding: excluding), id: \.id) { app in
                Button(app.name) { add(app.id, excluding: excluding) }
            }
            Divider()
            Button(tr("从“应用程序”文件夹选择…", "Choose from Applications…")) {
                let panel = NSOpenPanel()
                panel.directoryURL = URL(filePath: "/Applications")
                panel.allowedContentTypes = [.application]
                panel.prompt = tr("添加", "Add")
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
            state.library.message = tr("HoldQuit 自身用于试按。", "HoldQuit is reserved for testing the shortcut.")
        } else if excluding {
            settings.exclude(id)
        } else if settings.isExcluded(id) {
            state.library.message = tr("请先把这个应用移出不拦截列表。", "Remove this app from the excluded list first.")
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
