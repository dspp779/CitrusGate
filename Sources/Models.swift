import AppKit
import Foundation

struct GameAccount: Identifiable, Hashable {
    let id: String
    let sn: String
    let displayName: String
}

struct BeanfunQRSession {
    let sessionKey: String
    let verificationToken: String
    let loginURL: URL
    let image: NSImage
    let deepLink: String
    let createdAt: Date
}

enum QRLoginStatus: Equatable {
    case waiting(String)
    case confirmed
    case expired
}

enum ClassicUpdateStatus: Equatable {
    case none
    case checking
    case upToDate
    case updateAvailable
    case completed
    case maintenanceOrError(String)
}

enum NexonPlugHandlerStatus {
    static func isBound(currentHandlerBundleID: String?, selfBundleID: String) -> Bool {
        guard let currentHandlerBundleID else { return false }
        return currentHandlerBundleID == selfBundleID
    }
}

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

enum ClientUpdateUI {
    static func forceUpdateButtonTitle(gameID: String) -> String {
        gameID == GameDefinition.mapleStoryClassic.id ? "完整下載" : "檢查並修復檔案"
    }

    static func showsCheckButton(_ status: ClassicUpdateStatus) -> Bool {
        status == .none || status == .completed
    }

    static func showsPrimaryUpdateButton(_ status: ClassicUpdateStatus) -> Bool {
        status == .updateAvailable
    }

    static func showsForceUpdateButton(_ status: ClassicUpdateStatus) -> Bool {
        switch status {
        case .upToDate, .completed, .maintenanceOrError: return true
        default: return false
        }
    }

    static func statusCaption(_ status: ClassicUpdateStatus) -> String? {
        switch status {
        case .upToDate: return "版本檢查完成"
        case .completed: return "本次更新已完成"
        case .updateAvailable: return "發現可用更新"
        case let .maintenanceOrError(message): return message
        case .none, .checking: return nil
        }
    }
}

struct OTPResult: Equatable {
    let value: String
    let retrievedAt: Date
    let commandLine: String
}

enum GameLaunchStyle: String, Hashable {
    case mapleStory
    case mabinogi
    case elsword
    case manual
}

enum BeanfunAccountFlow: String, Hashable {
    case gameZone
    case accountsManagement
}

enum GameAuthFlow: String, Hashable {
    case beanfunQR
    case webNexonPlug
}

struct GameDefinition: Identifiable, Hashable {
    let id: String
    let name: String
    let serviceCode: String
    let serviceRegion: String
    let imageName: String
    let executableName: String
    let launchStyle: GameLaunchStyle
    let accountFlow: BeanfunAccountFlow
    let authFlow: GameAuthFlow

    var serviceKey: String { "\(serviceCode)_\(serviceRegion)" }

    var supportsAutomaticLogin: Bool { launchStyle != .manual }

    var loginURL: URL? {
        switch authFlow {
        case .beanfunQR:
            return nil
        case .webNexonPlug:
            return URL(string: "https://maplestoryclassic.beanfun.com/Main")
        }
    }

    var usesBeanfunQR: Bool { authFlow == .beanfunQR }

    func gameArguments(accountID: String, otp: String) -> [String] {
        switch launchStyle {
        case .mapleStory:
            return ["tw.login.maplestory.beanfun.com", "8484", "BeanFun", accountID, otp]
        case .mabinogi:
            return ["/N:\(accountID)", "/V:\(otp)", "/T:gamania"]
        case .elsword:
            return [accountID, otp, "TW"]
        case .manual:
            return []
        }
    }

    func openArguments(
        executablePath: String,
        accountID: String,
        otp: String,
        launcher: OpenLauncher = .defaultApplication
    ) -> [String] {
        OpenLaunchArguments.build(
            executablePath: executablePath,
            gameArguments: gameArguments(accountID: accountID, otp: otp),
            launcher: launcher
        )
    }

    func commandLine(accountID: String, otp: String) -> String {
        gameArguments(accountID: accountID, otp: otp).joined(separator: " ")
    }

