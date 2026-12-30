import AppKit
import SwiftUI

struct ContentView: View {
    @ObservedObject var model: AppModel
    @State private var showDebug = false
    @State private var hoveredGameID: String?
    @State private var showReadiness = false
    @State private var titlebarInset: CGFloat = 0
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        Group {
            if model.mode == .standard {
                ZStack(alignment: .top) {
                    standardScreen
                        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
                        .transition(.opacity)
                        .id(model.screen)
                    standardTopBar
                }
                .frame(height: 660)
                // The window sizes to content plus the hidden titlebar's inset.
                // Shrink the container by that inset and let the 660-pt screen
                // overflow upward, so the window stays 660 and every screen
                // draws under the traffic lights (StandardLayout.titlebar).
                .frame(height: 660 - titlebarInset, alignment: .bottom)

            } else {
                VStack(spacing: 0) {
                    header
                    Divider()
                    ScrollView {
                        VStack(spacing: 14) {
                            advancedContent
                            statusBar
                            debugSection
                        }
                        .padding(.horizontal, 20)
                        .padding(.vertical, 16)
                        .frame(maxWidth: .infinity)
                    }
                }
            }
        }
        .frame(width: model.mode == .standard ? 480 : 760)
        .background(
            FixedWindowConfigurator(
                mode: model.mode,
                screen: model.screen,
                extendContentUnderTitlebar: model.mode == .standard,
                onTitlebarInset: { inset in
                    if abs(inset - titlebarInset) > 0.5 { titlebarInset = inset }
                }
            )
        )
        .tint(CitrusTheme.accent)
        .animation(reduceMotion ? nil : .easeOut(duration: 0.16), value: model.screen)
        .onAppear { model.handleInitialAppearance() }
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
            // The user may have installed Cyder, deleted an old copy or changed
            // the default app in Finder while the window was in the background.
            if model.selectedGame != nil, !model.isBusy { model.refreshLaunchReadiness() }
        }
        .sheet(isPresented: $showReadiness) {
            VStack(spacing: 0) {
                LaunchReadinessView(model: model)
                Button("完成") { showReadiness = false }
                    .buttonStyle(.citrusProminent)
                    .keyboardShortcut(.defaultAction)
                    .padding(.bottom, 20)
            }
        }
        .alert(
            "CitrusGate",
            isPresented: Binding(
                get: { model.errorMessage != nil },
                set: { if !$0 { model.clearError() } }
            )
        ) {
            if model.selectedGame != nil {
                Button("檢查設定") {
                    model.clearError()
                    model.refreshLaunchReadiness()
                    DispatchQueue.main.async { showReadiness = true }
                }
            }
            Button("關閉", role: .cancel) { model.clearError() }
        } message: {
            Text(model.errorMessage ?? "")
        }
        .sheet(isPresented: Binding(
            get: { model.showClassicDownloadProgress },
            set: { _ in }
        )) {
            ClassicDownloadProgressView(model: model)
                .interactiveDismissDisabled(model.isDownloadingGameClient)
        }
    }

    /// Floats in the transparent titlebar, to the right of the traffic lights.
    private var standardTopBar: some View {
        HStack(spacing: 8) {
            if model.screen != .games {
                Button { model.showGamePicker() } label: {
                    HStack(spacing: 4) {
                        Image(systemName: "chevron.left").font(.system(size: 11, weight: .semibold))
                        Text("遊戲")
                    }
                    .font(.system(size: 12.5, weight: .medium))
                    .padding(.horizontal, 10).frame(height: 24)
                    .background(.regularMaterial, in: Capsule())
                    .overlay(Capsule().strokeBorder(CitrusTheme.hairline))
                    .contentShape(Capsule())
                }
                .buttonStyle(.plain)
                .keyboardShortcut("[", modifiers: .command)
                .help("選擇其他遊戲（⌘[）")
                .accessibilityLabel("返回遊戲選擇")
                .disabled(model.isBusy)
            }
            Spacer()
            Menu {
                Button("進階模式") { model.setMode(.advanced) }
                if model.selectedGame != nil {
                    Button("啟動前檢查…") { model.refreshLaunchReadiness(); showReadiness = true }
                    if model.screen == .accounts || model.screen == .otp {
                        Button("重新登入") { model.startLogin() }
                    }
                    if model.selectedGame?.id == GameDefinition.mapleStory.id || model.selectedGame?.id == GameDefinition.mapleStoryClassic.id {
                        Button("修復舊版下載路徑…") { model.repairLegacyDownloadPaths() }
                            .disabled(!model.hasValidExecutable)
                    }
                }
                Divider()
                Button("匯出診斷紀錄…") { model.exportDiagnostics() }
            } label: {
                Image(systemName: "ellipsis").font(.system(size: 13, weight: .semibold))
            }
            .menuStyle(.borderlessButton)
            .menuIndicator(.hidden)
            .tint(Color.primary)
            .fixedSize()
            .frame(width: 32, height: 24)
            // The borderless menu drops backgrounds drawn inside its label.
            .background(.regularMaterial, in: Capsule())
            .overlay(Capsule().strokeBorder(CitrusTheme.hairline).allowsHitTesting(false))
            .accessibilityLabel("更多選項")
            .disabled(model.isBusy)
        }
        .padding(.leading, 80)
        .padding(.trailing, 14)
        .frame(height: StandardLayout.titlebar)
    }

    @ViewBuilder
    private var standardScreen: some View {
        switch model.screen {
        case .games:
            GameShelfView(model: model)
        case .welcome, .classic:
            LaunchPadView(model: model, showReadiness: $showReadiness)
        case .qr:
            ScanView(model: model)
        case .accounts, .otp:
            AccountPickerView(model: model)
        }
    }

    private var header: some View {
        HStack(spacing: 12) {
            Image(systemName: "key.viewfinder")
                .font(.system(size: 28, weight: .semibold))
                .foregroundStyle(CitrusTheme.accent)
            VStack(alignment: .leading, spacing: 2) {
                Text("CitrusGate")
                    .font(.title2.bold())
                Text("\(model.selectedGame?.name ?? "選擇遊戲") · \(model.mode.title)")
                    .font(.caption)
                    .foregroundStyle(CitrusTheme.secondary)
            }
            Spacer()
            if model.screen != .welcome, model.screen != .games, model.screen != .classic {
                Button("重新登入") { model.startLogin() }
                    .buttonStyle(.citrusSecondary)
                    .disabled(model.isBusy)
            }
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 12)
        .background(.bar)
    }

    private var gamePickerView: some View {
        VStack(alignment: .leading, spacing: 24) {
            CitrusSectionHeading(title: "選擇遊戲")
            LazyVGrid(columns: [GridItem(.flexible(), spacing: 14), GridItem(.flexible(), spacing: 14)], spacing: 16) {
                ForEach(model.games) { game in
                    Button { model.selectGame(game, autoPickExecutable: false) } label: {
                        VStack(alignment: .leading, spacing: 0) {
                            GameArtwork(game: game).frame(height: 112).clipped()
                            HStack(spacing: 8) {
                                Text(game.name).font(.system(size: 14, weight: .semibold)).lineLimit(2)
                                Spacer(minLength: 0)
                                Image(systemName: "chevron.right")
                                    .font(.caption)
                                    .foregroundStyle(CitrusTheme.secondary)
                                    .accessibilityHidden(true)
                            }
                            .frame(minHeight: 24)
                            .padding(13)
                        }
                        .background(CitrusTheme.surface)
                        .clipShape(RoundedRectangle(cornerRadius: 15, style: .continuous))
                        .overlay(RoundedRectangle(cornerRadius: 15).strokeBorder(hoveredGameID == game.id ? CitrusTheme.accent : CitrusTheme.hairline, lineWidth: 1))
                        .contentShape(RoundedRectangle(cornerRadius: 15))
                    }
                    .buttonStyle(.plain)
                    .onHover { hoveredGameID = $0 ? game.id : nil }
                    .accessibilityLabel("\(game.name)，\(game.authFlow == .webNexonPlug ? "網頁登入" : "Gama Play 掃描登入")")
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .topLeading)
    }

    @ViewBuilder
    private var advancedContent: some View {
        switch model.screen {
        case .games:
            gamePickerView
        case .welcome:
            welcomeView
        case .qr:
            qrView
        case .accounts:
            advancedAccountView
        case .otp:
            otpView
        case .classic:
            classicView
        }
    }

    private var classicView: some View {
        VStack(alignment: .leading, spacing: 22) {
            if let game = model.selectedGame {
                GameArtwork(game: game).frame(height: 132).clipped().clipShape(RoundedRectangle(cornerRadius: 16))

            }
            if model.nexonPlugLink.needsAttention {
                NexonPlugLinkCallout(model: model)
            }
            Button { model.openClassicLoginPage() } label: {
                Label("開啟官網登入", systemImage: "arrow.up.right.square").frame(minWidth: 180)
            }
            .buttonStyle(.citrusProminent)
            .controlSize(.large)
            .keyboardShortcut(.defaultAction)
            .disabled(model.isBusy)
            ClientUpdateActionsSection(model: model)
            CitrusLinkButton(title: "啟動前檢查") { model.refreshLaunchReadiness(); showReadiness = true }
            Divider()
            ExecutablePickerSection(model: model)
        }
    }

    private var welcomeView: some View {
        GroupBox {
            VStack(spacing: 16) {
                Image(systemName: "qrcode.viewfinder")
                    .font(.system(size: 56, weight: .light))
                    .foregroundStyle(CitrusTheme.accent)
                Text("使用 Gama Play 掃描登入")
                    .font(.title3.bold())
                if model.isDownloadingGameClient {
                    HStack(spacing: 10) {
                        ProgressView().controlSize(.small)
                        Text(model.classicDownloadStatus.isEmpty
                             ? "正在準備下載…"
                             : model.classicDownloadStatus)
                    }
                    .foregroundStyle(CitrusTheme.secondary)
                } else if model.mode == .standard, model.isBusy {
                    HStack(spacing: 10) {
                        ProgressView().controlSize(.small)
                        Text("正在產生登入 QR Code…")
                    }
                    .foregroundStyle(CitrusTheme.secondary)
                } else {
                    Button {
                        model.startLogin()
                    } label: {
                        Label("產生登入 QR Code", systemImage: "qrcode")
                            .frame(minWidth: 180)
                    }
                    .buttonStyle(.citrusProminent)
                    .controlSize(.large)
                    .disabled(model.isBusy)
                }
                ClientUpdateActionsSection(model: model)
                ExecutablePickerSection(model: model)
            }
            .frame(maxWidth: .infinity, minHeight: 240)
            .padding()
        }
    }

    private var qrView: some View {
        GroupBox("掃描登入 QR Code") {
            VStack(spacing: 12) {
                if let image = model.qrImage {
                    Image(nsImage: image)
                        .interpolation(.none)
                        .resizable()
                        .scaledToFit()
                        .frame(width: 220, height: 220)
                        .padding(8)
                        .background(.white)
                        .clipShape(RoundedRectangle(cornerRadius: 12))
                        .shadow(color: .black.opacity(0.12), radius: 8, y: 3)
                }
                Text("請使用 Gama Play App 掃描並確認登入")
                    .font(.headline)
                HStack {
                    Image(systemName: "timer")
                    Text(model.qrSecondsRemaining > 0 ? "QR 剩餘時間：約 \(model.qrSecondsRemaining) 秒" : "QR Code 已到期，請重新產生")
                        .monospacedDigit()
                }
                .foregroundStyle(model.qrSecondsRemaining <= 10 ? .red : .secondary)
                if model.qrSecondsRemaining > 0 {
                    CitrusLinkButton(title: "重新產生 QR Code") { model.startLogin() }
                        .disabled(model.isBusy)
                } else {
                    Button { model.startLogin() } label: { Label("重新產生", systemImage: "arrow.clockwise") }
                        .buttonStyle(.citrusProminent)
                        .disabled(model.isBusy)
                }
            }
            .frame(maxWidth: .infinity)
            .padding()
        }
    }

    private var advancedAccountView: some View {
        GroupBox("選擇\(model.selectedGame?.name ?? "遊戲")帳號") {
            VStack(alignment: .leading, spacing: 12) {
                Text("已從 Beanfun 帳號清單取得 \(model.accounts.count) 個帳號")
                    .foregroundStyle(CitrusTheme.secondary)
                VStack(spacing: 8) {
                    ForEach(model.accounts) { account in
                        Button {
                            model.selectAccount(account)
                        } label: {
                            HStack(spacing: 12) {
                                Image(systemName: model.selectedAccountID == account.id
                                      ? "checkmark.circle.fill" : "circle")
                                    .foregroundStyle(model.selectedAccountID == account.id
                                                     ? CitrusTheme.accent : .secondary)
                                VStack(alignment: .leading, spacing: 3) {
                                    Text(account.displayName)
                                        .font(.headline)
                                    Text("SN \(account.sn)  ·  \(account.id)")
                                        .font(.caption.monospaced())
                                        .foregroundStyle(CitrusTheme.secondary)
                                }
                                Spacer()
                            }
                            .contentShape(Rectangle())
                            .padding(12)
                            .background(
                                model.selectedAccountID == account.id
                                    ? CitrusTheme.accent.opacity(0.10) : Color.secondary.opacity(0.05)
                            )
                            .clipShape(RoundedRectangle(cornerRadius: 10))
                        }
                        .buttonStyle(.plain)
                    }
                }
                HStack {
                    ExecutablePickerSection(model: model)
                    Spacer()
                    Button {
                        model.retrieveOTP()
                    } label: {
                        Label("取得 OTP", systemImage: "key.fill")
                            .frame(minWidth: 130)
                    }
                    .buttonStyle(.citrusProminent)
                    .controlSize(.large)
                    .disabled(model.selectedAccount == nil || model.isBusy)
                }
                GGMLaunchSection(model: model)
            }
            .padding()
        }
    }

    private var otpView: some View {
        VStack(spacing: 12) {
            GroupBox {
                VStack(spacing: 12) {
                    if let account = model.selectedAccount {
                        Text(account.displayName)
                            .font(.title3.bold())
                        Text("SN \(account.sn)")
                            .font(.caption.monospaced())
                            .foregroundStyle(CitrusTheme.secondary)
                    }
                    Text(model.otp?.value ?? "—")
                        .font(.system(size: 34, weight: .bold, design: .monospaced))
                        .textSelection(.enabled)
                    if let retrievedAt = model.otp?.retrievedAt {
                        Text("更新時間：\(retrievedAt.formatted(date: .omitted, time: .standard))")
                            .font(.caption)
                            .foregroundStyle(CitrusTheme.secondary)
                    }
                    HStack {
                        Button { model.copyAccountID() } label: {
                            Label("複製帳號", systemImage: "person.text.rectangle")
                        }
                        .buttonStyle(.citrusSecondary)
                        Button { model.copyOTP() } label: {
                            Label("複製 OTP", systemImage: "doc.on.doc")
                        }
                        .buttonStyle(.citrusProminent)
                        Button { model.retrieveOTP() } label: {
                            Label("立即更新", systemImage: "arrow.clockwise")
                        }
                        .buttonStyle(.citrusSecondary)
                        .disabled(model.isBusy)
                    }
                }
                .frame(maxWidth: .infinity)
                .padding()
            }

            GroupBox("自動更新") {
                HStack(spacing: 16) {
                    Toggle(
                        "定期重新取得 OTP",
                        isOn: Binding(
                            get: { model.autoRefresh },
                            set: { model.setAutoRefresh($0) }
                        )
                    )
                    Spacer()
                    Picker(
                        "間隔",
                        selection: Binding(
                            get: { model.autoRefreshInterval },
                            set: { model.updateRefreshInterval($0) }
                        )
                    ) {
                        Text("30 秒").tag(30)
                        Text("60 秒").tag(60)
                        Text("90 秒").tag(90)
                    }
                    .frame(width: 150)
                    .disabled(!model.autoRefresh)
                    if model.autoRefresh {
                        Text("\(model.otpSecondsRemaining) 秒")
                            .monospacedDigit()
                            .frame(width: 58, alignment: .trailing)
                    }
                }
                .padding(10)
            }

            GroupBox("遊戲啟動指令") {
                VStack(alignment: .leading, spacing: 10) {
                    if model.selectedGame?.id == GameDefinition.mapleStory.id {
                        Picker("指令形式", selection: $model.advancedLaunchCommandStyle) {
                            ForEach(AdvancedLaunchCommandStyle.allCases) { style in
                                Text(style.title).tag(style)
                            }
                        }
                        .pickerStyle(.segmented)
                        .labelsHidden()
                    }

                    if let command = model.fullLaunchCommand {
                        Text(command)
                            .font(.callout.monospaced())
                            .textSelection(.enabled)
                            .frame(maxWidth: .infinity, alignment: .leading)
                    } else {
                        Text("請先選擇主程式並取得 OTP，以產生完整啟動指令。")
                            .foregroundStyle(CitrusTheme.secondary)
                    }

                    HStack {
                        Button { model.copyLaunchCommand() } label: {
                            Label("複製啟動指令", systemImage: "terminal")
                        }
                        .buttonStyle(.citrusSecondary)
                        .disabled(!model.canCopyLaunchCommand)
                        Spacer()
                        VStack(alignment: .trailing, spacing: 3) {
                            if let game = model.selectedGame {
                                CitrusLinkButton(title: model.chooseExecutableTitle) { model.chooseExecutable() }
                                    .accessibilityLabel("選擇 \(game.executableName)")
                                Text("·")
                                    .font(.caption2)
                                    .foregroundStyle(CitrusTheme.secondary)
                            }
                            HStack(spacing: 6) {
                                CitrusLinkButton(title: "選擇其他帳號") { model.chooseAnotherAccount() }
                                Text("·")
                                    .font(.caption2)
                                    .foregroundStyle(CitrusTheme.secondary)
                                CitrusLinkButton(title: "選擇其他遊戲") { model.showGamePicker() }
                            }
                        }
                    }
                }
                .padding(10)
            }

            GGMLaunchSection(model: model)

            GroupBox("開啟遊戲") {
                VStack(alignment: .leading, spacing: 10) {
                    Text("使用 macOS 的 open -n 依預設 App 或指定 Cyder 開啟 .exe。檔案位置會自動記住。")
                        .font(.caption)
                        .foregroundStyle(CitrusTheme.secondary)
                    HStack(spacing: 8) {
                        TextField(
                            "\(model.selectedGame?.executableName ?? ".exe") 位置",
                            text: $model.executablePath
                        )
                        .textFieldStyle(.roundedBorder)
                        Button(model.chooseExecutableTitle) { model.chooseExecutable() }.buttonStyle(.citrusSecondary)
                    }
                    HStack {
                        Text(model.selectedGame?.supportsAutomaticLogin == true
                             ? "「開啟」使用預設 App；「以 Cyder 開啟」指定 Cyder.app（新楓之谷為 Cyder MapleStory OEM）。"
                             : "使用 open -n 啟動；OTP 會放入剪貼簿供登入使用。")
                            .font(.caption)
                            .foregroundStyle(CitrusTheme.secondary)
                        Spacer()
                        Button { model.launchGame() } label: {
                            Label("啟動\(model.selectedGame?.name ?? "遊戲")", systemImage: "play.fill")
                        }
                        .buttonStyle(.citrusProminent)
                        .disabled(model.executablePath.isEmpty || model.isBusy)
                    }
                }
                .padding(10)
            }
        }
    }

    private var statusBar: some View {
        HStack(spacing: 10) {
            if model.isBusy {
                ProgressView().controlSize(.small)
            } else {
                Image(systemName: model.errorMessage == nil ? "info.circle" : "exclamationmark.triangle")
            }
            Text(model.statusMessage)
                .font(.callout)
            Spacer()
        }
        .padding(10)
        .background(Color.secondary.opacity(0.07))
        .clipShape(RoundedRectangle(cornerRadius: 10))
    }

    private var debugSection: some View {
        DisclosureGroup("Debug Log", isExpanded: $showDebug) {
            VStack(alignment: .leading, spacing: 10) {
                Text("診斷紀錄會遮蔽登入連結、Cookie、Token 與 OTP。")
                    .font(.caption).foregroundStyle(CitrusTheme.secondary)
                ScrollView([.horizontal, .vertical]) {
                    Text(model.logText.isEmpty ? "尚無紀錄" : model.logText)
                        .font(.system(size: 11, design: .monospaced))
                        .textSelection(.enabled)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(8)
                }
                .frame(height: 240)
                .background(Color.black.opacity(0.88))
                .foregroundStyle(.green.opacity(0.9))
                .clipShape(RoundedRectangle(cornerRadius: 8))
                HStack {
                    Spacer()
                    Button("匯出診斷…") { model.exportDiagnostics() }
                    Button("複製診斷紀錄") { model.copyDebugLog() }
                }
                .buttonStyle(.citrusSecondary)
            }
            .padding(.top, 8)
        }
        .padding(10)
        .background(Color.secondary.opacity(0.05))
        .clipShape(RoundedRectangle(cornerRadius: 10))
    }
}

private struct GGMLaunchSection: View {
    @ObservedObject var model: AppModel

    var body: some View {
        if model.selectedGame?.id == GameDefinition.mapleStory.id {
            GroupBox("gamania Games Manager") {
                VStack(alignment: .leading, spacing: 10) {
                    Text("以 Cyder 開啟 GGMWebStart.exe。Games Manager 會自行向 Beanfun 取 OTP 並啟動新楓之谷；票券一次性，請取得後立刻啟動。")
                        .font(.caption)
                        .foregroundStyle(CitrusTheme.secondary)
                    HStack(spacing: 8) {
                        TextField("GGMWebStart.exe 位置", text: $model.ggmWebStartPath)
                            .textFieldStyle(.roundedBorder)
                        Button("選擇…") { model.chooseGGMWebStart() }.buttonStyle(.citrusSecondary)
                    }
                    if model.hasValidGGMWebStart {
                        Text("目前：\(model.resolvedGGMWebStartPath)")
                            .font(.caption)
                            .foregroundStyle(CitrusTheme.secondary)
                            .lineLimit(2)
                    } else {
                        Text("找不到這個檔。請依下方說明選取 GGMWebStart.exe。")
                            .font(.caption.bold())
                            .foregroundStyle(CitrusTheme.accent)
                    }
                    DisclosureGroup("如何找到 GGMWebStart.exe") {
                        Text(BeanfunWebStartOTP.webStartPathFinderHelp)
                            .font(.caption)
                            .foregroundStyle(CitrusTheme.secondary)
                            .textSelection(.enabled)
                            .padding(.top, 4)
                    }
                    if let ticket = model.ggmLaunchTicket {
                        if model.isGGMLaunchTicketUsable {
                            Text("Region=\(ticket.region)  SN=\(ticket.sn)  Cmd=\(ticket.command)  Data=\(ticket.data.count) chars")
                                .font(.caption.monospaced())
                                .textSelection(.enabled)
                        } else {
                            Text("Data 已失效（已兌現或已交給 GGM）。下次請重新用橘子遊戲管理器開啟以取得新票。")
                                .font(.caption.bold())
                                .foregroundStyle(CitrusTheme.accent)
                        }
                        ScrollView {
                            Text(ticket.uri)
                                .font(.system(size: 11, design: .monospaced))
                                .textSelection(.enabled)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .opacity(model.isGGMLaunchTicketUsable ? 1 : 0.45)
                        }
                        .frame(minHeight: 72, maxHeight: 140)
                        HStack {
                            Button { model.copyGGMURI() } label: {
                                Label("複製 gamaniagames URI", systemImage: "link")
                            }
                            .disabled(!model.isGGMLaunchTicketUsable)
                            Button { model.copyGGMSchemeCommand() } label: {
                                Label("複製 open 指令", systemImage: "terminal")
                            }
                            .disabled(!model.isGGMLaunchTicketUsable)
                            Button { model.copyGGMCyderCommand() } label: {
                                Label("複製 GGMWebStart 指令", systemImage: "terminal.fill")
                            }
                            .disabled(!model.isGGMLaunchTicketUsable)
                        }
                        .buttonStyle(.citrusSecondary)
                    }
                    HStack {
                        Spacer()
                        Button {
                            model.launchSelectedAccountViaGGMScheme()
                        } label: {
                            Label("開啟 gamaniagames://", systemImage: "link.circle.fill")
                        }
                        .buttonStyle(.citrusProminent)
                        .disabled(model.areLaunchButtonsDisabled || model.selectedAccount == nil)

                        Button {
                            model.launchSelectedAccountViaGGM()
                        } label: {
                            Label("以 GGMWebStart.exe 啟動", systemImage: "square.stack.3d.up.fill")
                        }
                        .buttonStyle(.citrusSecondary)
                        .disabled(model.areLaunchButtonsDisabled || model.selectedAccount == nil)
                    }
                }
                .padding(10)
            }
        }
    }
}

private struct ClientUpdateActionsSection: View {
    @ObservedObject var model: AppModel

    var body: some View {
        if let game = model.selectedGame,
           game.id == GameDefinition.mapleStory.id || game.id == GameDefinition.mapleStoryClassic.id {
            if !model.hasValidExecutable {
                downloadButton(for: game)
            } else {
                updateStatusControls(for: game)
            }
        }
    }

    /// Secondary here, prominent on the launch pad: this screen's prominent
    /// button is the sign-in right above it.
    @ViewBuilder
    private func downloadButton(for game: GameDefinition) -> some View {
        if game.id == GameDefinition.mapleStoryClassic.id {
            Button {
                model.downloadClassicClient()
            } label: {
                Label("下載經典版", systemImage: "arrow.down.circle")
            }
            .buttonStyle(.citrusSecondary)
            .disabled(model.isDownloadingGameClient || model.isBusy)
        } else if game.id == GameDefinition.mapleStory.id {
            Button {
                model.downloadMapleStoryClient()
            } label: {
                Label("下載新楓之谷", systemImage: "arrow.down.circle")
            }
            .buttonStyle(.citrusSecondary)
            .disabled(model.isDownloadingGameClient || model.isBusy)
        }
    }

    private func updateStatusControls(for game: GameDefinition) -> some View {
        let status = model.classicUpdateStatus
        return VStack(alignment: .leading, spacing: 10) {
            if status == .checking {
                HStack(spacing: 8) {
                    ProgressView().controlSize(.small)
                    Text("正在確認更新路線…")
                }
                .font(.callout).foregroundStyle(CitrusTheme.secondary)
            }
            if let caption = ClientUpdateUI.statusCaption(status) {
                Label(caption, systemImage: status == .completed ? "checkmark.circle" : "arrow.triangle.2.circlepath")
                    .font(.system(size: 12, weight: .semibold))
            }
            if !model.clientUpdateDetail.isEmpty {
                Text(model.clientUpdateDetail).font(.caption).foregroundStyle(CitrusTheme.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            HStack(spacing: 10) {
                if ClientUpdateUI.showsCheckButton(status) {
                    Button("檢查更新") { model.checkClientUpdate() }.buttonStyle(.citrusSecondary)
                }
                if ClientUpdateUI.showsPrimaryUpdateButton(status) {
                    Button("開始更新") {
                        if game.id == GameDefinition.mapleStoryClassic.id { model.updateClassicClient() }
                        else { model.updateMapleStoryClient() }
                    }
                    .buttonStyle(.citrusProminent)
                }
                if case .maintenanceOrError = status {
                    Button("重新檢查") { model.checkClientUpdate() }.buttonStyle(.citrusProminent)
                }
                if ClientUpdateUI.showsForceUpdateButton(status) {
                    Button(ClientUpdateUI.forceUpdateButtonTitle(gameID: game.id)) { model.forceUpdateClient() }
                        .buttonStyle(.citrusSecondary)
                }
            }
            .disabled(model.isDownloadingGameClient || model.isBusy)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

}

private struct NexonPlugLinkCallout: View {
    @ObservedObject var model: AppModel

    var body: some View {
        let check = model.nexonPlugLink
        let isWarning = !check.isLinked
        let copies = NexonPlugLinkCopy.copiesToReveal(check)
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: isWarning ? "link.badge.plus" : "doc.on.doc")
                .font(.system(size: 17, weight: .semibold))
                .foregroundStyle(isWarning ? CitrusTheme.accent : CitrusTheme.secondary)
                .frame(width: 22)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 6) {
                Text(NexonPlugLinkCopy.title(check)).font(.system(size: 13, weight: .semibold))
                Text(NexonPlugLinkCopy.detail(check))
                    .font(.system(size: 12))
                    .foregroundStyle(CitrusTheme.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                HStack(spacing: 8) {
                    if let fix = NexonPlugLinkCopy.fixTitle(check) {
                        Button(fix) { model.claimNexonPlugHandler() }
                            .buttonStyle(.citrusProminent)
                    }
                    if check.state == .temporaryLocation {
                        Button("在 Finder 顯示這個 App") { model.revealInFinder([Bundle.main.bundleURL]) }
                            .buttonStyle(.citrusSecondary)
                    } else if !copies.isEmpty {
                        Button(copies.count == 1 ? "在 Finder 顯示該副本" : "在 Finder 顯示 \(copies.count) 個副本") {
                            model.revealInFinder(copies)
                        }
                        .buttonStyle(.citrusSecondary)
                    }
                }
                .controlSize(.small)
                .padding(.top, 2)
                .disabled(model.isBusy)
            }
            Spacer(minLength: 0)
        }
        .padding(14)
        .background(isWarning ? CitrusTheme.accent.opacity(0.10) : CitrusTheme.surface)
        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous)
            .strokeBorder(isWarning ? CitrusTheme.accent.opacity(0.35) : CitrusTheme.hairline))
        .accessibilityElement(children: .contain)
        .accessibilityLabel("網頁登入連結：\(NexonPlugLinkCopy.title(check))")
    }
}

private struct ExecutablePickerSection: View {
    @ObservedObject var model: AppModel

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            if let game = model.selectedGame {
                HStack(alignment: .top, spacing: 9) {
                    Image(systemName: model.hasValidExecutable ? "checkmark.circle" : "folder.badge.questionmark")
                        .foregroundStyle(model.hasValidExecutable ? Color.green : CitrusTheme.secondary)
                        .accessibilityHidden(true)
                    if model.hasValidExecutable {
                        Text(URL(fileURLWithPath: model.executablePath).lastPathComponent)
                            .font(.system(size: 12, weight: .semibold))
                            .lineLimit(1).truncationMode(.middle)
                            .help(model.executablePath)
                    } else {
                        Text(game.executableName).font(.system(size: 12, weight: .semibold))
                    }
                    Spacer(minLength: 0)
                    CitrusLinkButton(title: model.chooseExecutableTitle) { model.chooseExecutable() }
                        .disabled(model.isBusy)
                        .accessibilityLabel("選擇 \(game.executableName)")
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

}

struct GameArtwork: View {
    let game: GameDefinition

    var body: some View {
        GeometryReader { geometry in
            ZStack {
                if game.id == GameDefinition.mapleStory.id {
                    LinearGradient(colors: [Color(red: 0.93, green: 0.94, blue: 0.89), Color(red: 0.82, green: 0.87, blue: 0.76)], startPoint: .topLeading, endPoint: .bottomTrailing)
                } else if game.id == "elsword" {
                    LinearGradient(colors: [Color(red: 0.12, green: 0.16, blue: 0.23), Color(red: 0.24, green: 0.15, blue: 0.13)], startPoint: .topLeading, endPoint: .bottomTrailing)
                } else if game.id == GameDefinition.mapleStoryClassic.id {
                    // Paper tone; the logo's white backdrop is multiplied into it below.
                    LinearGradient(colors: [Color(red: 0.97, green: 0.95, blue: 0.90), Color(red: 0.92, green: 0.88, blue: 0.80)], startPoint: .topLeading, endPoint: .bottomTrailing)
                } else { Color.white }
                if let url = Bundle.main.url(forResource: game.imageName, withExtension: nil, subdirectory: "GameImages"),
                   let image = NSImage(contentsOf: url) {
                    if game.id == GameDefinition.mapleStory.id || game.id == "elsword" {
                        Image(nsImage: image).resizable().scaledToFit()
                            .frame(width: min(geometry.size.width * 0.78, game.id == "elsword" ? 112 : 169))
                    } else if game.id == GameDefinition.mapleStoryClassic.id {
                        Image(nsImage: image).resizable().scaledToFit()
                            .frame(width: min(geometry.size.width * 0.78, 190))
                            .blendMode(.multiply)
                    } else {
                        Image(nsImage: image).resizable().scaledToFill()
                            .frame(width: geometry.size.width, height: geometry.size.height).clipped()
                    }
                } else {
                    Image(systemName: "gamecontroller.fill").font(.largeTitle).foregroundStyle(CitrusTheme.accent)
                }
            }
            .frame(width: geometry.size.width, height: geometry.size.height)
            .clipped()
        }
        .accessibilityLabel(game.name)
    }

}

private struct FixedWindowConfigurator: NSViewRepresentable {
    final class Coordinator {
        var hasAdjustedInitialFrame = false
    }

    func makeCoordinator() -> Coordinator {
        Coordinator()
    }

    let mode: AppMode
    let screen: AppScreen
    var extendContentUnderTitlebar: Bool = false
    var onTitlebarInset: (CGFloat) -> Void = { _ in }

    func makeNSView(context: Context) -> NSView {
        let view = NSView()
        configure(view, coordinator: context.coordinator)
        return view
    }

    func updateNSView(_ nsView: NSView, context: Context) {
        configure(nsView, coordinator: context.coordinator)
    }

    private func configure(_ view: NSView, coordinator: Coordinator) {
        DispatchQueue.main.async {
            guard let window = view.window else { return }
            if extendContentUnderTitlebar {
                window.styleMask.insert(.fullSizeContentView)
                window.titlebarAppearsTransparent = true
                window.titleVisibility = .hidden
            } else {
                window.styleMask.remove(.fullSizeContentView)
                window.titlebarAppearsTransparent = false
                window.titleVisibility = .visible
            }
            window.backgroundColor = NSColor.windowBackgroundColor
            onTitlebarInset(extendContentUnderTitlebar
                ? max(0, window.frame.height - window.contentLayoutRect.height) : 0)

            let targetWidth: CGFloat = mode == .standard ? 480 : 760
            let targetHeight: CGFloat
            targetHeight = mode == .standard ? 660 : 700

            let currentContentRect = window.contentRect(forFrameRect: window.frame)
            let shouldAnimate = false
            if abs(currentContentRect.height - targetHeight) > 1 || abs(currentContentRect.width - targetWidth) > 1 {
                let newFrame = window.frameRect(forContentRect: NSRect(
                    x: window.frame.origin.x,
                    y: window.frame.origin.y + (currentContentRect.height - targetHeight),
                    width: targetWidth,
                    height: targetHeight
                ))
                window.setFrame(newFrame, display: true, animate: shouldAnimate)
                coordinator.hasAdjustedInitialFrame = true
            }
        }
    }
}
