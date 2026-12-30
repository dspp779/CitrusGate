import AppKit
import CoreServices
import UniformTypeIdentifiers

final class AppController: NSViewController, NSTableViewDataSource, NSTableViewDelegate, NSMenuItemValidation {
    private enum Screen {
        case games, qr, accounts, otp, classic
    }

    private static let lastGameIDKey = "LegacyLastGameID"
    private static let legacyMapleStoryPathKey = "MapleStoryExecutablePath"
    private static let executablePathPrefix = "ExecutablePath."
    private static let officialNexonPlugAppPath = "/Library/Application Support/Nexon/Plug/NexonPlug.app"
    private static let nexonPlugScheme = "NexonPlug"
    private static let beanfunOTPBundleID = "local.ogom.beanfunotp.legacy"
    private static let ggmWebStartPathKey = "GGMWebStartPath"
    private static let ggmManifestURLString =
        "https://raw.githubusercontent.com/dspp779/CitrusGate/main/metadata/ggm-manifest.json"

    private let ggmManifestStore = GGMManifestStore(
        cacheFolderName: GGMManifestStore.legacyCacheFolderName
    )
    private var ggmManifestUpdater: GGMManifestUpdater?
    private var activeGGMManifest = GGMManifest.fallback()
    private var ggmWebStartPath = ""
    private var ggmBusy = false

    private lazy var client = BeanfunClient(
        log: { message in NSLog("%@", DiagnosticRedactor.redact(message)) },
        manifest: { [weak self] in
            self?.activeGGMManifest ?? GGMManifest.fallback()
        }
    )

    private var screen: Screen = .games {
        didSet { updateVisibility() }
    }

    private var games: [GameDefinition] = GameDefinition.all
    private var selectedGame: GameDefinition?
    private var accounts: [GameAccount] = []
    private var selectedAccountIndex: Int = -1
    private var selectedAccount: GameAccount?
    private var otpResult: OTPResult?

    private var pollTimer: Timer?
    private var countdownTimer: Timer?
    private var qrSecondsRemaining: Int = 60
    private var loginCompletionInFlight = false
    private var quitAfterSuccessfulClassicLaunch = false
    private var pendingClassicPassargTokens: [String]?
    private lazy var releaseNotice = AppReleaseNotice { [weak self] in
        guard let self = self else { return false }
        // The QR screen stays up until a login has finished loading its accounts.
        return self.screen != .qr && !self.ggmBusy && !self.isDownloadingGameClient
            && !self.quitAfterSuccessfulClassicLaunch
    }
    private var isDownloadingGameClient = false {
        didSet { updateGameClientDownloadUI() }
    }
    private var classicDownloadStatus = ""
    private var gameClientDownloadID = UUID()
    private var downloadCancellationRequested = false
    private var classicDownloadProgressWindow: ClassicDownloadProgressWindowController?
    private lazy var nxdlDownloader = NxdlDownloader { message in
        NSLog("%@", DiagnosticRedactor.redact(message))
    }

    private var executablePath: String = "" {
        didSet {
            updateExePathLabel()
        }
    }

    // UI Controls
    private let statusLabel = NSTextField(wrappingLabelWithString: "選擇遊戲")
    private let scrollView = NSScrollView()
    private let tableView = NSTableView()
    private let imageView = NSImageView()
    private let qrStatusLabel = NSTextField(labelWithString: "")

    // Executable path & settings UI
    private let exePathLabel = NSTextField(wrappingLabelWithString: "")
    private let chooseExeButton = NSButton(title: "選擇主程式…", target: nil, action: nil)
    private var exeContainer: NSStackView!
    private var rootStackView: NSStackView!

    // Classic Mode UI
    private let openClassicWebButton = NSButton(title: "開啟官方登入網頁", target: nil, action: nil)
    private let claimNexonPlugButton = NSButton(title: "設定登入連結", target: nil, action: nil)
    private let revealCopiesButton = NSButton(title: "在 Finder 顯示", target: nil, action: nil)
    private let linkTitleLabel = NSTextField(labelWithString: "")
    private let linkDetailLabel = NSTextField(wrappingLabelWithString: "")
    private var linkNoticeBox: NSBox!
    private var nexonPlugLink = NexonPlugLinkCheck.linkedPlaceholder
    private static let appDisplayName = "CitrusGate Legacy"
    private let downloadClassicButton = NSButton(title: "下載經典版", target: nil, action: nil)
    private let downloadMapleStoryButton = NSButton(title: "下載新楓之谷", target: nil, action: nil)
    private var classicContainer: NSStackView!

    // OTP Block UI
    private let accountCaptionLabel = NSTextField(labelWithString: "帳號")
    private let accountField = NSTextField(labelWithString: "")
    private let otpCaptionLabel = NSTextField(labelWithString: "OTP")
    private let otpField = NSTextField(labelWithString: "")

    // Action Buttons
    private let primaryButton = NSButton(title: "下一步", target: nil, action: nil)
    private let secondaryButton = NSButton(title: "複製帳號", target: nil, action: nil)
    private let wineLaunchButton = NSButton(title: "以 Launcher 開啟", target: nil, action: nil)
    private let copyCmdButton = NSButton(title: "複製指令", target: nil, action: nil)
    private let ggmSchemeButton = NSButton(title: "用橘子遊戲管理器開啟", target: nil, action: nil)
    private let ggmWebStartButton = NSButton(title: "以 GGMWebStart 啟動", target: nil, action: nil)
    private var ggmButtonRow: NSStackView!
    private let backButton = NSButton(title: "選擇其他遊戲", target: nil, action: nil)

    override func loadView() {
        view = NSView(frame: NSRect(x: 0, y: 0, width: 440, height: 360))
        buildUI()
    }

    override func viewDidLoad() {
        super.viewDidLoad()
        #if !UI_PREVIEW
        let storedGGM = UserDefaults.standard.string(forKey: Self.ggmWebStartPathKey) ?? ""
        ggmWebStartPath = BeanfunWebStartOTP.resolvedWebStartPath(stored: storedGGM)
        loadGGMManifest()
        tableView.reloadData()
        restoreLastGame()
        NotificationCenter.default.addObserver(
            forName: NSApplication.didBecomeActiveNotification, object: nil, queue: .main
        ) { [weak self] _ in
            // The user may have deleted an old copy or changed the default app in Finder.
            guard let self, self.screen == .classic else { return }
            self.refreshNexonPlugHandlerStatus()
        }
        #endif
        updateVisibility()
    }

    override func viewDidAppear() {
        super.viewDidAppear()
        updateWindowSize(animate: false)
        #if !UI_PREVIEW
        refreshGGMManifestIfNeeded()
        #endif
    }

    #if UI_PREVIEW
    func previewVerifyDownloadLock() {
        let controls = [primaryButton, secondaryButton, wineLaunchButton, copyCmdButton, backButton]
        let before = controls.map { $0.isEnabled }
        isDownloadingGameClient = true
        updateButtons()
        assert(controls.allSatisfy { !$0.isEnabled })
        isDownloadingGameClient = false
        updateButtons()
        assert(controls.map { $0.isEnabled } == before)
    }

    private var previewLinkOverride = false

    func configurePreview(_ state: String, qrImage: NSImage?) {
        executablePath = ""
        if state == "games" { selectedGame = nil; screen = .games; return }
        selectedGame = state.hasPrefix("classic") ? .mapleStoryClassic : .mapleStory
        if state.hasPrefix("classic-") {
            previewLinkOverride = true
            let old = URL(fileURLWithPath: "/Applications/Beanfun OTP Legacy.app")
            nexonPlugLink = state == "classic-copy"
                ? NexonPlugLinkCheck(state: .otherCopy(old), otherCopies: [old])
                : NexonPlugLinkCheck(state: .otherApp(name: "CitrusGate"), otherCopies: [])
        }
        statusLabel.stringValue = "合成資料預覽"
        if state == "qr" || state == "expired" {
            screen = .qr
            imageView.image = qrImage
            qrStatusLabel.stringValue = state == "expired" ? "QR Code 已到期，請重新產生。" : "等待手機確認登入 · 42 秒"
        } else if state == "accounts" || state == "otp" {
            accounts = [GameAccount(id: "preview-account", sn: "fixture", displayName: "很長的冒險帳號名稱，用來檢查截斷與選取")]
            selectedAccountIndex = 0
            selectedAccount = accounts[0]
            screen = state == "otp" ? .otp : .accounts
            if state == "otp" {
                otpResult = OTPResult(value: "12345678", retrievedAt: Date(), commandLine: "")
                accountField.stringValue = "preview-account"
                otpField.stringValue = "12345678"
            }
            tableView.reloadData()
            tableView.selectRowIndexes(IndexSet(integer: 0), byExtendingSelection: false)
        } else { screen = .classic }
        updateVisibility()
    }
    #endif

    deinit {
        stopTimers()
        nxdlDownloader.cancel()
    }

    // MARK: - UI construction

