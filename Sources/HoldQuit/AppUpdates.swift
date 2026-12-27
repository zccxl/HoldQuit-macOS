import AppKit
import Combine
import Observation
import Sparkle

@MainActor @Observable
final class AppUpdates {
    let version = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? ""
    private(set) var canCheck = false
    private(set) var available = false
    var automatic = false {
        didSet {
            guard let updater = controller?.updater, updater.automaticallyChecksForUpdates != automatic else { return }
            updater.automaticallyChecksForUpdates = automatic
        }
    }

    @ObservationIgnored private var controller: SPUStandardUpdaterController?
    @ObservationIgnored private var observations = Set<AnyCancellable>()

    func start(afterPermissionPrompt proceed: @escaping @MainActor () -> Void) {
        guard Bundle.main.bundleIdentifier == "com.holdquit.app", controller == nil else { return proceed() }
        let controller = SPUStandardUpdaterController(startingUpdater: true, updaterDelegate: nil, userDriverDelegate: nil)
        self.controller = controller
        controller.updater.publisher(for: \.canCheckForUpdates)
            .sink { [weak self] in self?.canCheck = $0 }
            .store(in: &observations)
        controller.updater.publisher(for: \.automaticallyChecksForUpdates)
            .sink { [weak self] in self?.automatic = $0 }
            .store(in: &observations)
        available = true

        // 只有未做过选择时才等 Sparkle 写入答复。明确拒绝也会写入 false。
        guard canCheck, UserDefaults.standard.object(forKey: "SUEnableAutomaticChecks") == nil else {
            return proceed()
        }
        controller.updater.publisher(for: \.automaticallyChecksForUpdates, options: [.new])
            .first()
            .receive(on: DispatchQueue.main)
            .sink { _ in proceed() }
            .store(in: &observations)
    }

    func check() {
        guard canCheck else { return }
        NSApp.activate()
        controller?.checkForUpdates(nil)
    }
}
