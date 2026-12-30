import AppKit
import SwiftUI

// Standard-mode screens: game shelf → launch pad → scan → accounts.
// Every screen fills the fixed 480 × 660 window, starts below the transparent
// titlebar, and keeps its one primary action in the same bottom dock.

// MARK: - Shared pieces

enum StandardLayout {
    static let gutter: CGFloat = 24
    /// Height of the transparent titlebar strip that holds the traffic lights.
    static let titlebar: CGFloat = 40
    static let dockHeight: CGFloat = 48
}

struct StepRail: View {
    let steps: [String]
    /// 1-based index of the step in progress.
    let current: Int

    var body: some View {
        HStack(spacing: 8) {
            ForEach(Array(steps.enumerated()), id: \.offset) { index, title in
                if index > 0 {
                    Capsule()
                        .fill(index < current ? CitrusTheme.ok : CitrusTheme.hairline)
                        .frame(height: 1.5)
                        .frame(maxWidth: .infinity)
                }
                step(index + 1, title)
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(current > steps.count
            ? "\(steps.count) 個步驟皆已完成"
            : "第 \(current) 步，共 \(steps.count) 步：\(steps[current - 1])")
    }

    private func step(_ number: Int, _ title: String) -> some View {
        let done = number < current
        let active = number == current
        return HStack(spacing: 6) {
            ZStack {
                Circle()
                    .fill(done ? CitrusTheme.ok : active ? CitrusTheme.fill : Color.clear)
                Circle()
                    .strokeBorder(done || active ? Color.clear : CitrusTheme.secondary.opacity(0.6), lineWidth: 1.5)
                if done {
                    Image(systemName: "checkmark").font(.system(size: 9, weight: .bold)).foregroundStyle(Color.white)
                } else {
                    Text("\(number)").font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(active ? CitrusTheme.onFill : CitrusTheme.secondary)
                }
            }
            .frame(width: 20, height: 20)
            Text(title)
                .font(.system(size: 12.5, weight: active ? .semibold : .regular))
                .foregroundStyle(active ? Color.primary : CitrusTheme.secondary)
                .fixedSize()
        }
    }
}

enum ReadinessState { case ok, warn, pending, busy }

struct ReadinessRow: View {
    let state: ReadinessState
    let title: String
    var detail: String = ""
    var help: String? = nil
    var trailing: (title: String, action: () -> Void)? = nil
    var actions: AnyView? = nil

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            icon.frame(width: 20, height: 20)
            VStack(alignment: .leading, spacing: 3) {
                Text(title).font(.system(size: 13, weight: .semibold))
                    .fixedSize(horizontal: false, vertical: true)
                if !detail.isEmpty {
                    Text(detail).font(.system(size: 12)).foregroundStyle(CitrusTheme.secondary)
                        .lineLimit(3).truncationMode(.middle)
                        .fixedSize(horizontal: false, vertical: true)
                        .help(help ?? detail)
                }
                if let actions {
                    actions.padding(.top, 5)
                }
            }
            Spacer(minLength: 8)
            if let trailing {
                CitrusLinkButton(title: trailing.title, action: trailing.action)
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(state == .warn ? CitrusTheme.accent.opacity(0.09) : Color.clear)
        .accessibilityElement(children: .contain)
    }

    @ViewBuilder private var icon: some View {
        switch state {
        case .ok:
            Image(systemName: "checkmark.circle.fill").foregroundStyle(CitrusTheme.ok)
                .accessibilityLabel("已就緒")
        case .warn:
            Image(systemName: "exclamationmark.circle.fill").foregroundStyle(CitrusTheme.accent)
                .accessibilityLabel("需要處理")
        case .pending:
            Image(systemName: "clock").foregroundStyle(CitrusTheme.secondary)
                .accessibilityLabel("等待中")
        case .busy:
            ProgressView().controlSize(.small).accessibilityLabel("處理中")
        }
    }
}

struct ReadinessCard: View {
    let rows: [ReadinessRow]

    var body: some View {
        VStack(spacing: 0) {
            ForEach(Array(rows.enumerated()), id: \.offset) { index, row in
                if index > 0 { Divider().opacity(0.6) }
                row
            }
        }
        .background(CitrusTheme.surface)
        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(CitrusTheme.hairline))
    }
}

/// The only text-link button. It dims itself because a fixed colour would not.
struct CitrusLinkButton: View {
    let title: String
    let action: () -> Void
    @Environment(\.isEnabled) private var enabled

    var body: some View {
        Button(title, action: action)
            .buttonStyle(.plain)
            .font(.system(size: 12.5, weight: .semibold))
            .foregroundStyle(enabled ? CitrusTheme.accent : CitrusTheme.disabledLabel)
            .fixedSize()
    }
}

struct SectionLabel: View {
    let title: String
    var trailing: String? = nil
    var trailingColor: Color = CitrusTheme.secondary