    private func buildUI() {
        setupMainMenu()
        statusLabel.alignment = .center
        statusLabel.font = NSFont.systemFont(ofSize: 13)

        let column = NSTableColumn(identifier: NSUserInterfaceItemIdentifier("main"))
        column.width = 380
        tableView.addTableColumn(column)
        tableView.headerView = nil
        tableView.dataSource = self
        tableView.delegate = self
        tableView.target = self
        tableView.doubleAction = #selector(handleTableDoubleClick)
        tableView.allowsMultipleSelection = false
        tableView.rowHeight = 26

        scrollView.documentView = tableView
        scrollView.hasVerticalScroller = true
        scrollView.borderType = .bezelBorder
        scrollView.translatesAutoresizingMaskIntoConstraints = false
        scrollView.heightAnchor.constraint(equalToConstant: 180).isActive = true

        imageView.imageScaling = .scaleProportionallyUpOrDown
        imageView.translatesAutoresizingMaskIntoConstraints = false
        imageView.widthAnchor.constraint(equalToConstant: 180).isActive = true
        imageView.heightAnchor.constraint(equalToConstant: 180).isActive = true

        qrStatusLabel.alignment = .center
        qrStatusLabel.font = NSFont.systemFont(ofSize: 12)
        qrStatusLabel.textColor = NSColor.disabledControlTextColor

        // Executable Path Section
        exePathLabel.isHidden = true
        exePathLabel.alignment = .center
        exePathLabel.font = NSFont.systemFont(ofSize: 11)
        exePathLabel.textColor = NSColor.secondaryLabelColor
        exePathLabel.maximumNumberOfLines = 2
        exePathLabel.lineBreakMode = .byTruncatingMiddle

        chooseExeButton.bezelStyle = .rounded
        chooseExeButton.target = self
        chooseExeButton.action = #selector(handleChooseExecutable)

        downloadMapleStoryButton.bezelStyle = .rounded
        downloadMapleStoryButton.target = self
        downloadMapleStoryButton.action = #selector(handleDownloadMapleStory)

        exeContainer = NSStackView(views: [exePathLabel, chooseExeButton, downloadMapleStoryButton])
        exeContainer.orientation = .vertical
        exeContainer.alignment = .centerX
        exeContainer.spacing = 6
        exeContainer.translatesAutoresizingMaskIntoConstraints = false

        // Classic Mode Section
        openClassicWebButton.bezelStyle = .rounded
        openClassicWebButton.target = self
        openClassicWebButton.action = #selector(handleOpenClassicWeb)

        claimNexonPlugButton.bezelStyle = .rounded
        claimNexonPlugButton.target = self
        claimNexonPlugButton.action = #selector(handleClaimNexonPlug)

        downloadClassicButton.bezelStyle = .rounded
        downloadClassicButton.target = self
        downloadClassicButton.action = #selector(handleDownloadClassic)

        revealCopiesButton.bezelStyle = .rounded
        revealCopiesButton.target = self
        revealCopiesButton.action = #selector(handleRevealNexonPlugCopies)
        claimNexonPlugButton.keyEquivalent = ""
        linkNoticeBox = makeLinkNoticeBox()

        classicContainer = NSStackView(views: [
            linkNoticeBox,
            openClassicWebButton,
            downloadClassicButton,
        ])
        classicContainer.orientation = .vertical
        classicContainer.alignment = .centerX
        classicContainer.spacing = 8
        classicContainer.translatesAutoresizingMaskIntoConstraints = false

        // OTP Section
        for caption in [accountCaptionLabel, otpCaptionLabel] {
            caption.alignment = .left
            caption.font = NSFont.boldSystemFont(ofSize: 12)
            caption.textColor = NSColor.disabledControlTextColor
        }

        accountField.alignment = .center
        accountField.font = NSFont.systemFont(ofSize: 15)
        accountField.isEditable = false
        accountField.isSelectable = true
        accountField.isBezeled = false
        accountField.drawsBackground = false

        otpField.alignment = .center
        if let base = NSFont.userFixedPitchFont(ofSize: 32) {
            otpField.font = NSFontManager.shared.convert(base, toHaveTrait: .boldFontMask)
        }
        otpField.isEditable = false
        otpField.isSelectable = true
        otpField.isBezeled = false
        otpField.drawsBackground = false

        let otpBlock = NSStackView(views: [
            accountCaptionLabel, accountField, otpCaptionLabel, otpField,
        ])
        otpBlock.orientation = .vertical
        otpBlock.alignment = .leading
        otpBlock.spacing = 4
        otpBlock.setCustomSpacing(12, after: accountField)
        otpBlock.translatesAutoresizingMaskIntoConstraints = false

        // Action Buttons
        primaryButton.bezelStyle = .rounded
        primaryButton.target = self
        primaryButton.action = #selector(handlePrimary)

        secondaryButton.bezelStyle = .rounded
        secondaryButton.target = self
        secondaryButton.action = #selector(handleSecondary)

        wineLaunchButton.bezelStyle = .rounded
        wineLaunchButton.target = self
        wineLaunchButton.action = #selector(handleWineLaunch)

        copyCmdButton.bezelStyle = .rounded
        copyCmdButton.target = self
        copyCmdButton.action = #selector(handleCopyCmd)

        ggmSchemeButton.bezelStyle = .rounded
        ggmSchemeButton.target = self
        ggmSchemeButton.action = #selector(handleGGMScheme)

        ggmWebStartButton.bezelStyle = .rounded
        ggmWebStartButton.target = self
        ggmWebStartButton.action = #selector(handleGGMWebStart)

        backButton.isBordered = false
        backButton.target = self
        backButton.action = #selector(handleBack)
        setSubtleButtonTitle(backButton, title: "‹ 選擇其他遊戲")

        let buttonRow = NSStackView(views: [primaryButton, secondaryButton, wineLaunchButton, copyCmdButton])
        buttonRow.orientation = .horizontal
        buttonRow.spacing = 10
        buttonRow.distribution = .fillEqually
        buttonRow.translatesAutoresizingMaskIntoConstraints = false

        ggmButtonRow = NSStackView(views: [ggmSchemeButton, ggmWebStartButton])
        ggmButtonRow.orientation = .horizontal
        ggmButtonRow.spacing = 10
        ggmButtonRow.distribution = .fillEqually
        ggmButtonRow.translatesAutoresizingMaskIntoConstraints = false

        rootStackView = NSStackView(views: [
            statusLabel, scrollView, imageView, qrStatusLabel, classicContainer, otpBlock, exeContainer, buttonRow, ggmButtonRow, backButton,
        ])
        rootStackView.orientation = .vertical
        rootStackView.alignment = .centerX
        rootStackView.spacing = 10
        rootStackView.edgeInsets = NSEdgeInsets(top: 14, left: 0, bottom: 14, right: 0)
        rootStackView.translatesAutoresizingMaskIntoConstraints = false

        view.addSubview(rootStackView)
        NSLayoutConstraint.activate([
            rootStackView.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 24),
            rootStackView.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -24),
            rootStackView.topAnchor.constraint(equalTo: view.topAnchor),
            rootStackView.bottomAnchor.constraint(lessThanOrEqualTo: view.bottomAnchor),
            scrollView.leadingAnchor.constraint(equalTo: rootStackView.leadingAnchor),
            scrollView.trailingAnchor.constraint(equalTo: rootStackView.trailingAnchor),
            otpBlock.leadingAnchor.constraint(equalTo: rootStackView.leadingAnchor),
            otpBlock.trailingAnchor.constraint(equalTo: rootStackView.trailingAnchor),
            exeContainer.leadingAnchor.constraint(equalTo: rootStackView.leadingAnchor),
            exeContainer.trailingAnchor.constraint(equalTo: rootStackView.trailingAnchor),
            classicContainer.leadingAnchor.constraint(equalTo: rootStackView.leadingAnchor),
            classicContainer.trailingAnchor.constraint(equalTo: rootStackView.trailingAnchor),
            buttonRow.leadingAnchor.constraint(equalTo: rootStackView.leadingAnchor),
            buttonRow.trailingAnchor.constraint(equalTo: rootStackView.trailingAnchor),
            ggmButtonRow.leadingAnchor.constraint(equalTo: rootStackView.leadingAnchor),
            ggmButtonRow.trailingAnchor.constraint(equalTo: rootStackView.trailingAnchor),
        ])
    }

    // MARK: - Visibility & State

    private func updateVisibility() {
        scrollView.isHidden = !(screen == .games || screen == .accounts)
        imageView.isHidden = screen != .qr
        qrStatusLabel.isHidden = screen != .qr
        classicContainer.isHidden = screen != .classic
        otpBlockVisibility(screen == .otp)
        exeContainer.isHidden = !(screen == .qr || screen == .accounts || screen == .otp || screen == .classic)
        let hasExe = !executablePath.isEmpty && FileManager.default.fileExists(atPath: executablePath)
        chooseExeButton.isHidden = hasExe || screen == .classic
        chooseExeButton.isEnabled = !isDownloadingGameClient
        downloadMapleStoryButton.isHidden = hasExe || selectedGame?.id != GameDefinition.mapleStory.id || screen == .classic
        downloadClassicButton.isHidden = hasExe || selectedGame?.id != GameDefinition.mapleStoryClassic.id

        if screen == .classic {
            refreshNexonPlugHandlerStatus()
        }

        if screen == .games || screen == .accounts {
            tableView.reloadData()
        }
        updateButtons()
        updateWindowSize(animate: view.window != nil)
    }

    private func updateWindowSize(animate: Bool = true) {
        view.layoutSubtreeIfNeeded()
        let minH: CGFloat = (screen == .accounts || screen == .otp) ? 460 : ((screen == .qr) ? 440 : 340)
        let targetHeight = max(rootStackView.fittingSize.height, minH)
        guard targetHeight > 0 else { return }

        preferredContentSize = NSSize(width: 440, height: targetHeight)

        if let window = view.window {
            let currentContentRect = window.contentRect(forFrameRect: window.frame)
            if abs(currentContentRect.height - targetHeight) > 1 {
                let newFrame = window.frameRect(forContentRect: NSRect(
                    x: window.frame.origin.x,
                    y: window.frame.origin.y + (currentContentRect.height - targetHeight),
                    width: 440,
                    height: targetHeight
                ))
                window.setFrame(newFrame, display: true, animate: animate)
            }
        }
    }

    private func otpBlockVisibility(_ visible: Bool) {
        accountCaptionLabel.isHidden = !visible
        accountField.isHidden = !visible
        otpCaptionLabel.isHidden = !visible
        otpField.isHidden = !visible
    }

    private func updateButtons() {
        for button in [secondaryButton, wineLaunchButton, copyCmdButton, backButton] { button.isEnabled = true }
        switch screen {
        case .games:
            primaryButton.isHidden = false
            primaryButton.title = "下一步"
            primaryButton.isEnabled = tableView.selectedRow >= 0
            secondaryButton.isHidden = true
            wineLaunchButton.isHidden = true
            copyCmdButton.isHidden = true
            ggmButtonRow.isHidden = true
            backButton.isHidden = true
        case .qr:
            primaryButton.isHidden = false
            primaryButton.title = "重新產生"
            primaryButton.isEnabled = true
            secondaryButton.isHidden = true
            wineLaunchButton.isHidden = true
            copyCmdButton.isHidden = true
            ggmButtonRow.isHidden = true
            backButton.isHidden = false
        case .accounts:
            primaryButton.isHidden = false
            primaryButton.title = "取得 OTP"
            primaryButton.isEnabled = selectedAccountIndex >= 0 && !ggmBusy
            secondaryButton.isHidden = true
            wineLaunchButton.isHidden = true
            copyCmdButton.isHidden = true
            let showGGM = selectedGame?.id == GameDefinition.mapleStory.id
            ggmButtonRow.isHidden = !showGGM
            ggmSchemeButton.isEnabled = selectedAccountIndex >= 0 && !ggmBusy
            ggmWebStartButton.isEnabled = selectedAccountIndex >= 0 && !ggmBusy
            backButton.isHidden = false
        case .otp:
            primaryButton.isHidden = false
            if selectedGame?.id == GameDefinition.mapleStory.id {
                primaryButton.title = "開啟"
                primaryButton.isEnabled = isValidExecutablePath(executablePath)
                secondaryButton.title = "以 Cyder 開啟"
                secondaryButton.isHidden = false
                secondaryButton.isEnabled = isValidExecutablePath(executablePath)
                wineLaunchButton.isHidden = false
                wineLaunchButton.isEnabled = isValidExecutablePath(executablePath)
            } else if isValidExecutablePath(executablePath) {
                primaryButton.title = "開啟"
                primaryButton.isEnabled = true
                secondaryButton.title = "以 Cyder 開啟"
                secondaryButton.isHidden = false
                secondaryButton.isEnabled = true
                wineLaunchButton.isHidden = true
            } else {
                primaryButton.title = "複製 OTP"
                primaryButton.isEnabled = true
                secondaryButton.title = "複製帳號"
                secondaryButton.isHidden = false
                wineLaunchButton.isHidden = true
            }
            copyCmdButton.isHidden = false
            ggmButtonRow.isHidden = true
            backButton.isHidden = false
        case .classic:
            let hasExe = !executablePath.isEmpty && FileManager.default.fileExists(atPath: executablePath)
            if hasExe {
                primaryButton.isHidden = true
            } else {
                primaryButton.title = "選擇主程式…"
                primaryButton.isHidden = false
                primaryButton.isEnabled = !isDownloadingGameClient
            }
            secondaryButton.isHidden = true
            wineLaunchButton.isHidden = true
            copyCmdButton.isHidden = true
            ggmButtonRow.isHidden = true
            backButton.isHidden = false
        }
        if isDownloadingGameClient {
            for button in [primaryButton, secondaryButton, wineLaunchButton, copyCmdButton, ggmSchemeButton, ggmWebStartButton, backButton] { button.isEnabled = false }
        }
    }

    private func updateGameClientDownloadUI() {
        let downloading = isDownloadingGameClient
        let hasExe = !executablePath.isEmpty && FileManager.default.fileExists(atPath: executablePath)
        downloadClassicButton.isHidden = hasExe || selectedGame?.id != GameDefinition.mapleStoryClassic.id
        downloadMapleStoryButton.isHidden = hasExe || selectedGame?.id != GameDefinition.mapleStory.id || screen == .classic
        chooseExeButton.isHidden = hasExe || screen == .classic
        chooseExeButton.isEnabled = !isDownloadingGameClient
        downloadClassicButton.isEnabled = !downloading
        downloadMapleStoryButton.isEnabled = !downloading
        openClassicWebButton.isEnabled = !downloading
        claimNexonPlugButton.isEnabled = !downloading
    }

    private func restoreLastGame() {
        guard let lastID = UserDefaults.standard.string(forKey: Self.lastGameIDKey),
              let index = games.firstIndex(where: { $0.id == lastID }) else { return }
        tableView.selectRowIndexes(IndexSet(integer: index), byExtendingSelection: false)
        tableView.scrollRowToVisible(index)
        loadExecutablePath(for: games[index])
    }

    private func loadExecutablePath(for game: GameDefinition) {
        let key = Self.executablePathPrefix + game.id
        if let stored = UserDefaults.standard.string(forKey: key), !stored.isEmpty {
            executablePath = stored
        } else if game.id == GameDefinition.mapleStory.id,
                  let legacy = UserDefaults.standard.string(forKey: Self.legacyMapleStoryPathKey),
                  !legacy.isEmpty {
            executablePath = legacy
            UserDefaults.standard.set(legacy, forKey: key)
        } else {
            executablePath = ""
        }
    }

    private func saveExecutablePath(_ path: String, for game: GameDefinition) {
        let key = Self.executablePathPrefix + game.id
        UserDefaults.standard.set(path, forKey: key)
        if selectedGame?.id == game.id {
            executablePath = path
        }
    }

    private func updateExePathLabel() {
        guard selectedGame != nil else {
            exePathLabel.stringValue = ""
            exePathLabel.isHidden = true
            exePathLabel.toolTip = nil
            return
        }
        if executablePath.isEmpty {
            exePathLabel.stringValue = ""
        } else if !FileManager.default.fileExists(atPath: executablePath) {
            exePathLabel.stringValue = "⚠️ 找不到主程式：\(executablePath)"
        } else {
            exePathLabel.stringValue = URL(fileURLWithPath: executablePath).lastPathComponent
        }
        exePathLabel.isHidden = exePathLabel.stringValue.isEmpty
        exePathLabel.toolTip = executablePath.isEmpty ? nil : executablePath
        updateButtons()
    }

    private func clearTableSelection() {
        tableView.deselectAll(nil)
        selectedAccountIndex = -1
    }

    private func resetToGames() {
        stopTimers()
        loginCompletionInFlight = false
        accounts = []
        selectedAccount = nil
        clearTableSelection()
        otpResult = nil
        accountField.stringValue = ""
        otpField.stringValue = ""
        imageView.image = nil
        qrStatusLabel.stringValue = ""
        statusLabel.stringValue = "選擇遊戲"
        screen = .games
    }

    // MARK: - Actions

    @objc private func handleTableDoubleClick() {
        guard screen == .games else { return }
        selectGame(at: tableView.clickedRow)
    }

    func tableViewSelectionDidChange(_ notification: Notification) {
        switch screen {
        case .games:
            if games.indices.contains(tableView.selectedRow) {
                loadExecutablePath(for: games[tableView.selectedRow])
            }
            updateButtons()
        case .accounts:
            selectedAccountIndex = tableView.selectedRow
            updateButtons()
        default:
            break
        }
    }

    @objc private func handleChooseExecutable() {
        chooseExecutable()
    }

    @objc private func handleChooseGGMWebStart() {
        chooseGGMWebStart()
    }

    @objc private func handleOpenClassicWeb() {
        guard let url = GameDefinition.mapleStoryClassic.loginURL else { return }
        NSWorkspace.shared.open(url)
        statusLabel.stringValue = "已開啟新楓之谷：經典版登入網頁"
    }

    @objc private func handleDownloadClassic() {
        guard selectedGame?.id == GameDefinition.mapleStoryClassic.id else { return }
        guard !isDownloadingGameClient else { return }

        let destination: URL
        if !executablePath.isEmpty, FileManager.default.fileExists(atPath: executablePath) {
            destination = URL(fileURLWithPath: executablePath).deletingLastPathComponent()
        } else {
            let panel = NSOpenPanel()
            panel.title = "選擇下載資料夾"
            panel.message = "新楓之谷：經典版將下載到此資料夾。檔案很大，請預留足夠的磁碟空間。"
            panel.prompt = "下載到此處"
            panel.canChooseFiles = false
            panel.canChooseDirectories = true
            panel.canCreateDirectories = true
            panel.allowsMultipleSelection = false

            guard panel.runModal() == .OK, let url = panel.url else { return }
            destination = url
        }

        beginGameClientDownload(
            targetGame: GameDefinition.mapleStoryClassic,
            config: .nxdlClassic,
            destination: destination,
            progressTitle: "下載新楓之谷：經典版",
            statusWhileDownloading: "正在下載新楓之谷：經典版…",
            missingExecutableHint: "下載完成，請手動選擇 Maplestory_Classic.exe",
            logLabel: "經典版"
        )
    }

    @objc private func handleDownloadMapleStory() {
        guard selectedGame?.id == GameDefinition.mapleStory.id else { return }
        guard !isDownloadingGameClient else { return }

        let destination: URL
        if !executablePath.isEmpty, FileManager.default.fileExists(atPath: executablePath) {
            destination = URL(fileURLWithPath: executablePath).deletingLastPathComponent()
        } else {
            let panel = NSOpenPanel()
            panel.title = "選擇下載資料夾"
            panel.message = "新楓之谷將下載到此資料夾。檔案很大，請預留足夠的磁碟空間。"
            panel.prompt = "下載到此處"
            panel.canChooseFiles = false
            panel.canChooseDirectories = true
            panel.canCreateDirectories = true
            panel.allowsMultipleSelection = false

            guard panel.runModal() == .OK, let url = panel.url else { return }
            destination = url
        }

        beginGameClientDownload(
            targetGame: GameDefinition.mapleStory,
            config: .cmsdlMapleStory,
            destination: destination,
            progressTitle: "下載新楓之谷",
            statusWhileDownloading: "正在下載新楓之谷…",
            missingExecutableHint: "下載完成，請手動選擇 MapleStory.exe",
            logLabel: "新楓之谷"
        )
    }

    private func downloadClassicNewLocation() {
        guard selectedGame?.id == GameDefinition.mapleStoryClassic.id else { return }
        guard !isDownloadingGameClient else { return }

        let panel = NSOpenPanel()
        panel.title = "選擇下載資料夾"
        panel.message = "新楓之谷：經典版將下載到此資料夾。檔案很大，請預留足夠的磁碟空間。"
        panel.prompt = "下載到此處"
        panel.canChooseFiles = false
        panel.canChooseDirectories = true
        panel.canCreateDirectories = true
        panel.allowsMultipleSelection = false

        guard panel.runModal() == .OK, let destination = panel.url else { return }

        beginGameClientDownload(
            targetGame: GameDefinition.mapleStoryClassic,
            config: .nxdlClassic,
            destination: destination,
            progressTitle: "下載新楓之谷：經典版",
            statusWhileDownloading: "正在下載新楓之谷：經典版…",
            missingExecutableHint: "下載完成，請手動選擇 Maplestory_Classic.exe",
            logLabel: "經典版"
        )
    }

    private func downloadMapleStoryNewLocation() {
        guard selectedGame?.id == GameDefinition.mapleStory.id else { return }
        guard !isDownloadingGameClient else { return }

        let panel = NSOpenPanel()
        panel.title = "選擇下載資料夾"
        panel.message = "新楓之谷將下載到此資料夾。檔案很大，請預留足夠的磁碟空間。"
        panel.prompt = "下載到此處"
        panel.canChooseFiles = false
        panel.canChooseDirectories = true
        panel.canCreateDirectories = true
        panel.allowsMultipleSelection = false

        guard panel.runModal() == .OK, let destination = panel.url else { return }

        beginGameClientDownload(
            targetGame: GameDefinition.mapleStory,
            config: .cmsdlMapleStory,
            destination: destination,
            progressTitle: "下載新楓之谷",
            statusWhileDownloading: "正在下載新楓之谷…",
            missingExecutableHint: "下載完成，請手動選擇 MapleStory.exe",
            logLabel: "新楓之谷"
        )
    }

    private func setupMainMenu() {
        let mainMenu = NSApp.mainMenu ?? NSMenu()
        NSApp.mainMenu = mainMenu

        let exeMenuItem = NSMenuItem(title: "主程式", action: nil, keyEquivalent: "")
        let exeSubMenu = NSMenu(title: "主程式")

        let chooseItem = NSMenuItem(title: "選擇主程式", action: #selector(handleChooseExecutable), keyEquivalent: "")
        chooseItem.target = self
        exeSubMenu.addItem(chooseItem)

        let chooseGGMItem = NSMenuItem(title: "選擇 GGMWebStart…", action: #selector(handleChooseGGMWebStart), keyEquivalent: "")
        chooseGGMItem.target = self
        exeSubMenu.addItem(chooseGGMItem)

        let downloadItem = NSMenuItem(title: "下載主程式", action: #selector(handleDownloadMenuAction), keyEquivalent: "")
        downloadItem.target = self
        exeSubMenu.addItem(downloadItem)

        let updateItem = NSMenuItem(title: "更新主程式", action: #selector(handleUpdateMenuAction), keyEquivalent: "")
        updateItem.target = self
        exeSubMenu.addItem(updateItem)

        exeSubMenu.addItem(.separator())
        let releaseItem = NSMenuItem(title: "檢查 CitrusGate 更新…", action: #selector(handleCheckRelease), keyEquivalent: "")
        releaseItem.target = self
        exeSubMenu.addItem(releaseItem)
        let autoReleaseItem = NSMenuItem(title: "自動檢查更新", action: #selector(handleToggleReleaseCheck(_:)), keyEquivalent: "")
        autoReleaseItem.target = self
        exeSubMenu.addItem(autoReleaseItem)

        exeMenuItem.submenu = exeSubMenu
        mainMenu.addItem(exeMenuItem)
    }

    /// Called shortly after launch, once any link that started the app has arrived.
    func checkReleaseAutomatically() { releaseNotice.checkAutomatically() }

    @objc private func handleCheckRelease() { releaseNotice.check(userInitiated: true) }

    @objc private func handleToggleReleaseCheck(_ sender: NSMenuItem) {
        releaseNotice.checksAutomatically = !releaseNotice.checksAutomatically
    }

    func validateMenuItem(_ menuItem: NSMenuItem) -> Bool {
        if menuItem.action == #selector(handleToggleReleaseCheck(_:)) {
            menuItem.state = releaseNotice.checksAutomatically ? .on : .off
            return true
        }
        if menuItem.action == #selector(handleCheckRelease) { return !isDownloadingGameClient }
        guard !isDownloadingGameClient, let game = selectedGame else { return false }
        if menuItem.action == #selector(handleDownloadMenuAction) || menuItem.action == #selector(handleUpdateMenuAction) {
            return game.id == GameDefinition.mapleStory.id || game.id == GameDefinition.mapleStoryClassic.id
        }
        return true
    }

    @objc private func handleDownloadMenuAction() {
        if selectedGame?.id == GameDefinition.mapleStoryClassic.id {
            downloadClassicNewLocation()
        } else {
            downloadMapleStoryNewLocation()
        }
    }

    @objc private func handleUpdateMenuAction() {
        if selectedGame?.id == GameDefinition.mapleStoryClassic.id {
            handleDownloadClassic()
        } else {
            handleDownloadMapleStory()
        }
    }

    private func presentDiskGate(evaluation: DiskSpaceEvaluation) -> Bool {
        let needed = ByteCountFormat.string(bytes: evaluation.totalBytes)
        let free = ByteCountFormat.string(bytes: evaluation.freeBytes)
        let minimum = ByteCountFormat.string(bytes: evaluation.minimumBytes)
        switch evaluation.verdict {
        case .ok:
            return true
        case .blocked:
            let alert = NSAlert()
            alert.messageText = "磁碟空間不足"
            alert.informativeText =
                "下載約需 \(needed)，目的地磁碟剩餘 \(free)。\n至少需要 \(minimum) 才能下載。"
            alert.alertStyle = .critical
            alert.addButton(withTitle: "確定")
            alert.runModal()
            return false
        case .warn:
            let alert = NSAlert()
            alert.messageText = "磁碟空間偏低"
            alert.informativeText =
                "下載約需 \(needed)，目的地磁碟剩餘 \(free)。\n建議至少保留約 \(ByteCountFormat.string(bytes: evaluation.comfortableBytes))（總量的 105%）。仍要繼續嗎？"
            alert.alertStyle = .warning
            alert.addButton(withTitle: "仍要下載")
            alert.addButton(withTitle: "取消")
            return alert.runModal() == .alertFirstButtonReturn
        }
    }

    private func beginGameClientDownload(
        targetGame: GameDefinition,
        config: GameClientToolConfig,
        destination: URL,
        progressTitle: String,
        statusWhileDownloading: String,
        missingExecutableHint: String,
        logLabel: String,
        isDeepUpdate: Bool = false
    ) {
        gameClientDownloadID = UUID()
        let downloadID = gameClientDownloadID
        downloadCancellationRequested = false
        isDownloadingGameClient = true
        classicDownloadStatus = "正在確認更新路線…"
        statusLabel.stringValue = classicDownloadStatus
        updateButtons()
        let window = ClassicDownloadProgressWindowController(title: progressTitle) { [weak self] in
            self?.handleCancelGameClientDownload()
        }
        classicDownloadProgressWindow = window
        window.apply(update: .message(classicDownloadStatus))
        window.show(relativeTo: view.window)

        func fail(_ error: Error) {
            guard self.gameClientDownloadID == downloadID else { return }
            if self.downloadCancellationRequested || (error as? NxdlDownloaderError).map({ if case .cancelled = $0 { return true }; return false }) == true {
                self.statusLabel.stringValue = "已取消，既有遊戲檔案已保留；重試可能重新下載。"
            } else {
                self.showError(error)
                self.statusLabel.stringValue = "更新尚未完成，請稍後重試。"
            }
            self.finishGameClientDownload()
        }
        func proceed(_ plan: ClientUpdatePlan) {
            guard self.gameClientDownloadID == downloadID else { return }
            guard !self.downloadCancellationRequested else { fail(NxdlDownloaderError.cancelled); return }
            // Same answer as the modern app's check: nothing to download.
            // A full repair stays available through the deep update.
            if plan.isCurrent && !isDeepUpdate {
                self.finishGameClientDownload()
                self.statusLabel.stringValue = plan.detail
                return
            }
            self.nxdlDownloader.probeTotalSize(config: config, onUpdate: { update in
                DispatchQueue.main.async {
                    guard self.gameClientDownloadID == downloadID, !self.downloadCancellationRequested else { return }
                    self.classicDownloadProgressWindow?.apply(update: update)
                }
            }, completion: { result in
                DispatchQueue.main.async {
                    guard self.gameClientDownloadID == downloadID else { return }
                    guard !self.downloadCancellationRequested else { fail(NxdlDownloaderError.cancelled); return }
                    switch result {
                    case let .failure(error): fail(error)
                    case let .success(total):
                        do {
                            if let problem = LaunchPreflight.destinationProblem(destination) { throw BeanfunError.rejected(problem) }
                            try ClientUpdateTransaction.reclaimAbandoned(destination: destination)
                            let free = try VolumeFreeSpace.freeBytes(forDirectory: destination)
                            let reserve = plan.operation == .patch
                                ? DiskSpaceGate.updateReserve(total: total, patch: plan.downloadBytes ?? total)
                                : FileManager.default.fileExists(atPath: destination.path) ? DiskSpaceGate.updateReserve(total: total, patch: 0) : total
                            guard self.presentDiskGate(evaluation: DiskSpaceGate.evaluate(totalBytes: reserve, freeBytes: free)) else {
                                self.statusLabel.stringValue = "已取消，既有檔案已保留。"
                                self.finishGameClientDownload(); return
                            }
                            guard !self.downloadCancellationRequested else { fail(NxdlDownloaderError.cancelled); return }
                            self.startGameClientDownload(targetGame: targetGame, config: config,
                                to: destination, progressTitle: progressTitle,
                                statusWhileDownloading: statusWhileDownloading,
                                missingExecutableHint: missingExecutableHint, logLabel: logLabel,
                                operation: plan.operation)
                        } catch { fail(error) }
                    }
                }
            })
        }
        let installed = nxdlDownloader.findPrimaryExecutable(config: config, in: destination) != nil
        if !isDeepUpdate && installed {
            classicDownloadProgressWindow?.apply(update: .stage(.appStep(.prepare, "檢查目前版本")))
            nxdlDownloader.inspectClient(config: config, destination: destination) { result in
                DispatchQueue.main.async {
                    guard self.gameClientDownloadID == downloadID else { return }
                    guard !self.downloadCancellationRequested else { fail(NxdlDownloaderError.cancelled); return }
                    switch result {
                    case let .success(plan): proceed(plan)
                    case let .failure(error): fail(error)
                    }
                }
            }
        } else { proceed(.fullDownload("檢查並下載用戶端")) }
    }

    private func startGameClientDownload(
        targetGame: GameDefinition,
        config: GameClientToolConfig,
        to destination: URL,
        progressTitle: String,
        statusWhileDownloading: String,
        missingExecutableHint: String,
        logLabel: String,
        operation: ClientUpdatePlan.Operation = .download
    ) {
        let downloadID = gameClientDownloadID
        classicDownloadStatus = "準備下載…"
        statusLabel.stringValue = statusWhileDownloading

        let progressWindow = classicDownloadProgressWindow ?? ClassicDownloadProgressWindowController(title: progressTitle) { [weak self] in
            self?.handleCancelGameClientDownload()
        }
        classicDownloadProgressWindow = progressWindow
        progressWindow.apply(update: .message("準備下載…"))
        progressWindow.show(relativeTo: view.window)

        nxdlDownloader.downloadClient(config: config, to: destination, operation: operation, onUpdate: { [weak self] update in
            DispatchQueue.main.async {
                guard let self, self.gameClientDownloadID == downloadID else { return }
                self.classicDownloadProgressWindow?.apply(update: update)
                if case let .message(message) = update {
                    self.classicDownloadStatus = message
                } else if case let .progress(progress) = update, !progress.statusMessage.isEmpty {
                    self.classicDownloadStatus = progress.statusMessage
                }
            }
        }, completion: { [weak self] result in
            DispatchQueue.main.async {
                guard let self, self.gameClientDownloadID == downloadID else { return }
                switch result {
                case .success:
                    if let exePath = self.nxdlDownloader.findPrimaryExecutable(config: config, in: destination) {
                        self.saveExecutablePath(exePath, for: targetGame)
                        self.statusLabel.stringValue = self.nxdlDownloader.completionNote
                        NSLog("%@下載完成：%@，主程式=%@", logLabel, destination.path, exePath)
                    } else {
                        self.statusLabel.stringValue = missingExecutableHint
                        NSLog("%@下載完成：%@（未自動找到主程式）", logLabel, destination.path)
                    }
                case let .failure(error as NxdlDownloaderError):
                    if case .cancelled = error {
                        self.statusLabel.stringValue = "已取消，既有遊戲檔案已保留；重試可能重新下載。"
                    } else {
                        self.showError(error)
                        self.statusLabel.stringValue = "下載失敗"
                    }
                case let .failure(error):
                    self.showError(error)
                    self.statusLabel.stringValue = "下載失敗"
                }
                self.finishGameClientDownload()
            }
        })
    }

    @objc private func handleCancelGameClientDownload() {
        guard isDownloadingGameClient, !downloadCancellationRequested else { return }
        downloadCancellationRequested = true
        classicDownloadProgressWindow?.setCancelling()
        nxdlDownloader.cancel()
    }

    private func finishGameClientDownload() {
        isDownloadingGameClient = false
        downloadCancellationRequested = false
        gameClientDownloadID = UUID()
        classicDownloadStatus = ""
        classicDownloadProgressWindow?.closeProgressWindow()
        classicDownloadProgressWindow = nil
        updateGameClientDownloadUI()
        updateButtons()
    }

    @objc private func handleClaimNexonPlug() {
        let appURL = Bundle.main.bundleURL
        if #available(macOS 12.0, *) {
            // Bind by location so a same-ID copy (old "Beanfun OTP Legacy.app") cannot keep the link.
            NSWorkspace.shared.setDefaultApplication(at: appURL, toOpenURLsWithScheme: Self.nexonPlugScheme) { [weak self] error in
                DispatchQueue.main.async {
                    guard let self else { return }
                    if let error {
                        self.showError(BeanfunError.rejected("設定登入連結失敗：\(error.localizedDescription)"))
                    } else {
                        self.finishClaimNexonPlug()
                    }
                }
            }
            return
        }
        // macOS 10.12–11 can only bind by bundle ID; re-registering this copy first
        // makes Launch Services prefer it over other copies with the same ID.
        _ = LSRegisterURL(appURL as CFURL, true)
        let status = LSSetDefaultHandlerForURLScheme(
            Self.nexonPlugScheme as NSString,
            Self.beanfunOTPBundleID as NSString
        )
        if status == noErr {
            finishClaimNexonPlug()
        } else {
            showError(BeanfunError.rejected("設定 NexonPlug 處理程式失敗（代碼 \(status)）"))
        }
    }

    private func finishClaimNexonPlug() {
        refreshNexonPlugHandlerStatus()
        statusLabel.stringValue = nexonPlugLink.isLinked
            ? "已將 NexonPlug 設為由這個 CitrusGate Legacy 處理"
            : "macOS 仍指向其他副本，請在 Finder 刪除不用的副本後再試一次"
    }

    @objc private func handleRevealNexonPlugCopies() {
        let urls = nexonPlugLink.state == .temporaryLocation
            ? [Bundle.main.bundleURL]
            : NexonPlugLinkCopy.copiesToReveal(nexonPlugLink)
        guard !urls.isEmpty else { return }
        NSWorkspace.shared.activateFileViewerSelecting(urls)
    }

    private func refreshNexonPlugHandlerStatus() {
        #if UI_PREVIEW
        if previewLinkOverride { applyNexonPlugLink(); return }
        #endif
        let probe = URL(string: "\(Self.nexonPlugScheme)://check")!
        let handlerURL = NSWorkspace.shared.urlForApplication(toOpen: probe)
        let handlerName = handlerURL.map { FileManager.default.displayName(atPath: $0.path) }
            .map { $0.hasSuffix(".app") ? String($0.dropLast(4)) : $0 }
        let selfURL = Bundle.main.bundleURL
        let readOnly = (try? selfURL.resourceValues(forKeys: [.volumeIsReadOnlyKey]))?.volumeIsReadOnly ?? false
        let copies = LSCopyApplicationURLsForBundleIdentifier(Self.beanfunOTPBundleID as CFString, nil)?
            .takeRetainedValue() as? [URL] ?? []
        nexonPlugLink = NexonPlugLinkCheck.evaluate(
            handlerBundleID: handlerURL.flatMap { Bundle(url: $0)?.bundleIdentifier },
            handlerURL: handlerURL,
            handlerName: handlerName,
            selfBundleID: Self.beanfunOTPBundleID,
            selfURL: selfURL,
            selfOnReadOnlyVolume: readOnly,
            sameIDCopies: copies
        )
        applyNexonPlugLink()
    }

    private func applyNexonPlugLink() {
        let check = nexonPlugLink
        let name = Self.appDisplayName
        linkNoticeBox.isHidden = !check.needsAttention
        linkTitleLabel.stringValue = NexonPlugLinkCopy.title(check, appName: name)
        linkDetailLabel.stringValue = NexonPlugLinkCopy.detail(check, appName: name)
        if let fix = NexonPlugLinkCopy.fixTitle(check, appName: name) {
            claimNexonPlugButton.title = fix
            claimNexonPlugButton.isHidden = false
        } else {
            claimNexonPlugButton.isHidden = true
        }
        let copies = NexonPlugLinkCopy.copiesToReveal(check)
        if check.state == .temporaryLocation {
            revealCopiesButton.title = "在 Finder 顯示這個 App"
            revealCopiesButton.isHidden = false
        } else {
            revealCopiesButton.title = copies.count == 1 ? "在 Finder 顯示該副本" : "在 Finder 顯示 \(copies.count) 個副本"
            revealCopiesButton.isHidden = copies.isEmpty
        }
        let warning = !check.isLinked
        linkNoticeBox.fillColor = warning ? NSColor.systemOrange.withAlphaComponent(0.12) : NSColor.controlBackgroundColor
        linkNoticeBox.borderColor = warning ? NSColor.systemOrange.withAlphaComponent(0.45) : NSColor.gridColor
        updateWindowSize(animate: false)
    }

    private func makeLinkNoticeBox() -> NSBox {
        linkTitleLabel.font = NSFont.boldSystemFont(ofSize: 12)
        linkDetailLabel.font = NSFont.systemFont(ofSize: 11)
        linkDetailLabel.textColor = NSColor.secondaryLabelColor
        linkDetailLabel.preferredMaxLayoutWidth = 340
        for button in [claimNexonPlugButton, revealCopiesButton] {
            button.controlSize = .small
            button.font = NSFont.systemFont(ofSize: NSFont.smallSystemFontSize)
        }
        let buttons = NSStackView(views: [claimNexonPlugButton, revealCopiesButton])
        buttons.orientation = .horizontal
        buttons.spacing = 8
        let stack = NSStackView(views: [linkTitleLabel, linkDetailLabel, buttons])
        stack.orientation = .vertical
        stack.alignment = .leading
        stack.spacing = 6
        stack.edgeInsets = NSEdgeInsets(top: 10, left: 12, bottom: 10, right: 12)
        stack.translatesAutoresizingMaskIntoConstraints = false
        let box = NSBox()
        box.boxType = .custom
        box.cornerRadius = 8
        box.borderWidth = 1
        box.titlePosition = .noTitle
        box.contentViewMargins = .zero
        box.translatesAutoresizingMaskIntoConstraints = false
        box.contentView?.addSubview(stack)
        if let content = box.contentView {
            NSLayoutConstraint.activate([
                stack.leadingAnchor.constraint(equalTo: content.leadingAnchor),
                stack.trailingAnchor.constraint(equalTo: content.trailingAnchor),
                stack.topAnchor.constraint(equalTo: content.topAnchor),
                stack.bottomAnchor.constraint(equalTo: content.bottomAnchor),
            ])
        }
        box.widthAnchor.constraint(equalToConstant: 380).isActive = true
        box.isHidden = true
        return box
    }

    @objc private func handlePrimary() {
        switch screen {
        case .games:
            selectGame(at: tableView.selectedRow)
        case .qr:
            stopTimers()
            startLogin()
        case .accounts:
            guard accounts.indices.contains(selectedAccountIndex) else { return }
            fetchOTP(for: accounts[selectedAccountIndex])
        case .otp:
            if isValidExecutablePath(executablePath) {
                launchViaOpen()
            } else {
                guard let otp = otpResult else { return }
                copyToPasteboard(otp.value)
                statusLabel.stringValue = "OTP 已複製"
            }
        case .classic:
            chooseExecutable()
        }
    }

    @objc private func handleSecondary() {
        guard screen == .otp else { return }
        if isValidExecutablePath(executablePath), let game = selectedGame {
            launchViaOpen(launcher: .cyder(for: game))
        } else if let otp = otpResult {
            copyToPasteboard(otp.value)
            statusLabel.stringValue = "OTP 已複製"
        } else if let account = selectedAccount {
            copyToPasteboard(account.id)
            statusLabel.stringValue = "帳號已複製"
        }
    }

    @objc private func handleWineLaunch() {
        guard screen == .otp else { return }
        launchViaMapleStoryLauncherWine()
    }

    @objc private func handleCopyCmd() {
        guard screen == .otp, let game = selectedGame, let account = selectedAccount, let otp = otpResult else { return }
        let path = executablePath.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !path.isEmpty else {
            showError(BeanfunError.rejected("請先指定 \(game.executableName) 主程式位置"))
            return
        }
        let cmd: String
        if game.id == GameDefinition.mapleStory.id {
            cmd = LaunchCommandBuilder.nexonWineCommand(
                executablePath: path,
                accountID: account.id,
                otp: otp.value
            )
        } else {
            cmd = LaunchCommandBuilder.openCommand(
                executablePath: path,
                game: game,
                accountID: account.id,
                otp: otp.value
            )
        }
        copyToPasteboard(cmd)
        statusLabel.stringValue = "啟動指令已複製"
    }

    @objc private func handleGGMScheme() {
        guard selectedGame?.id == GameDefinition.mapleStory.id else { return }
        guard CyderInstallation.isOfficialCyderInstalled() else {
            showError(BeanfunError.rejected("請先安裝 Cyder 正式版。"))
            return
        }
        guard let account = currentAccountForGGM() else { return }
        setGGMBusy(true)
        statusLabel.stringValue = "正在準備 \(account.displayName) 的 gamaniagames://…"
        client.prepareGGMLaunchTicket(for: account, game: GameDefinition.mapleStory) { [weak self] result in
            guard let self = self else { return }
            self.setGGMBusy(false)
            switch result {
            case let .success(ticket):
                self.launchViaGamaniagamesScheme(ticket)
            case let .failure(error):
                self.showError(error)
            }
        }
    }

    @objc private func handleGGMWebStart() {
        guard selectedGame?.id == GameDefinition.mapleStory.id else { return }
        guard CyderInstallation.isOfficialCyderInstalled() else {
            showError(BeanfunError.rejected("請先安裝 Cyder 正式版，才能啟動 gamania Games Manager。"))
            return
        }
        guard validatedGGMWebStartPath() != nil else {
            chooseGGMWebStart()
            return
        }
        guard let account = currentAccountForGGM() else { return }
        setGGMBusy(true)
        statusLabel.stringValue = "正在準備 \(account.displayName) 的 GGMWebStart…"
        client.prepareGGMLaunchTicket(for: account, game: GameDefinition.mapleStory) { [weak self] result in
            guard let self = self else { return }
            self.setGGMBusy(false)
            switch result {
            case let .success(ticket):
                self.launchViaGGMWebStart(ticket)
            case let .failure(error):
                self.showError(error)
            }
        }
    }

    private func currentAccountForGGM() -> GameAccount? {
        if let selectedAccount { return selectedAccount }
        guard accounts.indices.contains(selectedAccountIndex) else {
            showError(BeanfunError.rejected("請先選擇新楓之谷帳號"))
            return nil
        }
        return accounts[selectedAccountIndex]
    }

    private func setGGMBusy(_ busy: Bool) {
        ggmBusy = busy
        updateButtons()
    }

    private func loadGGMManifest() {
        do {
            let fallback = try ggmManifestStore.loadFallbackManifest()
            activeGGMManifest = fallback
            if let cached = try ggmManifestStore.loadCachedManifest(),
               cached.isNewer(than: fallback) {
                activeGGMManifest = cached
            }
        } catch {
            activeGGMManifest = GGMManifest.fallback()
        }
        if let url = URL(string: Self.ggmManifestURLString) {
            ggmManifestUpdater = GGMManifestUpdater(
                manifestURL: url,
                store: ggmManifestStore,
                log: { message in NSLog("%@", DiagnosticRedactor.redact(message)) }
            )
        }
    }

    private func refreshGGMManifestIfNeeded() {
        ggmManifestUpdater?.refreshIfNeeded(current: activeGGMManifest) { [weak self] updated in
            self?.activeGGMManifest = updated
        }
    }

    private var resolvedGGMWebStartPath: String {
        BeanfunWebStartOTP.resolvedWebStartPath(stored: ggmWebStartPath)
    }

    private func validatedGGMWebStartPath() -> String? {
        let path = resolvedGGMWebStartPath
        let name = URL(fileURLWithPath: path).lastPathComponent.lowercased()
        guard name == "ggmwebstart.exe", FileManager.default.fileExists(atPath: path) else {
            return nil
        }
        return path
    }

    private func chooseGGMWebStart() {
        let panel = NSOpenPanel()
        panel.title = "選擇 GGMWebStart.exe"
        panel.message = "從 Cyder bottle 的 drive_c／Program Files／gamania Games／gamania Games Manager 選擇 GGMWebStart.exe"
        panel.prompt = "選擇"
        panel.canChooseFiles = true
        panel.canChooseDirectories = false
        panel.allowsMultipleSelection = false
        if #available(macOS 11.0, *) {
            panel.allowedContentTypes = [UTType(filenameExtension: "exe") ?? .data]
        } else {
            panel.allowedFileTypes = ["exe"]
        }
        let resolved = URL(fileURLWithPath: resolvedGGMWebStartPath)
        let managerFolder = resolved.deletingLastPathComponent()
        if FileManager.default.fileExists(atPath: managerFolder.path) {
            panel.directoryURL = managerFolder
        } else {
            let bottles = NSHomeDirectory() + "/Library/Application Support/Cyder/bottles"
            if FileManager.default.fileExists(atPath: bottles) {
                panel.directoryURL = URL(fileURLWithPath: bottles)
            }
        }

        guard panel.runModal() == .OK, let url = panel.url else { return }
        guard url.lastPathComponent.lowercased() == "ggmwebstart.exe" else {
            showError(BeanfunError.rejected("請選擇 GGMWebStart.exe，不要選 MapleStory.exe"))
            return
        }
        ggmWebStartPath = url.path
        UserDefaults.standard.set(url.path, forKey: Self.ggmWebStartPathKey)
        statusLabel.stringValue = "已記住 GGMWebStart.exe 位置"
    }

    private func launchViaGamaniagamesScheme(_ ticket: GGMLaunchTicket) {
        let standardError = Pipe()
        do {
            try runProcess(
                launchPath: "/usr/bin/open",
                arguments: BeanfunWebStartOTP.openSchemeArguments(uri: ticket.uri),
                standardError: standardError
            ) { [weak self] process in
                let errorData = standardError.fileHandleForReading.readDataToEndOfFile()
                let errorText = String(data: errorData, encoding: .utf8)?
                    .trimmingCharacters(in: .whitespacesAndNewlines)
                DispatchQueue.main.async {
                    guard let self = self else { return }
                    if process.terminationStatus == 0 {
                        self.statusLabel.stringValue = "已開啟 gamaniagames://"
                    } else {
                        let message = errorText.flatMap { $0.isEmpty ? nil : $0 }
                            ?? "open 結束代碼 \(process.terminationStatus)"
                        self.showError(BeanfunError.rejected(message))
                    }
                }
            }
            statusLabel.stringValue = "正在開啟 gamaniagames://…"
        } catch {
            showError(error)
        }
    }

    private func launchViaGGMWebStart(_ ticket: GGMLaunchTicket) {
        guard CyderInstallation.isOfficialCyderInstalled() else {
            showError(BeanfunError.rejected("請先安裝 Cyder 正式版，才能啟動 gamania Games Manager。"))
            return
        }
        guard let path = validatedGGMWebStartPath() else {
            showError(BeanfunError.rejected(
                BeanfunWebStartOTP.missingWebStartPathDescription(path: resolvedGGMWebStartPath)
            ))
            return
        }
        let standardError = Pipe()
        do {
            try runProcess(
                launchPath: "/usr/bin/open",
                arguments: BeanfunWebStartOTP.openArguments(uri: ticket.uri, webStartPath: path),
                standardError: standardError
            ) { [weak self] process in
                let errorData = standardError.fileHandleForReading.readDataToEndOfFile()
                let errorText = String(data: errorData, encoding: .utf8)?
                    .trimmingCharacters(in: .whitespacesAndNewlines)
                DispatchQueue.main.async {
                    guard let self = self else { return }
                    if process.terminationStatus == 0 {
                        self.statusLabel.stringValue = "已透過 Games Manager 啟動新楓之谷"
                    } else {
                        let message = errorText.flatMap { $0.isEmpty ? nil : $0 }
                            ?? "open 結束代碼 \(process.terminationStatus)"
                        self.showError(BeanfunError.rejected(message))
                    }
                }
            }
            statusLabel.stringValue = "正在以 Games Manager 啟動新楓之谷…"
        } catch {
            showError(error)
        }
    }

    @objc private func handleBack() {
        guard !isDownloadingGameClient else { return }
        client.reset()
        selectedGame = nil
        resetToGames()
    }

    private func selectGame(at row: Int) {
        guard games.indices.contains(row) else { return }
        let game = games[row]
        selectedGame = game
        loadExecutablePath(for: game)
        UserDefaults.standard.set(game.id, forKey: Self.lastGameIDKey)

        if game.authFlow == .webNexonPlug {
            screen = .classic
            statusLabel.stringValue = "已選擇 \(game.name)"
        } else {
            startLogin()
        }
    }

    private func chooseExecutable() {
        guard !isDownloadingGameClient else { return }
        guard let game = selectedGame else { return }
        let panel = NSOpenPanel()
        panel.title = "選擇 \(game.executableName)"
        panel.message = "選擇要開啟的 \(game.name) 主程式 (.exe)"
        panel.prompt = "選擇"
        panel.canChooseFiles = true
        panel.canChooseDirectories = false
        panel.allowsMultipleSelection = false
        if #available(macOS 11.0, *) {
            panel.allowedContentTypes = [UTType(filenameExtension: "exe") ?? .data]
        } else {
            panel.allowedFileTypes = ["exe"]
        }

        guard panel.runModal() == .OK, let url = panel.url else { return }
        saveExecutablePath(url.path, for: game)
        statusLabel.stringValue = "已設定 \(game.name) 主程式位置"

        if let tokens = pendingClassicPassargTokens {
            pendingClassicPassargTokens = nil
            launchClassic(passargTokens: tokens)
        }
    }

    // MARK: - Login Flow

    private func startLogin() {
        guard let game = selectedGame else { return }
        stopTimers()
        loginCompletionInFlight = false
        imageView.image = nil
        qrStatusLabel.stringValue = ""
        statusLabel.stringValue = "正在建立 \(game.name) 的 QR 登入…"
        screen = .qr
        primaryButton.isEnabled = false
        client.createQRSession { [weak self] result in
            guard let self = self else { return }
            self.primaryButton.isEnabled = true
            switch result {
            case let .success(session):
                self.imageView.image = session.image
                self.qrSecondsRemaining = 60
                self.qrStatusLabel.stringValue = "請使用 Gama Play 掃描 QR Code（60 秒內）"
                self.statusLabel.stringValue = "掃描 QR Code 登入 \(game.name)"
                self.beginPolling()
            case let .failure(error):
                self.showError(error)
            }
        }
    }

    private func beginPolling() {
        stopTimers()
        pollTimer = Timer.scheduledTimer(
            timeInterval: 2, target: self, selector: #selector(pollTick), userInfo: nil, repeats: true
        )
        countdownTimer = Timer.scheduledTimer(
            timeInterval: 1, target: self, selector: #selector(countdownTick), userInfo: nil, repeats: true
        )
    }

    private func stopTimers() {
        pollTimer?.invalidate()
        pollTimer = nil
        countdownTimer?.invalidate()
        countdownTimer = nil
    }

    @objc private func countdownTick() {
        guard screen == .qr else { return }
        qrSecondsRemaining -= 1
        if qrSecondsRemaining <= 0 {
            stopTimers()
            qrStatusLabel.stringValue = "QR Code 已逾時，請按「重新產生」"
            return
        }
        qrStatusLabel.stringValue = "請使用 Gama Play 掃描 QR Code（\(qrSecondsRemaining) 秒內）"
    }

    @objc private func pollTick() {
        client.pollQRLogin { [weak self] result in
            guard let self = self, self.screen == .qr else { return }
            switch result {
            case let .success(status):
                switch status {
                case .confirmed:
                    guard !self.loginCompletionInFlight else { return }
                    self.loginCompletionInFlight = true
                    self.stopTimers()
                    self.completeLogin()
                case .expired:
                    self.stopTimers()
                    self.qrStatusLabel.stringValue = "QR Code 已過期，請按「重新產生」"
                case .waiting:
                    break
                }
            case let .failure(error):
                self.stopTimers()
                self.showError(error)
            }
        }
    }

    private func completeLogin() {
        guard let game = selectedGame else { return }
        statusLabel.stringValue = "登入驗證中…"
        client.completeQRLogin { [weak self] result in
            guard let self = self else { return }
            switch result {
            case .success:
                self.fetchAccounts(for: game)
            case let .failure(error):
                self.showError(error)
                self.resetToGames()
                self.selectedGame = game
            }
        }
    }

    private func fetchAccounts(for game: GameDefinition) {
        statusLabel.stringValue = "取得\(game.name)帳號清單…"
        client.fetchAccounts(for: game) { [weak self] result in
            guard let self = self else { return }
            switch result {
            case let .success(accounts):
                self.accounts = accounts
                if accounts.count == 1, game.id != GameDefinition.mapleStory.id {
                    self.selectedAccountIndex = 0
                    self.fetchOTP(for: accounts[0], autoLaunch: true)
                } else {
                    self.clearTableSelection()
                    if accounts.count == 1 {
                        self.selectedAccountIndex = 0
                        self.tableView.selectRowIndexes(IndexSet(integer: 0), byExtendingSelection: false)
                    }
                    self.statusLabel.stringValue = "選擇\(game.name)帳號"
                    self.screen = .accounts
                }
            case let .failure(error):
                self.showError(error)
                self.resetToGames()
                self.selectedGame = game
            }
        }
    }

    private func fetchOTP(for account: GameAccount, autoLaunch: Bool = false) {
        guard let game = selectedGame else { return }
        statusLabel.stringValue = "取得\(account.displayName)的 OTP…"
        setGGMBusy(true)
        client.fetchOTP(for: account, game: game) { [weak self] result in
            guard let self = self else { return }
            self.setGGMBusy(false)
            switch result {
            case let .success(otp):
                self.selectedAccount = account
                self.otpResult = otp
                self.accountField.stringValue = "\(account.displayName)（\(account.id)）"
                self.otpField.stringValue = otp.value
                self.statusLabel.stringValue = "\(account.displayName) 登入資訊"
                self.screen = .otp

                if autoLaunch, self.isValidExecutablePath(self.executablePath) {
                    self.launchViaOpen()
                }
            case let .failure(error):
                self.showError(error)
            }
        }
    }

    // MARK: - Game Launching Logic

    private func runProcess(
        launchPath: String,
        arguments: [String],
        environment: [String: String]? = nil,
        standardError: Pipe? = nil,
        terminationHandler: ((Process) -> Void)? = nil
    ) throws {
        let process = Process()
        if let environment = environment {
            process.environment = environment
        }
        if let standardError = standardError {
            process.standardError = standardError
        }
        process.terminationHandler = terminationHandler
        if #available(macOS 10.13, *) {
            process.executableURL = URL(fileURLWithPath: launchPath)
            process.arguments = arguments
            try process.run()
        } else {
            process.launchPath = launchPath
            process.arguments = arguments
            process.launch()
        }
    }

    private func launchViaOpen(launcher: OpenLauncher = .defaultApplication) {
        guard let game = selectedGame, let account = selectedAccount, let otp = otpResult else { return }
        let path = executablePath.trimmingCharacters(in: .whitespacesAndNewlines)
        guard isValidExecutablePath(path) else {
            chooseExecutable()
            return
        }

        if let problem = LaunchPreflight.fileProblem(path: executablePath, expectedName: game.executableName) {
            showError(BeanfunError.rejected(problem)); return
        }
        guard LaunchPreflight.application(for: launcher, executable: executablePath) != nil else {
            showError(BeanfunError.rejected("找不到此遊戲的啟動程式，請安裝 Cyder 或設定 .exe 預設開啟程式。")); return
        }
        let standardError = Pipe()
        let args = game.openArguments(
            executablePath: path,
            accountID: account.id,
            otp: otp.value,
            launcher: launcher
        )

        do {
            try clearQuarantineIfNeeded(at: path)
        } catch {
            showError(error)
            return
        }

        switch launcher {
        case .defaultApplication:
            statusLabel.stringValue = "正在開啟\(game.name)…"
        case .cyder, .cyderMapleStoryOEM:
            statusLabel.stringValue = "正在以 Cyder 開啟\(game.name)…"
        }
        do {
            try runProcess(
                launchPath: "/usr/bin/open",
                arguments: args,
                standardError: standardError,
                terminationHandler: { [weak self] process in
                    let errorData = standardError.fileHandleForReading.readDataToEndOfFile()
                    let errorText = String(data: errorData, encoding: .utf8)?.trimmingCharacters(in: .whitespacesAndNewlines)
                    DispatchQueue.main.async {
                        guard let self = self else { return }
                        if process.terminationStatus == 0 {
                            let launchVerb = launcher == .defaultApplication ? "開啟" : "透過 Cyder 開啟"
                            self.statusLabel.stringValue = "已\(launchVerb)\(game.name)"
                        } else {
                            let msg = errorText.flatMap { $0.isEmpty ? nil : $0 } ?? "open 結束代碼 \(process.terminationStatus)"
                            self.showError(BeanfunError.rejected(msg))
                        }
                    }
                }
            )
        } catch {
            showError(error)
        }
    }

    private func launchViaCyder() {
        guard let game = selectedGame else { return }
        launchViaOpen(launcher: .cyder(for: game))
    }

    private func launchViaMapleStoryLauncherWine() {
        guard let game = selectedGame, game.id == GameDefinition.mapleStory.id,
              let account = selectedAccount, let otp = otpResult else { return }
        let path = executablePath.trimmingCharacters(in: .whitespacesAndNewlines)
        guard isValidExecutablePath(path) else {
            chooseExecutable()
            return
        }

        let wineURL = MapleStoryWineLauncher.wineExecutableURL()
        guard FileManager.default.isExecutableFile(atPath: wineURL.path) else {
            showError(BeanfunError.rejected("找不到 MapleStory Launcher 的 Wine。請先安裝並開啟過 MapleStory Launcher。"))
            return
        }

        let args = MapleStoryWineLauncher.arguments(executablePath: path, accountID: account.id, otp: otp.value)
        let env = MapleStoryWineLauncher.processEnvironment()

        statusLabel.stringValue = "正在以 MapleStory Launcher 啟動新楓之谷…"
        do {
            try clearQuarantineIfNeeded(at: path)
            try runProcess(
                launchPath: wineURL.path,
                arguments: args,
                environment: env
            )
            statusLabel.stringValue = "已透過 MapleStory Launcher 啟動新楓之谷"
        } catch {
            showError(error)
        }
    }

    // MARK: - NexonPlug Scheme Handling

    private static let duplicateURLWindow: TimeInterval = 1.0
    private var lastHandledURLString: String?
    private var lastHandledURLDate: Date?

    func handleOpenedURL(_ url: URL, fromColdStart: Bool = false) {
        if fromColdStart {
            quitAfterSuccessfulClassicLaunch = true
        }
        let urlString = url.absoluteString
        let now = Date()
        if urlString == lastHandledURLString,
           let lastDate = lastHandledURLDate,
           now.timeIntervalSince(lastDate) < Self.duplicateURLWindow {
            return
        }
        lastHandledURLString = urlString
        lastHandledURLDate = now

        guard let parsed = NexonPlugURLParser.parse(url) else { return }

        if NexonPlugURLParser.isMapleStoryClassic(gameCode: parsed.gameCode) {
            handleClassicNexonPlug(parsed)
        } else {
            forwardNexonPlug(url)
        }
    }

    private func handleClassicNexonPlug(_ parsed: NexonPlugURLParser.Parsed) {
        guard !isDownloadingGameClient else {
            statusLabel.stringValue = "更新期間暫不啟動遊戲；完成後請重新由官網登入。"
            return
        }
        guard !parsed.passargTokens.isEmpty else {
            showError(BeanfunError.parse("NexonPlug 連結缺少 passarg，無法啟動經典版"))
            return
        }
        let classic = GameDefinition.mapleStoryClassic
        selectedGame = classic
        loadExecutablePath(for: classic)
        screen = .classic
        pendingClassicPassargTokens = parsed.passargTokens

        if !isValidExecutablePath(executablePath) {
            chooseExecutable()
        } else {
            pendingClassicPassargTokens = nil
            launchClassic(passargTokens: parsed.passargTokens)
        }
    }

    private func launchClassic(passargTokens: [String]) {
        let path = executablePath.trimmingCharacters(in: .whitespacesAndNewlines)
        guard isValidExecutablePath(path) else {
            showError(BeanfunError.rejected("請先選擇 Maplestory_Classic.exe"))
            return
        }

        let launcher: OpenLauncher
        if CyderInstallation.isOfficialCyderInstalled() {
            launcher = .cyder
        } else {
            let alert = NSAlert()
            alert.messageText = "未偵測到 Cyder"
            alert.informativeText = "經典版需透過 Cyder 才能可靠傳遞執行參數。請安裝 Cyder 正式版後再試。若仍要以系統預設的「打開方式」開啟，參數可能無法正確傳遞，遊戲可能無法登入。"
            alert.alertStyle = .warning
            alert.addButton(withTitle: "仍要開啟")
            alert.addButton(withTitle: "取消")
            let response = alert.runModal()
            if response != .alertFirstButtonReturn {
                statusLabel.stringValue = "已取消"
                return
            }
            launcher = .defaultApplication
        }

        let standardError = Pipe()
        let args = NexonPlugURLParser.classicOpenArguments(
            executablePath: path,
            passargTokens: passargTokens,
            launcher: launcher
        )

        statusLabel.stringValue = "正在開啟新楓之谷：經典版…"
        do {
            try clearQuarantineIfNeeded(at: path)
            try runProcess(
                launchPath: "/usr/bin/open",
                arguments: args,
                standardError: standardError,
                terminationHandler: { [weak self] process in
                    let errorData = standardError.fileHandleForReading.readDataToEndOfFile()
                    let errorText = String(data: errorData, encoding: .utf8)?.trimmingCharacters(in: .whitespacesAndNewlines)
                    DispatchQueue.main.async {
                        guard let self = self else { return }
                        if process.terminationStatus == 0 {
                            self.statusLabel.stringValue = "已開啟新楓之谷：經典版"
                            if self.quitAfterSuccessfulClassicLaunch {
                                NSApp.terminate(nil)
                            }
                        } else {
                            let msg = errorText.flatMap { $0.isEmpty ? nil : $0 } ?? "open 結束代碼 \(process.terminationStatus)"
                            self.showError(BeanfunError.rejected(msg))
                        }
                    }
                }
            )
        } catch {
            showError(error)
        }
    }

    private func forwardNexonPlug(_ url: URL) {
        let plugPath = Self.officialNexonPlugAppPath
        var isDir: ObjCBool = false
        guard FileManager.default.fileExists(atPath: plugPath, isDirectory: &isDir) else {
            showError(BeanfunError.rejected("找不到 NexonPlug.app，無法轉發其他遊戲的 NexonPlug 連結"))
            return
        }
        do {
            try runProcess(
                launchPath: "/usr/bin/open",
                arguments: ["-a", plugPath, url.absoluteString]
            )
            statusLabel.stringValue = "已將 NexonPlug 連結轉發給官方 NexonPlug"
        } catch {
            showError(error)
        }
    }

    // MARK: - Helpers

    private func clearQuarantineIfNeeded(at path: String) throws {
        let names = try extendedAttributeNames(at: path)
        guard names.contains("com.apple.quarantine") else { return }

        do {
            try removeExtendedAttribute("com.apple.quarantine", at: path)
        } catch {
            let detail = (error as NSError).localizedDescription
            throw BeanfunError.rejected(
                "無法解除檔案的 macOS quarantine，請檢查檔案權限後再試一次：\(path)\n\(detail)"
            )
        }
    }

    private func extendedAttributeNames(at path: String) throws -> [String] {
        let length = listxattr(path, nil, 0, 0)
        guard length >= 0 else {
            throw posixError(errno, path: path)
        }
        guard length > 0 else { return [] }

        var buffer = [CChar](repeating: 0, count: length)
        let result = listxattr(path, &buffer, buffer.count, 0)
        guard result >= 0 else {
            throw posixError(errno, path: path)
        }

        return Data(bytes: buffer, count: result)
            .split(separator: 0)
            .compactMap { String(data: Data($0), encoding: .utf8) }
            .filter { !$0.isEmpty }
    }

    private func removeExtendedAttribute(_ name: String, at path: String) throws {
        if removexattr(path, name, 0) != 0 {
            throw posixError(errno, path: path)
        }
    }

    private func posixError(_ code: Int32, path: String) -> NSError {
        NSError(
            domain: NSPOSIXErrorDomain,
            code: Int(code),
            userInfo: [
                NSLocalizedDescriptionKey: String(cString: strerror(code)),
                NSFilePathErrorKey: path,
            ]
        )
    }

    // MARK: - Helpers

    private func isValidExecutablePath(_ path: String) -> Bool {
        let trimmed = path.trimmingCharacters(in: .whitespacesAndNewlines)
        return !trimmed.isEmpty && FileManager.default.fileExists(atPath: trimmed)
    }

    private func copyToPasteboard(_ value: String) {
        let pasteboard = NSPasteboard.general
        pasteboard.clearContents()
        pasteboard.setString(value, forType: .string)
    }

    private func setSubtleButtonTitle(_ button: NSButton, title: String) {
        let style = NSMutableParagraphStyle()
        style.alignment = .center
        let attributes: [NSAttributedString.Key: Any] = [
            .foregroundColor: NSColor.secondaryLabelColor,
            .font: NSFont.systemFont(ofSize: 12)
        ]
        button.attributedTitle = NSAttributedString(string: title, attributes: attributes)
    }

    private func showError(_ error: Error) {
        if let beanfunError = error as? BeanfunError, beanfunError.isSessionExpired {
            handleSessionExpired(message: beanfunError.localizedDescription)
            return
        }
        let alert = NSAlert()
        alert.messageText = "CitrusGate Legacy"
        alert.informativeText = error.localizedDescription
        alert.alertStyle = .warning
        alert.runModal()
    }

    private func handleSessionExpired(message: String = BeanfunError.defaultExpiredMessage) {
        client.reset()
        stopTimers()
        loginCompletionInFlight = false
        accounts = []
        selectedAccount = nil
        clearTableSelection()
        otpResult = nil
        accountField.stringValue = ""
        otpField.stringValue = ""
        imageView.image = nil
        qrStatusLabel.stringValue = ""

        let msg = message.isEmpty ? BeanfunError.defaultExpiredMessage : message
        statusLabel.stringValue = "登入階段已過期"

        let alert = NSAlert()
        alert.messageText = "登入階段已過期"
        alert.informativeText = msg
        alert.alertStyle = .warning
        if selectedGame != nil && selectedGame?.usesBeanfunQR == true {
            alert.addButton(withTitle: "重新產生 QR Code 並登入")
            alert.addButton(withTitle: "取消")
            if alert.runModal() == .alertFirstButtonReturn {
                startLogin()
            } else {
                resetToGames()
            }
        } else {
            alert.addButton(withTitle: "確定")
            alert.runModal()
            resetToGames()
        }
    }


    // MARK: - NSTableViewDataSource

    func numberOfRows(in tableView: NSTableView) -> Int {
        switch screen {
        case .games: return games.count
        case .accounts: return accounts.count
        default: return 0
        }
    }

    func tableView(_ tableView: NSTableView, objectValueFor tableColumn: NSTableColumn?, row: Int) -> Any? {
        switch screen {
        case .games:
            guard games.indices.contains(row) else { return nil }
            return games[row].name
        case .accounts:
            guard accounts.indices.contains(row) else { return nil }
            let account = accounts[row]
            return "\(account.displayName)（\(account.sn)）"
        default:
            return nil
        }
    }
}