    static let mapleStory = GameDefinition(
        id: "maplestory",
        name: "新楓之谷",
        serviceCode: "610074",
        serviceRegion: "T9",
        imageName: "maplestory-logo.png",
        executableName: "MapleStory.exe",
        launchStyle: .mapleStory,
        accountFlow: .gameZone,
        authFlow: .beanfunQR
    )

    static let mapleStoryClassic = GameDefinition(
        id: "maplestory-classic",
        name: "新楓之谷：經典版",
        serviceCode: "2982",
        serviceRegion: "CL",
        imageName: "maplestory-classic.jpg",
        executableName: "Maplestory_Classic.exe",
        launchStyle: .manual,
        accountFlow: .gameZone,
        authFlow: .webNexonPlug
    )

    static let all: [GameDefinition] = [
        mapleStory,
        mapleStoryClassic,
        GameDefinition(
            id: "mabinogi",
            name: "新瑪奇",
            serviceCode: "600309",
            serviceRegion: "A2",
            imageName: "mabinogi.jpg",
            executableName: "mabinogi.exe",
            launchStyle: .mabinogi,
            accountFlow: .gameZone,
            authFlow: .beanfunQR
        ),
        GameDefinition(
            id: "elsword",
            name: "艾爾之光",
            serviceCode: "300148",
            serviceRegion: "AF",
            imageName: "elsword-logo.png",
            executableName: "elsword.exe",
            launchStyle: .elsword,
            accountFlow: .gameZone,
            authFlow: .beanfunQR
        ),
    ]
}

enum AppMode: String, CaseIterable, Identifiable {
    case standard
    case advanced

    static let defaultMode: AppMode = .standard

    var id: Self { self }

    var title: String {
        switch self {
        case .standard: return "一般模式"
        case .advanced: return "進階模式"
        }
    }
}

enum MapleStoryLaunch {
    static let host = "tw.login.maplestory.beanfun.com"
    static let port = "8484"
    static let provider = "BeanFun"

    static func gameArguments(accountID: String, otp: String) -> [String] {
        GameDefinition.mapleStory.gameArguments(accountID: accountID, otp: otp)
    }

    static func openArguments(
        executablePath: String,
        accountID: String,
        otp: String
    ) -> [String] {
        GameDefinition.mapleStory.openArguments(
            executablePath: executablePath,
            accountID: accountID,
            otp: otp
        )
    }

    static func commandLine(accountID: String, otp: String) -> String {
        GameDefinition.mapleStory.commandLine(accountID: accountID, otp: otp)
    }
}

enum AdvancedLaunchCommandStyle: String, CaseIterable, Identifiable {
    case open
    case nexonWine

    var id: Self { self }

    var title: String {
        switch self {
        case .open: return "open"
        case .nexonWine: return "Nexon Launcher Wine"
        }
    }
}

enum OpenLauncher: Equatable {
    case defaultApplication
    case cyder
    case cyderMapleStoryOEM

    static let cyderBundleIdentifier = "local.cyder.app"
    static let cyderMapleStoryOEMBundleIdentifier = "local.cyder.maplestory-oem25"

    static func cyder(for game: GameDefinition) -> OpenLauncher {
        game.id == GameDefinition.mapleStory.id ? .cyderMapleStoryOEM : .cyder
    }

    var openApplicationArguments: [String] {
        switch self {
        case .defaultApplication:
            return []
        case .cyder:
            return ["-b", Self.cyderBundleIdentifier]
        case .cyderMapleStoryOEM:
            return ["-b", Self.cyderMapleStoryOEMBundleIdentifier]
        }
    }
}

enum CyderInstallation {
    /// True when Launch Services can resolve Cyder 正式版 (`local.cyder.app`).
    static func isOfficialCyderInstalled(
        resolvePath: (String) -> String? = { bundleID in
            NSWorkspace.shared.absolutePathForApplication(withBundleIdentifier: bundleID)
        }
    ) -> Bool {
        guard let path = resolvePath(OpenLauncher.cyderBundleIdentifier), !path.isEmpty else {
            return false
        }
        return true
    }
}