    var body: some View {
        HStack {
            Text(title)
            Spacer()
            if let trailing { Text(trailing).foregroundStyle(trailingColor) }
        }
        .font(.system(size: 12, weight: .semibold))
        .foregroundStyle(CitrusTheme.secondary)
    }
}

/// Status line plus the primary button, pinned to the same place on every screen.
struct PrimaryDock<Button: View>: View {
    var status: String? = nil
    var busy = false
    @ViewBuilder let button: () -> Button

    var body: some View {
        VStack(spacing: 10) {
            if let status, !status.isEmpty {
                Label(status, systemImage: busy ? "hourglass" : "lock.shield")
                    .font(.system(size: 11.5))
                    .foregroundStyle(CitrusTheme.secondary)
                    .lineLimit(2)
                    .multilineTextAlignment(.center)
            }
            button()
        }
        .padding(.horizontal, StandardLayout.gutter)
        .padding(.bottom, StandardLayout.gutter)
    }
}

private let helpGuideURL = URL(string: "https://github.com/dspp779/CitrusGate/blob/main/docs/macos-player-guide.md")!
private let classicGuideURL = URL(string: "https://github.com/dspp779/CitrusGate/blob/main/docs/macos-player-guide-classic.md")!

// MARK: - Game shelf

struct GameShelfView: View {
    @ObservedObject var model: AppModel
    @State private var hovered: String?
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var featured: GameDefinition { model.lastGame ?? model.games[0] }
    private var others: [GameDefinition] { model.games.filter { $0.id != featured.id } }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            VStack(alignment: .leading, spacing: 4) {
                CitrusSectionHeading(title: "選擇遊戲")
                Text(model.lastGame.map { "上次遊玩：\($0.name)" } ?? "選擇要登入的遊戲")
                    .font(.system(size: 13)).foregroundStyle(CitrusTheme.secondary)
            }
            .padding(.top, StandardLayout.titlebar + 6)

            Button { model.selectGame(featured, autoPickExecutable: false) } label: {
                VStack(spacing: 0) {
                    GameArtwork(game: featured).frame(height: 186).clipped()
                    HStack(spacing: 12) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(featured.name).font(.system(size: 16, weight: .semibold))
                            Text(authLabel(featured)).font(.system(size: 12)).foregroundStyle(CitrusTheme.secondary)
                        }
                        Spacer()
                        Label(model.lastGame == nil ? "開始" : "繼續", systemImage: "arrow.right")
                            .labelStyle(TrailingIconLabelStyle())
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundStyle(CitrusTheme.onFill)
                            .padding(.horizontal, 14).frame(height: 30)
                            .background(Capsule().fill(CitrusTheme.fill))
                    }
                    .padding(.horizontal, 16)
                    .frame(height: 64)
                }
                .modifier(ShelfCardChrome(isHovered: hovered == featured.id, radius: 16))
            }
            .buttonStyle(.plain)
            .keyboardShortcut(.defaultAction)
            .onHover { hovered = $0 ? featured.id : nil }
            .accessibilityLabel("繼續\(featured.name)，\(authLabel(featured))")
            .padding(.top, 16)

            HStack(spacing: 12) {
                ForEach(others) { game in
                    Button { model.selectGame(game, autoPickExecutable: false) } label: {
                        VStack(alignment: .leading, spacing: 0) {
                            GameArtwork(game: game).frame(height: 128).clipped()
                            VStack(alignment: .leading, spacing: 2) {
                                Text(game.name).font(.system(size: 13.5, weight: .semibold))
                                    .lineLimit(2).fixedSize(horizontal: false, vertical: true)
                                Text(authLabel(game)).font(.system(size: 11.5)).foregroundStyle(CitrusTheme.secondary)
                            }
                            .padding(.horizontal, 12).padding(.vertical, 10)
                            Spacer(minLength: 0)
                        }
                        .frame(maxWidth: .infinity, minHeight: 204, maxHeight: 204, alignment: .top)
                        .modifier(ShelfCardChrome(isHovered: hovered == game.id, radius: 14))
                    }
                    .buttonStyle(.plain)
                    .onHover { hovered = $0 ? game.id : nil }
                    .accessibilityLabel("\(game.name)，\(authLabel(game))")
                }
            }
            .padding(.top, 12)

            Spacer(minLength: 0)
            HStack(spacing: 6) {
                Spacer()
                KeyCap("⌘1"); Text("–"); KeyCap("⌘4"); Text("快速選擇 ·")
                KeyCap("⏎"); Text(model.lastGame == nil ? "開始\(featured.name)" : "繼續上次的遊戲")
                Spacer()
            }
            .font(.system(size: 11.5))
            .foregroundStyle(CitrusTheme.secondary)
            .accessibilityHidden(true)
        }
        .padding(.horizontal, StandardLayout.gutter)
        .padding(.bottom, 20)
        .animation(reduceMotion ? nil : .easeOut(duration: 0.16), value: hovered)
        .background {
            // A button keeps only one shortcut, and the featured card already
            // owns Return, so ⌘1–⌘9 live on invisible buttons instead.
            ZStack {
                ForEach(Array(model.games.prefix(9).enumerated()), id: \.offset) { index, game in
                    Button("") { model.selectGame(game, autoPickExecutable: false) }
                        .keyboardShortcut(KeyEquivalent(Character("\(index + 1)")), modifiers: .command)
                }
            }
            .opacity(0)
            .accessibilityHidden(true)
        }
    }

    private func authLabel(_ game: GameDefinition) -> String {
        game.authFlow == .webNexonPlug ? "網頁登入" : "Gama Play 掃描登入"
    }
}

