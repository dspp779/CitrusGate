import AppKit

/// Tells the user about a newer CitrusGate Legacy and opens the download page.
/// It never downloads or replaces the app.
final class AppReleaseNotice {
    private static let automaticKey = "AppReleaseCheckAutomatically"
    private static let lastCheckKey = "AppReleaseLastCheck"
    private static let skippedKey = "AppReleaseSkippedVersion"

    private let defaults = UserDefaults.standard
    private var isChecking = false
    /// The user asked while an automatic check was running; answer when it ends.
    private var userIsWaiting = false
    /// False while a login, launch or download should not be interrupted.
    private let canInterrupt: () -> Bool

    init(canInterrupt: @escaping () -> Bool) {
        self.canInterrupt = canInterrupt
    }

    private var currentVersion: String {
        return Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "0"
    }

    var checksAutomatically: Bool {
        get { return defaults.object(forKey: Self.automaticKey) as? Bool ?? true }
        set { defaults.set(newValue, forKey: Self.automaticKey) }
    }

    func checkAutomatically() {
        guard checksAutomatically, canInterrupt(),
              AppReleaseCheck.isDue(lastCheck: defaults.object(forKey: Self.lastCheckKey) as? Date, now: Date())
        else { return }
        check(userInitiated: false)
    }

    func check(userInitiated: Bool) {
        userIsWaiting = userIsWaiting || userInitiated
        guard !isChecking else { return }
        isChecking = true
        var request = URLRequest(url: AppReleaseCheck.latestReleaseAPI, cachePolicy: .reloadIgnoringLocalCacheData,
                                 timeoutInterval: 20)
        request.setValue("CitrusGate-Legacy/\(currentVersion)", forHTTPHeaderField: "User-Agent")
        request.setValue("application/vnd.github+json", forHTTPHeaderField: "Accept")
        URLSession.shared.dataTask(with: request) { [weak self] data, response, _ in
            let succeeded = (response as? HTTPURLResponse)?.statusCode == 200
            let release = succeeded ? data.flatMap(AppReleaseCheck.release(fromJSON:)) : nil
            // Alerts are modal; showing one from a main-queue block would stall that queue.
            RunLoop.main.perform { self?.finish(release, succeeded: succeeded) }
            CFRunLoopWakeUp(CFRunLoopGetMain())
        }.resume()
    }

    private func finish(_ release: AppReleaseCheck.Release?, succeeded: Bool) {
        isChecking = false
        let userInitiated = userIsWaiting
        userIsWaiting = false
        let current = currentVersion
        guard userInitiated || canInterrupt() else { return }
        if succeeded { defaults.set(Date(), forKey: Self.lastCheckKey) }

        if let release = release, AppReleaseCheck.isNewer(release.version, than: current) {
            guard userInitiated || defaults.string(forKey: Self.skippedKey) != release.version else { return }
            offer(release, current: current)
        } else if userInitiated {
            let alert = NSAlert()
            alert.messageText = succeeded ? "CitrusGate Legacy 已是最新版本" : "無法檢查更新"
            alert.informativeText = succeeded ? "目前版本：\(current)" : "請確認網路連線，稍後再試一次。"
            alert.addButton(withTitle: "好")
            alert.runModal()
        }
    }

    private func offer(_ release: AppReleaseCheck.Release, current: String) {
        let alert = NSAlert()
        alert.messageText = "CitrusGate Legacy \(release.version) 已推出"
        alert.informativeText = "目前版本是 \(current)。請從下載頁取得新版，再取代現有的 App。"
        alert.addButton(withTitle: "前往下載頁")
        alert.addButton(withTitle: "稍後提醒")
        alert.addButton(withTitle: "略過此版本")
        switch alert.runModal() {
        case .alertFirstButtonReturn: NSWorkspace.shared.open(AppReleaseCheck.downloadPage)
        case .alertThirdButtonReturn: defaults.set(release.version, forKey: Self.skippedKey)
        default: break
        }
    }
}