enum OpenLaunchArguments {
    static func build(
        executablePath: String,
        gameArguments: [String],
        launcher: OpenLauncher = .defaultApplication
    ) -> [String] {
        var result = ["-n"]
        result += launcher.openApplicationArguments
        result.append(executablePath)
        if !gameArguments.isEmpty {
            result += ["--args"] + gameArguments
        }
        return result
    }
}

enum LaunchCommandBuilder {
    static func shellQuote(_ value: String) -> String {
        "'" + value.replacingOccurrences(of: "'", with: "'\\''") + "'"
    }

    static func openCommand(
        executablePath: String,
        game: GameDefinition,
        accountID: String,
        otp: String,
        launcher: OpenLauncher = .defaultApplication
    ) -> String {
        let quotedPath = shellQuote(executablePath)
        let args = game.gameArguments(accountID: accountID, otp: otp)
        let applicationFlag: String
        switch launcher {
        case .defaultApplication:
            applicationFlag = ""
        case .cyder:
            applicationFlag = "-b \(shellQuote(OpenLauncher.cyderBundleIdentifier)) "
        case .cyderMapleStoryOEM:
            applicationFlag = "-b \(shellQuote(OpenLauncher.cyderMapleStoryOEMBundleIdentifier)) "
        }
        if args.isEmpty {
            return "open -n \(applicationFlag)\(quotedPath)"
        }
        return "open -n \(applicationFlag)\(quotedPath) --args \(args.joined(separator: " "))"
    }

    static func nexonWineCommand(
        executablePath: String,
        accountID: String,
        otp: String
    ) -> String {
        let workdir = URL(fileURLWithPath: executablePath).deletingLastPathComponent().path
        let args = GameDefinition.mapleStory
            .gameArguments(accountID: accountID, otp: otp)
            .joined(separator: " ")
        let envExports = """
        export CX_ROOT=\(shellQuote(MapleStoryWineLauncher.cxRoot))
        export PATH="$CX_ROOT/MapleStory Launcher:$PATH"
        export LANG=zh_TW.UTF-8
        export LC_ALL=zh_TW.UTF-8
        export LC_CTYPE=zh_TW.UTF-8
        """
        return """
        \(envExports)

        wine --bottle \(MapleStoryWineLauncher.bottle) --wait-children --enable-alt-loader macdrv --workdir \(shellQuote(workdir)) \(shellQuote(executablePath)) \(args)
        """
    }

    static func fullCommand(
        style: AdvancedLaunchCommandStyle,
        game: GameDefinition,
        executablePath: String,
        accountID: String,
        otp: String
    ) -> String {
        if style == .nexonWine, game.id == GameDefinition.mapleStory.id {
            return nexonWineCommand(
                executablePath: executablePath,
                accountID: accountID,
                otp: otp
            )
        }
        return openCommand(
            executablePath: executablePath,
            game: game,
            accountID: accountID,
            otp: otp
        )
    }
}

struct GameStartData {
    let longPollingKey: String
    let accountID: String
    let sn: String
    let displayName: String
    let createTime: String
    let guardName: String
    let guardValue: String
    let ggmData: String
    /// SecretCode embedded directly in `game_start_step2.aspx`'s `m_objData` JS object.
    /// This is the SecretCode actually paired with this game-start session; when present
    /// it must be preferred over any value fetched separately from a different host/session
    /// (see `get_webstart_otp.ashx` "Secret codes do not match!" rejection).
    let secretCode: String
}

/// Official MapleStory web launch ticket for `GGMWebStart.exe`.
struct GGMLaunchTicket: Equatable {
    let region: String
    let sn: String
    let command: String
    let data: String

    var uri: String {
        BeanfunWebStartOTP.schemeURI(region: region, sn: sn, command: command, data: data)
    }

    func cyderOpenCommand(
        webStartPath: String = BeanfunWebStartOTP.defaultWebStartPath
    ) -> String {
        BeanfunWebStartOTP.cyderOpenCommand(uri: uri, webStartPath: webStartPath)
    }

    func schemeOpenCommand() -> String {
        BeanfunWebStartOTP.schemeOpenCommand(uri: uri)
    }
}