private struct ShelfCardChrome: ViewModifier {
    let isHovered: Bool
    let radius: CGFloat

    func body(content: Content) -> some View {
        content
            .background(CitrusTheme.surface)
            .clipShape(RoundedRectangle(cornerRadius: radius, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: radius, style: .continuous)
                .strokeBorder(isHovered ? CitrusTheme.accent : CitrusTheme.hairline, lineWidth: isHovered ? 2 : 1))
            .shadow(color: .black.opacity(isHovered ? 0.18 : 0.05), radius: isHovered ? 10 : 2, y: isHovered ? 6 : 1)
            .offset(y: isHovered ? -3 : 0)
            .contentShape(RoundedRectangle(cornerRadius: radius, style: .continuous))
    }
}

private struct KeyCap: View {
    let key: String
    init(_ key: String) { self.key = key }

    var body: some View {
        Text(key)
            .font(.system(size: 10.5, weight: .medium))
            .padding(.horizontal, 5).padding(.vertical, 1)
            .background(RoundedRectangle(cornerRadius: 4).fill(CitrusTheme.surface))
            .overlay(RoundedRectangle(cornerRadius: 4).strokeBorder(CitrusTheme.hairline))
    }
}

private struct TrailingIconLabelStyle: LabelStyle {
    func makeBody(configuration: Configuration) -> some View {
        HStack(spacing: 6) { configuration.title; configuration.icon }
    }
}

// MARK: - Launch pad

struct LaunchPadView: View {
    @ObservedObject var model: AppModel
    @Binding var showReadiness: Bool
    /// The status line as the screen opened; a different message later is an
    /// outcome (cancelled, link fixed, paths repaired) worth showing.
    @State private var openingStatus: String?
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var game: GameDefinition? { model.selectedGame }
    private var isClassic: Bool { game?.authFlow == .webNexonPlug }
    private var supportsClientUpdates: Bool {
        game?.id == GameDefinition.mapleStory.id || game?.id == GameDefinition.mapleStoryClassic.id
    }

