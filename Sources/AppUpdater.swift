import Combine
import Foundation
import Sparkle

/// Keeps CitrusGate itself up to date through Sparkle. The feed URL, public key
/// and default schedule are in Info.plist; Sparkle stores the user's choices.
///
/// This is the only file that imports Sparkle, so tests and UI previews build
/// without the framework.
@MainActor
final class AppUpdater: NSObject, ObservableObject {
    @Published private(set) var canCheckForUpdates = false
    @Published private(set) var automaticallyChecks = false
    @Published private(set) var automaticallyInstalls = false

    private var controller: SPUStandardUpdaterController!
    private weak var model: AppModel?
    private var observers: Set<AnyCancellable> = []
    private var startWait: AnyCancellable?
    private var relaunchWait: AnyCancellable?
    private var didAttach = false

    private static let startDelay: TimeInterval = 3

    override init() {
        super.init()
        controller = SPUStandardUpdaterController(startingUpdater: false, updaterDelegate: self, userDriverDelegate: nil)
        let updater = controller.updater
        updater.publisher(for: \.canCheckForUpdates)
            .sink { [weak self] in self?.canCheckForUpdates = $0 }.store(in: &observers)
        updater.publisher(for: \.automaticallyChecksForUpdates)
            .sink { [weak self] in self?.automaticallyChecks = $0 }.store(in: &observers)
        updater.publisher(for: \.automaticallyDownloadsUpdates)
            .sink { [weak self] in self?.automaticallyInstalls = $0 }.store(in: &observers)
    }

    /// Starts the schedule once the app has settled, so an update window never
    /// lands on top of a launch that a web link has just begun.
    func attach(to model: AppModel) {
        guard !didAttach else { return }
        didAttach = true
        self.model = model
        model.checkForAppUpdate = { [weak self] in self?.checkForUpdates() }
        DispatchQueue.main.asyncAfter(deadline: .now() + Self.startDelay) { [weak self, weak model] in
            guard let self, let model else { return }
            self.startWait = self.whenIdle(model) { [weak self] in self?.controller.startUpdater() }
        }
    }

    func checkForUpdates() {
        controller.checkForUpdates(nil)
    }

    func setAutomaticallyChecks(_ enabled: Bool) {
        controller.updater.automaticallyChecksForUpdates = enabled
    }

    func setAutomaticallyInstalls(_ enabled: Bool) {
        controller.updater.automaticallyDownloadsUpdates = enabled
    }

    /// Runs `action` once, as soon as no login, launch or game update is running.
    private func whenIdle(_ model: AppModel, _ action: @escaping () -> Void) -> AnyCancellable {
        model.$isBusy.combineLatest(model.$launchUIPhase)
            .receive(on: RunLoop.main)
            .filter { [weak model] _ in model?.areLaunchButtonsDisabled == false }
            .first()
            .sink { _ in action() }
    }
}

extension AppUpdater: SPUUpdaterDelegate {
    func updater(_ updater: SPUUpdater, mayPerform updateCheck: SPUUpdateCheck) throws {
        guard updateCheck == .updatesInBackground, let model,
              model.areLaunchButtonsDisabled || model.quitAfterSuccessfulWebLaunch else { return }
        throw NSError(domain: "CitrusGate.AppUpdater", code: 1,
                      userInfo: [NSLocalizedDescriptionKey: "正在登入、啟動或更新遊戲，稍後再檢查 CitrusGate 更新。"])
    }

    /// Relaunching would cut off a login, launch or game update, so wait for it.
    func updater(_ updater: SPUUpdater, shouldPostponeRelaunchForUpdate item: SUAppcastItem,
                 untilInvokingBlock installHandler: @escaping () -> Void) -> Bool {
        guard let model, model.areLaunchButtonsDisabled else { return false }
        relaunchWait = whenIdle(model, installHandler)
        return true
    }
}