enum GGMLaunchTicketState: Equatable {
    case none
    case usable(GGMLaunchTicket)
    case consumed(GGMLaunchTicket)

    var ticket: GGMLaunchTicket? {
        switch self {
        case .none:
            return nil
        case .usable(let ticket), .consumed(let ticket):
            return ticket
        }
    }

    var isUsable: Bool {
        if case .usable = self { return true }
        return false
    }

    mutating func consume() {
        if case .usable(let ticket) = self {
            self = .consumed(ticket)
        }
    }
}

enum AppScreen: Equatable {
    case games
    case welcome
    case qr
    case accounts
    case otp
    case classic
}

enum BeanfunError: LocalizedError {
    case invalidURL(String)
    case http(Int, String, String)
    case network(String)
    case parse(String)
    case rejected(String)
    case expired(String)
    case cancelled

    static let defaultExpiredMessage = "登入階段已過期，請重新取得 QR Code 並掃描登入"

    var errorDescription: String? {
        switch self {
        case let .invalidURL(value):
            return "URL 無效：\(value)"
        case let .http(status, url, body):
            return "HTTP \(status)：\(url)\n\(body.prefix(300))"
        case let .network(message):
            return "連線失敗：\(message)"
        case let .parse(message):
            return "解析失敗：\(message)"
        case let .rejected(message):
            return "Beanfun 拒絕請求：\(message)"
        case let .expired(message):
            return message.isEmpty ? Self.defaultExpiredMessage : message
        case .cancelled:
            return "操作已取消"
        }
    }

    var isSessionExpired: Bool {
        switch self {
        case .expired:
            return true
        case let .parse(message), let .rejected(message):
            let lower = message.lowercased()
            return lower.contains("登入") || lower.contains("逾時") || lower.contains("session")
                || lower.contains("longpolling key") || lower.contains("expired") || lower.contains("webtoken")
        case let .http(status, _, body):
            if status == 401 || status == 403 { return true }
            let lower = body.lowercased()
            return lower.contains("login") || lower.contains("登入")
        default:
            return false
        }
    }
}


/// User-facing wording for each NexonPlug link problem, kept beside the check so
/// the readiness list and the classic screen say the same thing.
enum NexonPlugLinkCopy {
    static func title(_ check: NexonPlugLinkCheck) -> String {
        switch check.state {
        case .linked:
            return check.otherCopies.count == 1 ? "發現另一個 CitrusGate" : "發現 \(check.otherCopies.count) 個其他 CitrusGate"
        case .unregistered: return "網頁登入連結尚未設定"
        case .otherApp(let name): return "登入連結目前交給「\(name)」"
        case .otherCopy: return "登入連結指向另一個 CitrusGate"
        case .temporaryLocation: return "請先把 CitrusGate 移到「應用程式」"
        }
    }

    static func detail(_ check: NexonPlugLinkCheck) -> String {
        switch check.state {
        case .linked:
            return "舊版 Beanfun OTP 或其他副本和這個 App 共用識別碼，之後可能搶走登入連結。建議刪除不用的副本。"
        case .unregistered:
            return "官網按下「開始遊戲」時，需要由 CitrusGate 接收連結才能啟動經典版。"
        case .otherApp:
            return "官網按下「開始遊戲」時會開啟那個 App，而不是這裡。"
        case .otherCopy(let url):
            return "位置：\(abbreviated(url))。可能是舊版 Beanfun OTP 或下載資料夾裡的副本。"
        case .temporaryLocation:
            return "目前從下載暫存區或磁碟映像執行，路徑每次都可能改變，登入連結會失效。"
        }
    }

    static func readinessDetail(_ check: NexonPlugLinkCheck) -> String {
        check.state == .linked ? "已交由這個 CitrusGate 處理" : title(check)
    }

    static func fixTitle(_ check: NexonPlugLinkCheck) -> String? {
        switch check.state {
        case .linked, .temporaryLocation: return nil
        case .unregistered: return "設為由 CitrusGate 處理"
        case .otherApp: return "改由 CitrusGate 處理"
        case .otherCopy: return "改由這個 CitrusGate 處理"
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