    var body: some View {
        VStack(spacing: 0) {
            if let game {
                GameArtwork(game: game)
                    .frame(height: isClassic ? 150 : 176)
                    .frame(maxWidth: .infinity)
                    .clipped()
                    .overlay(alignment: .bottom) {
                        LinearGradient(colors: [.clear, .black.opacity(0.07)], startPoint: .top, endPoint: .bottom)
                            .frame(height: 44)
                    }
                    .overlay(alignment: .bottom) { Divider().opacity(0.5) }
            }
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    StepRail(steps: isClassic ? ["官網登入", "啟動遊戲"] : ["掃描登入", "選擇帳號", "啟動遊戲"],
                             current: isClassic && model.launchUIPhase == .launched ? 3 : 1)
                    SectionLabel(
                        title: "啟動前檢查",
                        trailing: attentionCount == 0 ? "全部就緒" : "\(attentionCount) 項需要處理",
                        trailingColor: attentionCount == 0 ? CitrusTheme.ok : CitrusTheme.accent
                    )
                    .padding(.top, 2)
                    ReadinessCard(rows: rows)
                }
                .padding(.horizontal, StandardLayout.gutter)
                .padding(.top, 16)
                .padding(.bottom, 8)
            }
            if !model.launchStatusText.isEmpty {
                LaunchToast(text: model.launchStatusText, launched: model.launchUIPhase == .launched)
                    .padding(.horizontal, StandardLayout.gutter)
                    .padding(.top, 10)
                    .transition(.opacity.combined(with: .move(edge: .bottom)))
            }
            PrimaryDock(status: showsStatus ? model.statusMessage : nil, busy: model.isBusy || model.isDownloadingGameClient) {
                if isClassic {
                    Button { model.openClassicLoginPage() } label: {
                        Label("開啟官網登入", systemImage: "arrow.up.right.square")
                    }
                    .buttonStyle(CitrusPrimaryButton())
                    .keyboardShortcut(.defaultAction)
                    .disabled(model.isBusy)
                } else {
                    Button { model.startLogin() } label: {
                        Label(model.isDownloadingGameClient ? "正在更新…" : model.isBusy ? "正在準備登入…" : "產生登入 QR Code", systemImage: "qrcode.viewfinder")
                    }
                    .buttonStyle(CitrusPrimaryButton())
                    .keyboardShortcut(.defaultAction)
                    .disabled(model.isBusy)
                }
            }
            .padding(.top, 10)
        }
        .onAppear { openingStatus = model.statusMessage }
        .animation(reduceMotion ? nil : .easeOut(duration: 0.2), value: model.launchStatusText)
    }

    private var showsStatus: Bool {
        if model.isBusy || model.isDownloadingGameClient { return true }
        if !model.launchStatusText.isEmpty { return false }
        return openingStatus != nil && model.statusMessage != openingStatus
    }

    private var rows: [ReadinessRow] {
        var rows = [executableRow]
        if supportsClientUpdates { rows.append(versionRow) }
        if isClassic { rows.append(linkRow) }
        rows.append(environmentRow)
        if game?.supportsWebLaunch == true { rows.append(webLinkRow) }
        return rows
    }

    private var attentionCount: Int { rows.filter { $0.state == .warn }.count }

    private var controlsDisabled: Bool { model.isDownloadingGameClient || model.isBusy }

    private var executableRow: ReadinessRow {
        guard let game else { return ReadinessRow(state: .pending, title: "遊戲主程式") }
        if model.isDownloadingGameClient && !model.hasValidExecutable {
            return ReadinessRow(state: .busy, title: "正在下載\(game.name)",
                                detail: model.classicDownloadStatus.isEmpty ? "正在準備下載…" : model.classicDownloadStatus)
        }
        if model.hasValidExecutable {
            return ReadinessRow(state: .ok, title: "遊戲主程式",
                                detail: URL(fileURLWithPath: model.executablePath).lastPathComponent,
                                help: model.executablePath,
                                trailing: (model.chooseExecutableTitle, { model.chooseExecutable() }))
        }
        return ReadinessRow(
            state: .warn,
            title: "找不到 \(game.executableName)",
            detail: supportsClientUpdates ? "下載完整用戶端，或指定已安裝的位置。" : "請指定已安裝的位置。",
            actions: AnyView(HStack(spacing: 8) {
                if supportsClientUpdates {
                    Button { download() } label: { Label("下載\(game.id == GameDefinition.mapleStoryClassic.id ? "經典版" : game.name)", systemImage: "arrow.down.circle") }
                        .buttonStyle(.citrusProminent)
                }
                Button(model.chooseExecutableTitle) { model.chooseExecutable() }.buttonStyle(.citrusSecondary)
            }
            .controlSize(.small)
            .disabled(controlsDisabled))
        )
    }

    private var versionRow: ReadinessRow {
        guard model.hasValidExecutable else {
            return ReadinessRow(state: .pending, title: "用戶端版本", detail: "安裝後自動檢查")
        }
        let detail = model.clientUpdateDetail
        switch model.classicUpdateStatus {
        case .checking:
            return ReadinessRow(state: .busy, title: "用戶端版本", detail: "正在確認更新路線…")
        case .none:
            return ReadinessRow(state: .pending, title: "用戶端版本", detail: "尚未檢查",
                                trailing: ("檢查更新", { model.checkClientUpdate() }))
        case .upToDate, .completed:
            let repair = ClientUpdateUI.forceUpdateButtonTitle(gameID: game?.id ?? "")
            return ReadinessRow(state: .ok, title: "用戶端版本",
                                detail: detail.isEmpty ? (model.classicUpdateStatus == .completed ? "本次更新已完成" : "已是最新版本") : detail,
                                trailing: controlsDisabled ? nil : (repair, { model.forceUpdateClient() }))
        case .updateAvailable:
            return ReadinessRow(state: .warn, title: "發現可用更新", detail: detail, actions: AnyView(
                Button("開始更新") { startUpdate() }
                    .buttonStyle(.citrusProminent).controlSize(.small).disabled(controlsDisabled)))
        case .maintenanceOrError(let message):
            return ReadinessRow(state: .warn, title: message, detail: detail, actions: AnyView(
                HStack(spacing: 8) {
                    Button("重新檢查") { model.checkClientUpdate() }.buttonStyle(.citrusProminent)
                    if let game {
                        Button(ClientUpdateUI.forceUpdateButtonTitle(gameID: game.id)) { model.forceUpdateClient() }.buttonStyle(.citrusSecondary)
                    }
                }
                .controlSize(.small).disabled(controlsDisabled)))
        }
    }

    private var linkRow: ReadinessRow {
        let check = model.nexonPlugLink
        let copies = NexonPlugLinkCopy.copiesToReveal(check)
        if !check.needsAttention {
            return ReadinessRow(state: .ok, title: "網頁登入連結", detail: "已交由這個 CitrusGate 處理")
        }
        return ReadinessRow(
            state: .warn,
            title: NexonPlugLinkCopy.title(check),
            detail: NexonPlugLinkCopy.detail(check),
            actions: AnyView(HStack(spacing: 8) {
                if let fix = NexonPlugLinkCopy.fixTitle(check) {
                    Button(fix) { model.claimNexonPlugHandler() }.buttonStyle(.citrusProminent)
                }
                if check.state == .temporaryLocation {
                    Button("在 Finder 顯示這個 App") { model.revealInFinder([Bundle.main.bundleURL]) }.buttonStyle(.citrusSecondary)
                } else if !copies.isEmpty {
                    Button(copies.count == 1 ? "在 Finder 顯示該副本" : "在 Finder 顯示 \(copies.count) 個副本") {
                        model.revealInFinder(copies)
                    }
                    .buttonStyle(.citrusSecondary)
                }
            }
            .controlSize(.small).disabled(model.isBusy))
        )
    }

    /// Optional, so it never counts as something that needs attention.
    private var webLinkRow: ReadinessRow {
        let check = model.ggmWebLink
        let accepted = model.ggmWebLaunchAccepted
        let active = GGMWebLinkCopy.isActive(check, accepted: accepted)
        var trailing: (title: String, action: () -> Void)?
        if !controlsDisabled {
            if let claim = GGMWebLinkCopy.claimTitle(check, accepted: accepted) {
                trailing = (claim, { model.claimGGMWebLink() })
            } else if active, let name = model.ggmWebLinkAlternativeName {
                trailing = ("交還給 \(name)", { model.giveBackGGMWebLink() })
            }
        }
        return ReadinessRow(state: active ? .ok : .pending, title: "網頁啟動（選用）",
                            detail: GGMWebLinkCopy.detail(check, accepted: accepted), trailing: trailing)
    }

    private var environmentRow: ReadinessRow {
        let environment = model.launchEnvironment
        if environment.isReady {
            return ReadinessRow(state: .ok, title: "啟動環境", detail: environment.detail,
                                trailing: ("詳細…", { model.refreshLaunchReadiness(); showReadiness = true }))
        }
        return ReadinessRow(
            state: .warn, title: "尚未找到啟動環境", detail: environment.detail,
            actions: AnyView(HStack(spacing: 8) {
                Link("查看安裝說明", destination: isClassic ? classicGuideURL : helpGuideURL)
                    .buttonStyle(.citrusProminent)
                Button("重新檢查") { model.refreshLaunchReadiness() }.buttonStyle(.citrusSecondary)
            }
            .controlSize(.small))
        )
    }

    private func download() {
        if game?.id == GameDefinition.mapleStoryClassic.id { model.downloadClassicClient() }
        else { model.downloadMapleStoryClient() }
    }

    private func startUpdate() {
        if game?.id == GameDefinition.mapleStoryClassic.id { model.updateClassicClient() }
        else { model.updateMapleStoryClient() }
    }
}

