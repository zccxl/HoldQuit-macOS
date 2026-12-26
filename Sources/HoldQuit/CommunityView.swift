import HoldQuitCore
import SwiftUI

@MainActor @Observable
final class CommunityStore {
    var selection: String?
    private(set) var items: [CommunityCatalog.Item] = []
    private(set) var loading = false
    private(set) var offline = false
    private(set) var installing: String?

    init() {
        let url = Bundle.main.url(forResource: "community", withExtension: "json")
            ?? URL(filePath: "docs/community/catalog.json")
        if let data = try? Data(contentsOf: url), let catalog = try? CommunityCatalog.decode(data) {
            items = catalog.items
        }
    }

    func refresh() async {
        guard !loading else { return }
        loading = true
        defer { loading = false }
        do {
            let catalog = try await Self.download()
            try Task.checkCancellation()
            items = catalog.items
            offline = false
        } catch {
            if !Task.isCancelled { offline = true }
        }
    }

    private nonisolated static func download() async throws -> CommunityCatalog {
        let url = URL(string: "https://zccxl.github.io/HoldQuit-macOS/community/catalog.json")!
        let request = URLRequest(url: url, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 12)
        let (bytes, response) = try await URLSession.shared.bytes(for: request)
        guard let http = response as? HTTPURLResponse, http.statusCode == 200, http.url == url,
            http.expectedContentLength <= CommunityCatalog.byteLimit else {
            bytes.task.cancel()
            throw URLError(.badServerResponse)
        }
        var data = Data()
        for try await byte in bytes {
            guard data.count < CommunityCatalog.byteLimit else {
                bytes.task.cancel()
                throw URLError(.dataLengthExceedsMaximum)
            }
            data.append(byte)
        }
        return try CommunityCatalog.decode(data)
    }

    func install(_ effect: EffectManifest, in library: EffectLibrary) async {
        guard installing == nil else { return }
        installing = effect.id
        defer { installing = nil }
        do {
            try await library.save(effect, replacing: nil)
        } catch {
            library.message = error.localizedDescription
        }
    }
}

struct CommunityView: View {
    let state: AppState
    private var store: CommunityStore { state.community }
    private var selected: CommunityCatalog.Item? {
        store.items.first { $0.id == store.selection }
    }

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Text(tr("社区动画", "Community Effects")).font(.title2.bold())
                Spacer()
                if store.loading { ProgressView().controlSize(.small) }
                Button { Task { await store.refresh() } } label: {
                    Image(systemName: "arrow.clockwise")
                }
                .disabled(store.loading)
                .help(tr("刷新商店", "Refresh Store"))
            }
            .padding(.horizontal, 20).padding(.vertical, 14)

            if store.offline {
                Text(tr("无法更新商店，当前显示本地目录。", "Couldn’t refresh. Showing the local catalog."))
                    .font(.callout).foregroundStyle(.secondary).padding(.bottom, 10)
            }
            if store.selection != nil && selected == nil && !store.loading {
                Text(tr("找不到链接中的动画，请刷新目录。", "Effect unavailable. Refresh the store to try again."))
                    .foregroundStyle(.secondary).padding(.bottom, 10)
            }
            ScrollView {
                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 14), count: 3), spacing: 18) {
                    ForEach(orderedItems) { item in
                        card(item)
                    }
                }
                .padding(.horizontal, 20).padding(.vertical, 5)
            }
            .id(store.selection)
            Divider()
            HStack {
                Text(tr("添加后可在动画库编辑，或按应用分配。", "Edit added effects in Library or assign them in App Rules."))
                    .foregroundStyle(.secondary).font(.callout)
                Spacer()
                Link(tr("提交动画 ↗", "Contribute ↗"),
                    destination: URL(string: "https://github.com/zccxl/HoldQuit-macOS/blob/main/docs/community/README.md")!)
            }
            .padding(18)
        }
        .task { await store.refresh() }
    }

    private var orderedItems: [CommunityCatalog.Item] {
        guard let selected else { return store.items }
        return [selected] + store.items.filter { $0.id != selected.id }
    }

    private func card(_ item: CommunityCatalog.Item) -> some View {
        let effect = item.effect
        let local = state.library.catalog.find(item.id)
        let isDefault = state.selectedEffect.id == item.id
        return VStack(alignment: .leading, spacing: 7) {
            Button { state.previewEffect(effect) } label: {
                EffectThumbnail(effect: effect)
                    .frame(height: 116)
                    .overlay(alignment: .bottomTrailing) {
                        Image(systemName: "play.circle.fill").font(.title2).foregroundStyle(.white).padding(9)
                    }
                    .overlay {
                        if item.id == store.selection {
                            RoundedRectangle(cornerRadius: 10).strokeBorder(Color.accentColor, lineWidth: 2)
                        }
                    }
            }
            .buttonStyle(.plain)
            .accessibilityLabel(tr("预览 ", "Preview ") + effect.displayName)
            Text(effect.displayName).fontWeight(.semibold).lineLimit(1).help(effect.displayName)
            Text("@" + item.author).font(.callout).foregroundStyle(.secondary).lineLimit(1)
            if let local {
                if local == effect {
                    Button(isDefault ? tr("当前默认", "Current Default") : tr("设为默认", "Set as Default")) {
                        state.settings.effectID = item.id
                        state.previewEffect(effect)
                    }
                    .disabled(isDefault)
                } else {
                    Label(tr("已有本地版本", "Local version exists"), systemImage: "checkmark.circle")
                        .font(.callout).help(tr("已保留本地修改。", "Your local edits are preserved."))
                }
            } else {
                Button {
                    Task { await store.install(effect, in: state.library) }
                } label: {
                    Label(store.installing == item.id ? tr("正在添加…", "Adding…") : tr("添加到动画库", "Add to Library"),
                        systemImage: "plus")
                }
                .disabled(store.installing != nil)
            }
        }
    }
}
