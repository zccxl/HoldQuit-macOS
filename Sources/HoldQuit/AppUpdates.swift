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

    func start() {
        guard Bundle.main.bundleIdentifier == "com.holdquit.app", controller == nil else { return }
        let controller = SPUStandardUpdaterController(startingUpdater: true, updaterDelegate: nil, userDriverDelegate: nil)
        self.controller = controller
        controller.updater.publisher(for: \.canCheckForUpdates)
            .sink { [weak self] in self?.canCheck = $0 }
            .store(in: &observations)
        controller.updater.publisher(for: \.automaticallyChecksForUpdates)
            .sink { [weak self] in self?.automatic = $0 }
            .store(in: &observations)
        available = true
    }

    func check() {
        guard canCheck else { return }
        NSApp.activate()
        controller?.checkForUpdates(nil)
    }
}