// MARK: - Scan

/// Rounded-rectangle outline that starts at top centre and runs clockwise, so
/// trimming it reads like a clock hand counting down.
struct CountdownRingShape: Shape {
    var cornerRadius: CGFloat

    func path(in rect: CGRect) -> Path {
        let r = min(cornerRadius, rect.width / 2, rect.height / 2)
        var path = Path()
        path.move(to: CGPoint(x: rect.midX, y: rect.minY))
        path.addLine(to: CGPoint(x: rect.maxX - r, y: rect.minY))
        path.addArc(tangent1End: CGPoint(x: rect.maxX, y: rect.minY), tangent2End: CGPoint(x: rect.maxX, y: rect.minY + r), radius: r)
        path.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY - r))
        path.addArc(tangent1End: CGPoint(x: rect.maxX, y: rect.maxY), tangent2End: CGPoint(x: rect.maxX - r, y: rect.maxY), radius: r)
        path.addLine(to: CGPoint(x: rect.minX + r, y: rect.maxY))
        path.addArc(tangent1End: CGPoint(x: rect.minX, y: rect.maxY), tangent2End: CGPoint(x: rect.minX, y: rect.maxY - r), radius: r)
        path.addLine(to: CGPoint(x: rect.minX, y: rect.minY + r))
        path.addArc(tangent1End: CGPoint(x: rect.minX, y: rect.minY), tangent2End: CGPoint(x: rect.minX + r, y: rect.minY), radius: r)
        path.closeSubpath()
        return path
    }
}

