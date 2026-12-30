import AppKit
import SwiftUI

final class AppDelegate: NSObject, NSApplicationDelegate {
    // Cold-start URLs can arrive via application(_:open:) before SwiftUI's
    // .onAppear has installed the handler; buffer them and flush once the
    // handler is set instead of silently dropping them.
    var onOpenURLs: (([URL]) -> Void)? {
        didSet {
            guard onOpenURLs != nil, !pendingURLs.isEmpty else { return }
            let urls = pendingURLs
            pendingURLs = []
            onOpenURLs?(urls)
        }
    }
    private var pendingURLs: [URL] = []

    /// True from launch until a short settle after first activation.
    /// URLs delivered while true are treated as cold-start by AppModel (Task 2).
    private(set) var isWithinColdStartURLWindow = true
    private var didScheduleColdStartWindowEnd = false

    func applicationDidFinishLaunching(_ notification: Notification) {
        removeForbiddenMenus()
        NotificationCenter.default.addObserver(
            self,
            selector: #selector(handleMenuUpdate),
            name: NSMenu.didAddItemNotification,
            object: nil
        )
        NotificationCenter.default.addObserver(
            self,
            selector: #selector(handleMenuUpdate),
            name: NSApplication.didUpdateNotification,
            object: nil
        )
        NotificationCenter.default.addObserver(
            self,
            selector: #selector(handleMenuUpdate),
            name: NSWindow.didBecomeKeyNotification,
            object: nil
        )
    }

    @objc private func handleMenuUpdate() {
        removeForbiddenMenus()
    }

    private func removeForbiddenMenus() {
        let removedMenus = Set(["Edit", "View", "Window", "編輯", "顯示方式", "視窗", "遊戲", "Game"])
        guard let mainMenu = NSApp.mainMenu else { return }
        mainMenu.items
            .filter { removedMenus.contains($0.title) }
            .forEach { mainMenu.removeItem($0) }
    }

    func applicationDidBecomeActive(_ notification: Notification) {
        guard !didScheduleColdStartWindowEnd else { return }
        didScheduleColdStartWindowEnd = true
        // Allow Launch Services to deliver cold-start open: slightly after activate.
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.75) { [weak self] in
            self?.isWithinColdStartURLWindow = false
        }
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        true
    }

    func application(_ application: NSApplication, open urls: [URL]) {
        if let onOpenURLs {
            onOpenURLs(urls)
        } else {
            pendingURLs.append(contentsOf: urls)
        }
    }
}

@main
struct BeanfunOTPApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate
    @StateObject private var model = AppModel()
    @StateObject private var updater = AppUpdater()

    /// SwiftUI delivers links while holding its update lock. Handling one can show
    /// a modal dialog, which must not run under that lock, so wait for the next
    /// run loop pass. (A main-queue block would stall the queue during the dialog.)
    private func open(_ urls: [URL], fromColdStart cold: Bool) {
        RunLoop.main.perform {
            MainActor.assumeIsolated {
                urls.forEach { model.handleOpenedURL($0, fromColdStart: cold) }
            }
        }
    }

    var body: some Scene {
        Window("CitrusGate", id: "main") {
            ContentView(model: model)
                .onAppear {
                    updater.attach(to: model)
                    appDelegate.onOpenURLs = { [appDelegate] urls in
                        open(urls, fromColdStart: appDelegate.isWithinColdStartURLWindow)
                    }
                }
                .onOpenURL { url in
                    open([url], fromColdStart: appDelegate.isWithinColdStartURLWindow)
                }
        }
        .windowStyle(.hiddenTitleBar)
        .defaultSize(width: 480, height: 660)
        .windowResizability(.contentSize)
        .commandsRemoved()
        .commands {
            CommandGroup(replacing: .sidebar) { }
            CommandGroup(replacing: .toolbar) { }
            CommandGroup(after: .appInfo) {
                Button("檢查 CitrusGate 更新…") { updater.checkForUpdates() }
                    .disabled(!updater.canCheckForUpdates || model.isBusy)
                Toggle("自動檢查更新", isOn: Binding(
                    get: { updater.automaticallyChecks }, set: { updater.setAutomaticallyChecks($0) }))
                Toggle("自動下載並安裝更新", isOn: Binding(
                    get: { updater.automaticallyInstalls }, set: { updater.setAutomaticallyInstalls($0) }))
                    .disabled(!updater.automaticallyChecks)
                Divider()
                Button("關閉並結束 CitrusGate") {
                    NSApp.terminate(nil)
                }
                .keyboardShortcut("w", modifiers: .command)
            }
            CommandGroup(replacing: .appTermination) {
                Button("結束 CitrusGate") {
                    NSApp.terminate(nil)
                }
                .keyboardShortcut("q", modifiers: .command)
            }
            CommandMenu("模式") {
                ForEach(AppMode.allCases) { mode in
                    Button {
                        model.setMode(mode)
                    } label: {
                        if model.mode == mode {
                            Label(mode.title, systemImage: "checkmark")
                        } else {
                            Text(mode.title)
                        }
                    }
                    .disabled(model.isBusy)
                }
            }
            CommandMenu("主程式") {
                Button("選擇主程式") {
                    model.chooseExecutable()
                }
                .disabled(model.isBusy)
                Button("下載主程式") {
                    if model.selectedGame?.id == GameDefinition.mapleStoryClassic.id {
                        model.downloadClassicClient()
                    } else {
                        model.downloadMapleStoryClient()
                    }
                }
                .disabled(model.isBusy)
                Button("更新主程式") {
                    if model.selectedGame?.id == GameDefinition.mapleStoryClassic.id {
                        model.updateClassicClient()
                    } else {
                        model.updateMapleStoryClient()
                    }
                }
                .disabled(model.isBusy)
            }
        }
    }
}
