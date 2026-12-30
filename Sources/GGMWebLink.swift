import Foundation

/// A `gamaniagames://` link opened by the Beanfun web page, checked and decoded
/// offline. Any web page can open this scheme, so every value that later reaches
/// a request body or the game's arguments is validated here.
struct GGMWebLink: Equatable {
    static let scheme = "gamaniagames"

    let game: GameDefinition
    let sn: String
    let credential: Credential
    let accountID: String

    /// What the link offers in exchange for an OTP. `ggm.js` adds `WebToken` and
    /// `SecretCode` beside `Data` only when the page has them (seen with Elsword);
    /// otherwise the ticket is inside `Data` (seen with MapleStory).
    enum Credential: Equatable {
        case launchTicket(String)
        case webToken(String, secretCode: String, ppppp: String, createTime: String)
    }

    static func handles(_ url: URL) -> Bool {
        url.scheme?.lowercased() == scheme
    }

    /// Fields outside `Data`. `SN` exists only here, never in the decrypted `Data`.
    struct Envelope: Equatable {
        let sn: String
        let command: String
        let data: String
        let webToken: String?
        let secretCode: String?
    }

    /// Splits the raw text on `&&&&`. `URLComponents` is unsuitable: the link has
    /// no query, and `Region` contains a raw `;`.
    static func envelope(from link: String) throws -> Envelope {
        guard let separator = link.range(of: "://"),
              link[..<separator.lowerBound].lowercased() == scheme else {
            throw GGMWebLinkError.malformed
        }
        var fields: [String: String] = [:]
        let pieces = String(link[separator.upperBound...]).components(separatedBy: "&&&&")
        for (index, piece) in pieces.enumerated() {
            guard let equals = piece.firstIndex(of: "=") else { continue }
            let raw = String(piece[piece.index(after: equals)...])
            var value = raw.removingPercentEncoding ?? raw
            // Browsers may append "/" because the payload sits in the host position.
            while index == pieces.count - 1, value.hasSuffix("/") { value.removeLast() }
            fields[piece[..<equals].lowercased()] = value
        }
        func required(_ name: String) throws -> String {
            guard let value = fields[name.lowercased()], !value.isEmpty else {
                throw GGMWebLinkError.missingField(name)
            }
            return value
        }
        let sn = try required("SN")
        let command = try required("Cmd")
        let data = try required("Data")
        guard sn.range(of: #"\A[0-9A-Fa-f]{8}(-[0-9A-Fa-f]{4}){3}-[0-9A-Fa-f]{12}\z"#, options: .regularExpression) != nil else { throw GGMWebLinkError.invalidField("SN") }
        // 06009 exchanges its ticket through GameSync instead of carrying it in Data.
        guard ["06004", "06006"].contains(command) else { throw GGMWebLinkError.unsupportedCommand(command) }
        return Envelope(sn: sn, command: command, data: data,
                        webToken: fields["webtoken"], secretCode: fields["secretcode"])
    }

    static func parse(_ link: String) throws -> GGMWebLink {
        let envelope = try envelope(from: link)
        let params: [String: String]
        do {
            params = try GGMDataParam.decryptParam(envelope.data)
        } catch {
            throw GGMWebLinkError.undecryptableData
        }
        guard let code = params["ServiceCode"], !code.isEmpty else { throw GGMWebLinkError.missingField("ServiceCode") }
        guard let region = params["ServiceRegion"], !region.isEmpty else { throw GGMWebLinkError.missingField("ServiceRegion") }
        let listed = GameDefinition.all.first { $0.serviceCode == code && $0.serviceRegion == region }
        guard let game = listed, game.supportsWebLaunch else {
            throw GGMWebLinkError.unsupportedGame(name: listed?.name)
        }
        let credential = try credential(envelope: envelope, params: params)
        guard let account = params["ServiceAccount"], !account.isEmpty else {
            throw GGMWebLinkError.missingAccount(availableKeys: params.keys.sorted())
        }
        guard isSafeAccountID(account) else { throw GGMWebLinkError.invalidField("ServiceAccount") }
        return GGMWebLink(game: game, sn: envelope.sn, credential: credential, accountID: account)
    }

    private static func credential(envelope: Envelope, params: [String: String]) throws -> Credential {
        if let ticket = params["LaunchTicket"], !ticket.isEmpty {
            guard ticket.utf8.count == 64, ticket.utf8.allSatisfy(isASCIIHex) else {
                throw GGMWebLinkError.invalidField("LaunchTicket")
            }
            return .launchTicket(ticket)
        }
        let webToken = envelope.webToken ?? "", secretCode = envelope.secretCode ?? ""
        let missing = [("WebToken", webToken), ("SecretCode", secretCode)].filter { $0.1.isEmpty }.map { $0.0 }
        guard missing.isEmpty else {
            throw GGMWebLinkError.missingCredential(missing: missing, availableKeys: params.keys.sorted())
        }
        // These go into a query string as they are, so nothing may end a value early.
        func checked(_ name: String, _ value: String?, _ pattern: String) throws -> String {
            guard let value, !value.isEmpty else { throw GGMWebLinkError.missingField(name) }
            guard value.range(of: pattern, options: .regularExpression) != nil else {
                throw GGMWebLinkError.invalidField(name)
            }
            return value
        }
        let token = #"\A[A-Za-z0-9+/=_.~-]{1,512}\z"#
        let createTime = params["CreateTime"].map {
            ($0.removingPercentEncoding ?? $0).replacingOccurrences(of: "+", with: " ")
        }
        return .webToken(
            try checked("WebToken", webToken, token),
            secretCode: try checked("SecretCode", secretCode, token),
            ppppp: try checked("ppppp", params["ppppp"], #"\A[A-Za-z0-9]{1,128}\z"#),
            createTime: try checked("CreateTime", createTime, #"\A[0-9][0-9 :./-]{7,31}\z"#)
        )
    }

    private static func isASCIIHex(_ byte: UInt8) -> Bool {
        (48...57).contains(byte) || (65...70).contains(byte) || (97...102).contains(byte)
    }

    /// The account becomes a game argument: no spaces, quotes or leading dash.
    private static func isSafeAccountID(_ value: String) -> Bool {
        value.range(of: #"\A[A-Za-z0-9_][A-Za-z0-9_.@-]{0,63}\z"#, options: .regularExpression) != nil
    }
}

enum GGMWebLinkError: LocalizedError, Equatable {
    case malformed
    case missingField(String)
    case invalidField(String)
    case unsupportedCommand(String)
    case undecryptableData
    case unsupportedGame(name: String?)
    case missingCredential(missing: [String], availableKeys: [String])
    case missingAccount(availableKeys: [String])

    var errorDescription: String? {
        switch self {
        case .malformed: return "網頁啟動連結格式不正確。"
        case .missingField(let name): return "網頁啟動連結缺少 \(name)，無法啟動遊戲。"
        case .invalidField(let name): return "網頁啟動連結的 \(name) 格式不正確，無法啟動遊戲。"
        case .unsupportedCommand: return "不支援這種網頁啟動方式。"
        case .undecryptableData: return "無法解開網頁啟動連結的內容，Beanfun 可能已變更格式。"
        case .unsupportedGame(let name):
            let subject = name.map { "「\($0)」" } ?? "其他遊戲"
            return "這是\(subject)的啟動連結，CitrusGate 的網頁啟動目前支援\(Self.supportedGameNames)。"
        case .missingCredential: return "網頁啟動連結缺少取得 OTP 所需的資料，請改用 CitrusGate 掃描登入後啟動。"
        case .missingAccount: return "網頁啟動連結沒有遊戲帳號，請改用 CitrusGate 掃描登入後啟動。"
        }
    }

    private static var supportedGameNames: String {
        GameDefinition.all.filter(\.supportsWebLaunch).map(\.name).joined(separator: "、")
    }

    /// Safe for the log: field names and a numeric command only, never other values.
    var logDescription: String {
        switch self {
        case .missingCredential(let missing, let keys):
            return "沒有 LaunchTicket，也缺少 \(missing.joined(separator: "、"))，Data 欄位：\(keys.joined(separator: ", "))"
        case .missingAccount(let keys):
            return "缺少 ServiceAccount，Data 欄位：\(keys.joined(separator: ", "))"
        case .unsupportedCommand(let command)
            where command.range(of: #"\A[0-9]{1,8}\z"#, options: .regularExpression) != nil:
            return "不支援的 Cmd：\(command)"
        default:
            return errorDescription ?? "未知錯誤"
        }
    }
}

/// Keeps one ticket from being redeemed twice. A ticket counts as used only once
/// its OTP request is about to go out, so a link refused earlier can be retried.
struct GGMWebLinkGate {
    private var usedSNs: Set<String> = []

    func isUsed(_ sn: String) -> Bool { usedSNs.contains(sn.lowercased()) }

    /// Returns false when the ticket was already used.
    mutating func markUsed(_ sn: String) -> Bool {
        usedSNs.insert(sn.lowercased()).inserted
    }
}

/// The user's answer when a link arrives before CitrusGate was chosen for it.
enum GGMWebLaunchChoice {
    case handleHere
    case giveBack
    case cancel
}

/// Wording for who receives `gamaniagames://`. Unlike NexonPlug this is optional,
/// so a link that goes elsewhere is a choice to offer, not a problem to fix.
enum GGMWebLinkCopy {
    /// macOS may route the link here without anyone choosing it, so being the
    /// handler is not enough: the user must also have agreed.
    static func isActive(_ check: NexonPlugLinkCheck, accepted: Bool) -> Bool {
        check.isLinked && accepted
    }

    static func detail(_ check: NexonPlugLinkCheck, accepted: Bool) -> String {
        switch check.state {
        case .linked where !accepted: return "macOS 已將連結指向 CitrusGate，啟用後才會用來啟動遊戲"
        case .linked: return "Beanfun 網頁的啟動按鈕由 CitrusGate 處理"
        case .unregistered: return "可由 CitrusGate 接收 Beanfun 網頁的啟動按鈕"
        case .otherApp(let name): return "Beanfun 網頁的啟動按鈕目前由「\(name)」處理"
        case .otherCopy(let url): return "目前指向另一個 CitrusGate：\(NexonPlugLinkCopy.abbreviated(url))"
        case .temporaryLocation: return "請先把 CitrusGate 移到「應用程式」再設定"
        }
    }

    static func claimTitle(_ check: NexonPlugLinkCheck, accepted: Bool) -> String? {
        switch check.state {
        case .linked where !accepted: return "啟用"
        case .linked, .temporaryLocation: return nil
        case .unregistered, .otherApp, .otherCopy: return "改由 CitrusGate 處理"
        }
    }
}