struct ScanView: View {
    @ObservedObject var model: AppModel
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        // Tick every second from the code's own expiry time; the login poll
        // only updates qrSecondsRemaining every 2+ seconds.
        TimelineView(.periodic(from: .now, by: 1)) { context in
            content(remaining: remaining(at: context.date))
        }
    }

    private func remaining(at date: Date) -> Int {
        guard model.qrImage != nil else { return AppModel.qrLifetime }
        guard let expiry = model.qrExpiresAt, model.qrSecondsRemaining > 0 else {
            return max(0, model.qrSecondsRemaining)
        }
        return max(0, min(AppModel.qrLifetime, Int(expiry.timeIntervalSince(date).rounded(.up))))
    }

    private func content(remaining: Int) -> some View {
        let expired = model.qrImage != nil && remaining == 0
        let urgent = remaining <= 10
        let fraction = CGFloat(remaining) / CGFloat(AppModel.qrLifetime)
        return VStack(spacing: 0) {
            StepRail(steps: ["掃描登入", "選擇帳號", "啟動遊戲"], current: 1)
                .padding(.horizontal, StandardLayout.gutter)
                .padding(.top, StandardLayout.titlebar + 6)
            VStack(spacing: 4) {
                Text("用 Gama Play 掃描")
                    .font(.system(size: 24, weight: .semibold))
                    .accessibilityAddTraits(.isHeader)
                Text("手機確認後會自動進入下一步")
                    .font(.system(size: 13)).foregroundStyle(CitrusTheme.secondary)
            }
            .padding(.top, 20)

            ZStack {
                CountdownRingShape(cornerRadius: 30)
                    .stroke(CitrusTheme.hairline, lineWidth: 4)
                CountdownRingShape(cornerRadius: 30)
                    .trim(from: 0, to: fraction)
                    .stroke(urgent ? Color.red : CitrusTheme.accent, style: StrokeStyle(lineWidth: 4, lineCap: .round))
                    .opacity(expired ? 0 : 1)
                    .animation(reduceMotion ? nil : .linear(duration: 1), value: remaining)
                code(expired: expired).frame(width: 256, height: 256)
            }
            .frame(width: 276, height: 276)
            .padding(.top, 18)

            Group {
                if model.qrImage == nil {
                    Text("正在產生…").foregroundStyle(CitrusTheme.secondary)
                } else if expired {
                    Text("請重新產生後再掃描").foregroundStyle(Color.red)
                } else {
                    HStack(alignment: .firstTextBaseline, spacing: 6) {
                        Text(String(format: "%d:%02d", remaining / 60, remaining % 60))
                            .font(.system(size: 22, weight: .semibold).monospacedDigit())
                            .foregroundStyle(urgent ? Color.red : Color.primary)
                        Text("後到期").foregroundStyle(urgent ? Color.red : CitrusTheme.secondary)
                    }
                }
            }
            .font(.system(size: 13))
            .padding(.top, 14)
            .accessibilityElement(children: .combine)

            HStack(spacing: 10) {
                stepCard(1, "開啟 Gama Play", "登入你的橘子帳號")
                stepCard(2, "點選「掃描」", "對準上方的 QR Code")
                stepCard(3, "在手機確認", "這裡會自動繼續")
            }
            .padding(.horizontal, StandardLayout.gutter)
            .padding(.top, 16)

            Spacer(minLength: 0)
            if !expired {
                CitrusLinkButton(title: "重新產生 QR Code") { model.startLogin() }
                    .disabled(model.isBusy)
                    .padding(.bottom, 22)
            }
        }
    }

    @ViewBuilder private func code(expired: Bool) -> some View {
        ZStack {
            RoundedRectangle(cornerRadius: 22, style: .continuous).fill(Color.white)
            if let image = model.qrImage {
                Image(nsImage: image).interpolation(.none).resizable().scaledToFit().padding(18)
                    .blur(radius: expired ? 6 : 0)
                    .opacity(expired ? 0.35 : 1)
                    .accessibilityLabel("請用手機 Gama Play 掃描登入 QR Code")
            } else {
                ProgressView("正在產生 QR Code…").foregroundStyle(Color.black)
            }
            if expired {
                VStack(spacing: 10) {
                    Image(systemName: "clock.badge.exclamationmark").font(.system(size: 22))
                    Text("QR Code 已到期").font(.system(size: 15, weight: .semibold))
                    Button { model.startLogin() } label: { Label("重新產生", systemImage: "arrow.clockwise") }
                        .buttonStyle(.citrusProminent)
                        .keyboardShortcut(.defaultAction)
                        .disabled(model.isBusy)
                }
                .foregroundStyle(Color.black)
            }
        }
        .overlay(RoundedRectangle(cornerRadius: 22, style: .continuous).strokeBorder(Color.black.opacity(0.06)))
    }

    private func stepCard(_ number: Int, _ title: String, _ detail: String) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Text("\(number)").font(.system(size: 11, weight: .semibold)).foregroundStyle(CitrusTheme.accent)
            Text(title).font(.system(size: 12.5, weight: .semibold))
            Text(detail).font(.system(size: 11.5)).foregroundStyle(CitrusTheme.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(10)
        .frame(maxWidth: .infinity, minHeight: 74, alignment: .topLeading)
        .background(CitrusTheme.surface)
        .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).strokeBorder(CitrusTheme.hairline))
        .accessibilityElement(children: .combine)
    }
}

// MARK: - Accounts

struct AccountPickerView: View {
    @ObservedObject var model: AppModel
    @State private var showMore = false
    @State private var openingStatus: String?
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var isMapleStory: Bool { model.selectedGame?.id == GameDefinition.mapleStory.id }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            StepRail(steps: ["掃描登入", "選擇帳號", "啟動遊戲"], current: model.launchUIPhase == .launched ? 4 : 2)
                .padding(.top, StandardLayout.titlebar + 6)
            CitrusSectionHeading(title: "選擇帳號")
                .padding(.top, 16)
            ScrollView {
                VStack(spacing: 10) {
                    ForEach(model.accounts) { account in accountRow(account) }
                }
                .padding(2)
            }
            .frame(maxHeight: 236)
            .fixedSize(horizontal: false, vertical: true)
            .padding(.top, 12)

