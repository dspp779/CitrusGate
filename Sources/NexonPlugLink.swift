import Foundation

// Shared by the Modern and Legacy apps (build-legacy.sh compiles this file too).

/// Where `NexonPlug://` links will actually go, compared with this running copy.
/// A bundle-ID match alone is not enough: an old "Beanfun OTP.app" or a second
/// download shares the ID, and Launch Services may pick that copy instead.
struct NexonPlugLinkCheck: Equatable {
    enum State: Equatable {
        case linked
        case unregistered
        case otherApp(name: String)
        case otherCopy(URL)
        /// Running from App Translocation or a read-only disk image: the path is
        /// temporary, so binding the link here would break on the next launch.
        case temporaryLocation
    }

    var state: State
    /// Other installed copies with this app's bundle ID (excluding this one and the Trash).
    var otherCopies: [URL]

    var isLinked: Bool { state == .linked }
    var needsAttention: Bool { state != .linked || !otherCopies.isEmpty }

    static let linkedPlaceholder = NexonPlugLinkCheck(state: .linked, otherCopies: [])

    static func evaluate(
        handlerBundleID: String?,
        handlerURL: URL?,
        handlerName: String?,
        selfBundleID: String,
        selfURL: URL,
        selfOnReadOnlyVolume: Bool = false,
        sameIDCopies: [URL]
    ) -> NexonPlugLinkCheck {
        let selfPath = canonicalPath(selfURL)
        let others = sameIDCopies
            .filter { canonicalPath($0) != selfPath && !canonicalPath($0).contains("/.Trash/") }
            .reduce(into: [URL]()) { result, url in
                if !result.contains(where: { canonicalPath($0) == canonicalPath(url) }) { result.append(url) }
            }
        if selfOnReadOnlyVolume || isTranslocated(selfPath) {
            return NexonPlugLinkCheck(state: .temporaryLocation, otherCopies: others)
        }
        guard let handlerBundleID, let handlerURL else {
            return NexonPlugLinkCheck(state: .unregistered, otherCopies: others)
        }
        guard handlerBundleID == selfBundleID else {
            let name = handlerName ?? handlerURL.deletingPathExtension().lastPathComponent
            return NexonPlugLinkCheck(state: .otherApp(name: name), otherCopies: others)
        }
        guard canonicalPath(handlerURL) == selfPath else {
            return NexonPlugLinkCheck(state: .otherCopy(handlerURL), otherCopies: others)
        }
        return NexonPlugLinkCheck(state: .linked, otherCopies: others)
    }

    static func canonicalPath(_ url: URL) -> String {
        url.resolvingSymlinksInPath().standardizedFileURL.path
    }

    static func isTranslocated(_ path: String) -> Bool {
        path.contains("/AppTranslocation/")
    }
}

/// User-facing wording for each NexonPlug link problem, kept beside the check so
/// the readiness list and the classic screen say the same thing.
enum NexonPlugLinkCopy {
    static func title(_ check: NexonPlugLinkCheck, appName: String = "CitrusGate") -> String {
        switch check.state {
        case .linked:
            return check.otherCopies.count == 1 ? "發現另一個 \(appName)" : "發現 \(check.otherCopies.count) 個其他 \(appName)"
        case .unregistered: return "網頁登入連結尚未設定"
        case .otherApp(let name): return "登入連結目前交給「\(name)」"
        case .otherCopy: return "登入連結指向另一個 \(appName)"
        case .temporaryLocation: return "請先把 \(appName) 移到「應用程式」"
        }
    }

    static func detail(_ check: NexonPlugLinkCheck, appName: String = "CitrusGate") -> String {
        switch check.state {
        case .linked:
            return "舊版 Beanfun OTP 或其他副本和這個 App 共用識別碼，之後可能搶走登入連結。建議刪除不用的副本。"
        case .unregistered:
            return "官網按下「開始遊戲」時，需要由 \(appName) 接收連結才能啟動經典版。"
        case .otherApp:
            return "官網按下「開始遊戲」時會開啟那個 App，而不是這裡。"
        case .otherCopy(let url):
            return "位置：\(abbreviated(url))。可能是舊版 Beanfun OTP 或下載資料夾裡的副本。"
        case .temporaryLocation:
            return "目前從下載暫存區或磁碟映像執行，路徑每次都可能改變，登入連結會失效。"
        }
    }

    static func readinessDetail(_ check: NexonPlugLinkCheck, appName: String = "CitrusGate") -> String {
        check.state == .linked ? "已交由這個 \(appName) 處理" : title(check, appName: appName)
    }

    static func fixTitle(_ check: NexonPlugLinkCheck, appName: String = "CitrusGate") -> String? {
        switch check.state {
        case .linked, .temporaryLocation: return nil
        case .unregistered: return "設為由 \(appName) 處理"
        case .otherApp: return "改由 \(appName) 處理"
        case .otherCopy: return "改由這個 \(appName) 處理"
        }
    }

    /// Copies worth showing in Finder: the stray handler first, then other duplicates.
    static func copiesToReveal(_ check: NexonPlugLinkCheck) -> [URL] {
        var urls: [URL] = []
        if case .otherCopy(let url) = check.state { urls.append(url) }
        for url in check.otherCopies where !urls.contains(url) { urls.append(url) }
        return urls
    }

    static func abbreviated(_ url: URL) -> String {
        (url.path as NSString).abbreviatingWithTildeInPath
    }
}