            Spacer(minLength: 12)

            SectionLabel(title: "啟動設定")
            ReadinessCard(rows: settingsRows).padding(.top, 8)

            if !model.launchStatusText.isEmpty {
                launchToast.padding(.top, 12)
            } else if model.isBusy || (openingStatus != nil && model.statusMessage != openingStatus) {
                Label(model.statusMessage, systemImage: model.isBusy ? "hourglass" : "lock.shield")
                    .font(.system(size: 11.5)).foregroundStyle(CitrusTheme.secondary)
                    .lineLimit(2)
                    .frame(maxWidth: .infinity)
                    .padding(.top, 12)
            }
            dock.padding(.top, 14)
        }
        .padding(.horizontal, StandardLayout.gutter)
        .padding(.bottom, StandardLayout.gutter)
        .animation(reduceMotion ? nil : .easeOut(duration: 0.2), value: model.launchStatusText)
        .onAppear { openingStatus = model.statusMessage }
    }

    private func accountRow(_ account: GameAccount) -> some View {
        let selected = model.selectedAccountID == account.id
        return Button { model.selectAccount(account) } label: {
            HStack(spacing: 12) {
                Text(String(account.displayName.prefix(1)))
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundStyle(Color.white)
                    .frame(width: 40, height: 40)
                    .background(Circle().fill(Self.avatarColor(for: account.id)))
                    .accessibilityHidden(true)
                Text(account.displayName)
                    .font(.system(size: 14.5, weight: .semibold))
                    .lineLimit(2).multilineTextAlignment(.leading)
                Spacer(minLength: 0)
                ZStack {
                    Circle().strokeBorder(selected ? CitrusTheme.accent : CitrusTheme.secondary.opacity(0.6),
                                          lineWidth: selected ? 6 : 1.5)
                }
                .frame(width: 20, height: 20)
                .accessibilityHidden(true)
            }
            .padding(.horizontal, 14).padding(.vertical, 12)
            .background(selected ? CitrusTheme.accent.opacity(0.10) : CitrusTheme.surface)
            .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous)
                .strokeBorder(selected ? CitrusTheme.accent : CitrusTheme.hairline, lineWidth: selected ? 2 : 1))
            .contentShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
        }
        .buttonStyle(.plain)
        .disabled(model.isBusy)
        .accessibilityLabel("\(account.displayName)，\(selected ? "已選取" : "未選取")")
    }

    static func avatarColor(for id: String) -> Color {
        let palette: [Color] = [
            Color(red: 0.77, green: 0.32, blue: 0.06), Color(red: 0.36, green: 0.42, blue: 0.55),
            Color(red: 0.20, green: 0.50, blue: 0.40), Color(red: 0.55, green: 0.33, blue: 0.55),
            Color(red: 0.62, green: 0.45, blue: 0.12),
        ]
        let sum = id.unicodeScalars.reduce(0) { ($0 &* 31 &+ Int($1.value)) & 0x7fffffff }
        return palette[sum % palette.count]
    }

    private var settingsRows: [ReadinessRow] {
        var rows: [ReadinessRow] = []
        if model.hasValidExecutable {
            rows.append(ReadinessRow(state: .ok, title: "遊戲主程式",
                                     detail: URL(fileURLWithPath: model.executablePath).lastPathComponent,
                                     help: model.executablePath,
                                     trailing: (model.chooseExecutableTitle, { model.chooseExecutable() })))
        } else {
            rows.append(ReadinessRow(state: .warn, title: "尚未選擇 \(model.selectedGame?.executableName ?? "主程式")",
                                     trailing: (model.chooseExecutableTitle, { model.chooseExecutable() })))
        }
        let environment = model.launchEnvironment
        rows.append(ReadinessRow(state: environment.isReady ? .ok : .warn, title: "啟動方式", detail: environment.detail,
                                 trailing: ("其他方式…", { showMore = true })))
        return rows
    }

    @ViewBuilder private var launchToast: some View {
        let launched = model.launchUIPhase == .launched
        let manual = model.selectedGame?.supportsAutomaticLogin == false && model.launchedAccountID != nil
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 8) {
                Image(systemName: launched ? "checkmark.circle.fill" : "hourglass")
                    .foregroundStyle(launched ? CitrusTheme.ok : CitrusTheme.secondary)
                Text(model.launchStatusText).font(.system(size: 12.5, weight: .semibold))
                if launched && !manual {
                    Text("遊戲視窗出現後即可關閉 CitrusGate")
                        .font(.system(size: 12)).foregroundStyle(CitrusTheme.secondary)
                        .lineLimit(1).minimumScaleFactor(0.85)
                }
                Spacer(minLength: 0)
            }
            if manual {
                HStack(spacing: 8) {
                    Text("在遊戲登入畫面貼上：").font(.system(size: 12)).foregroundStyle(CitrusTheme.secondary)
                    Button("複製帳號") { model.copyAccountID() }
                    Button("複製 OTP") { model.copyOTP() }
                    if model.statusMessage.hasSuffix("已複製") {
                        Label(model.statusMessage, systemImage: "checkmark")
                            .font(.system(size: 11.5)).foregroundStyle(CitrusTheme.ok)
                    }
                }
                .buttonStyle(.citrusSecondary)
                .controlSize(.small)
            }
        }
        .padding(.horizontal, 12).padding(.vertical, 10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background((launched ? CitrusTheme.ok : CitrusTheme.secondary).opacity(0.13))
        .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
        .transition(.opacity.combined(with: .move(edge: .bottom)))
    }

    private var dock: some View {
        let disabled = model.areLaunchButtonsDisabled || model.selectedAccount == nil
        let name = model.selectedAccount?.displayName ?? "帳號"
        return HStack(spacing: 0) {
            Button { model.launchSelectedAccountPreferred() } label: {
                HStack(spacing: 9) {
                    Image(systemName: "play.fill")
                    Text(model.launchUIPhase == .launching ? "正在啟動…" : "啟動「\(name)」")
                        .lineLimit(1).truncationMode(.middle)
                }
                .padding(.horizontal, 18)
                .frame(maxWidth: .infinity, minHeight: StandardLayout.dockHeight, alignment: .leading)
                .contentShape(Rectangle())
            }
            .buttonStyle(DockSegmentStyle())
            .keyboardShortcut(.defaultAction)
            .disabled(disabled)
            .accessibilityLabel("啟動\(name)")

            Rectangle().fill(CitrusTheme.onFill.opacity(0.25)).frame(width: 1, height: 26)

            Button { showMore.toggle() } label: {
                Image(systemName: "chevron.down")
                    .frame(width: 52, height: StandardLayout.dockHeight)
                    .contentShape(Rectangle())
            }
            .buttonStyle(DockSegmentStyle())
            .disabled(model.isBusy)
            .accessibilityLabel("其他啟動方式")
            .popover(isPresented: $showMore, arrowEdge: .top) { moreMenu }
        }
        .font(.system(size: 15, weight: .semibold))
        .foregroundStyle(disabled ? CitrusTheme.disabledLabel : CitrusTheme.onFill)
        .background(disabled ? CitrusTheme.disabledFill : CitrusTheme.fill)
        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
    }

    private var moreMenu: some View {
        VStack(alignment: .leading, spacing: 2) {
            Group {
                MenuRow(title: "以 Cyder 開啟", systemImage: "app.badge") {
                    showMore = false; model.launchSelectedAccountViaCyder()
                }
                MenuRow(title: "以系統預設程式開啟", systemImage: "arrow.up.forward.app") {
                    showMore = false; model.launchSelectedAccountViaOpen()
                }
            }
            .disabled(model.areLaunchButtonsDisabled || model.selectedAccount == nil)
            if isMapleStory {
                MenuRow(title: "透過橘子遊戲管理器", systemImage: "gamecontroller") {
                    showMore = false; model.launchSelectedAccountViaGGMScheme()
                }
                .disabled(model.areLaunchButtonsDisabled || model.selectedAccount == nil)
            }
            Divider().padding(.vertical, 4)
            MenuRow(title: "複製帳號", systemImage: "person.text.rectangle") {
                showMore = false; model.copyAccountID()
            }
            .disabled(model.selectedAccount == nil)
            MenuRow(title: "複製 OTP", systemImage: "doc.on.doc") {
                showMore = false; model.copyOTP()
            }
            .disabled(model.otp == nil)
        }
        .padding(6)
        .frame(width: 230)
    }
}

private struct DockSegmentStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .background(Color.black.opacity(configuration.isPressed ? 0.12 : 0))
    }
}

private struct MenuRow: View {
    let title: String
    let systemImage: String
    let action: () -> Void
    @State private var hovering = false
    @Environment(\.isEnabled) private var enabled

    var body: some View {
        Button(action: action) {
            Label(title, systemImage: systemImage)
                .font(.system(size: 13))
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, 10).padding(.vertical, 6)
                .foregroundStyle(!enabled ? CitrusTheme.secondary : hovering ? CitrusTheme.onFill : Color.primary)
                .background(RoundedRectangle(cornerRadius: 6).fill(hovering && enabled ? CitrusTheme.fill : Color.clear))
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { hovering = $0 }
    }
}

struct LaunchToast: View {
    let text: String
    let launched: Bool

    var body: some View {
        HStack(spacing: 8) {
            Image(systemName: launched ? "checkmark.circle.fill" : "hourglass")
                .foregroundStyle(launched ? CitrusTheme.ok : CitrusTheme.secondary)
            Text(text).font(.system(size: 12.5, weight: .semibold))
            if launched {
                Text("遊戲視窗出現後即可關閉 CitrusGate")
                    .font(.system(size: 12)).foregroundStyle(CitrusTheme.secondary)
                    .lineLimit(1).minimumScaleFactor(0.85)
            }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 12).padding(.vertical, 10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background((launched ? CitrusTheme.ok : CitrusTheme.secondary).opacity(0.13))
        .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
        .accessibilityElement(children: .combine)
    }
}
