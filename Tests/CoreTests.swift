import CommonCrypto
import Foundation

@main
enum CoreTests {
    static func main() throws {
        try testKnownDESVector()
        try testHexDecoder()
        try testMapleStoryLaunchArguments()
        try testMultiGameCatalog()
        try testGameLaunchArguments()
        try testAppModes()
        try testShellQuote()
        try testOpenFullLaunchCommand()
        try testNexonWineFullLaunchCommand()
        try testNexonPlugURLParser()
        try testClassicOpenArguments()
        try testClassicOpenArgumentsPreferCyder()
        try testCyderInstallationDetectsPath()
        try testCyderInstallationMissingPath()
        try testMapleStoryWineLauncher()
        try testQuarantineStatusWithoutAttribute()
        try testQuarantineStatusWithAttribute()
        try testQuarantineRemovalErrorDescription()
        try testNxdlProgressParser()
        try testNxdlVerifiedFileNameParser()
        try testNxdlOutputStreamParser()
        try testOpenLauncherArguments()
        try testWindowsPathFilenameNormalizer()
        try testNormalizeWindowsPathFilenamesOnDisk()
        try testNxdlBinaryIntegrity()
        try testCmsdlBinaryPin()
        try testNxdlFailureMessage()
        try testDiskSpaceGate()
        try testClientCheckJSONParser()
        try testIncrementalSizeCalculator()
        try testNxdlManifestParser()
        try testSessionExpiredDetection()
        try testClassicUpdateStatusEnum()
        try testClientUpdateUIHelpers()
        try testNexonPlugHandlerStatus()
        try testNexonPlugLinkCheck()
        try testWebStartOTPQueryMatchesWPFOrder()
        try testWebStartOTPCacheBusterIsInt32()
        try testWebStartOTPExtractsPPPPPFromPage()
        try testGGMLaunchTicketURI()
        try testGGMLaunchTicketState()
        try testGGMManifestValidationAndOrdering()
        try testGGMManifestDecodesPublishedJSON()
        try testGGMManifestStoreRoundTrip()
        try testGGMManifestStoreCacheFolderName()
        try testGGMManifestJSONSerializationRoundTrip()
        try testGGMManifestUpdaterLogsOnMainThread()
        try testGGMWebStartPathResolution()
        try testGGMDecryptLaunchData()
        try testGGMWebLinkValid()
        try testGGMWebLinkRefusals()
        try testGGMWebLinkDuplicateDelivery()
        try testGGMSchemeTargetsCyder()
        try MainActor.assumeIsolated { try testGGMWebLinkEntryPoint(); try testAppUpdateBlocking() }
        try ReleaseTests.run()
        print("CoreTests: 54 tests passed")
    }


    private static func testKnownDESVector() throws {
        let ciphertext = try require(Data(hexString: "897923ff842ec7e7"), "hex decode failed")
        let plaintext = try DESCipher.decryptECB(
            ciphertext: ciphertext,
            asciiKey: Data("12345678".utf8)
        )
        try expect(String(data: plaintext, encoding: .utf8) == "OTP12345", "DES vector mismatch")
    }

    private static func testHexDecoder() throws {
        try expect(Data(hexString: "000102ff") == Data([0, 1, 2, 255]), "hex bytes mismatch")
        try expect(Data(hexString: "abc") == nil, "odd-length hex should fail")
        try expect(Data(hexString: "zz") == nil, "invalid hex should fail")
    }

    private static func testMapleStoryLaunchArguments() throws {
        let arguments = MapleStoryLaunch.openArguments(
            executablePath: "/Games/Maple Story/MapleStory.exe",
            accountID: "T9ACCOUNT",
            otp: "12345678"
        )
        try expect(arguments == [
            "-n",
            "/Games/Maple Story/MapleStory.exe",
            "--args",
            "tw.login.maplestory.beanfun.com",
            "8484",
            "BeanFun",
            "T9ACCOUNT",
            "12345678",
        ], "open launch arguments mismatch")
    }

    private static func testAppModes() throws {
        try expect(AppMode.allCases == [.standard, .advanced], "app mode order mismatch")
        try expect(AppMode.defaultMode == .standard, "standard mode should be the default")
        try expect(AppMode.standard.title == "一般模式", "standard mode title mismatch")
        try expect(AppMode.advanced.title == "進階模式", "advanced mode title mismatch")
    }

    private static func testMultiGameCatalog() throws {
        let games = GameDefinition.all
        try expect(games.count == 4, "expected four games including Classic")
        try expect(Set(games.map(\.id)).count == games.count, "game IDs must be unique")
        try expect(!games.contains { $0.name.contains("爆爆王") }, "BnB must not be included")
        try expect(games.contains { $0.serviceKey == "600309_A2" }, "Mabinogi service missing")
        try expect(games.contains { $0.serviceKey == "300148_AF" }, "Elsword service missing")
        try expect(games.contains { $0.id == "maplestory-classic" }, "Classic missing")
        let classic = try require(games.first { $0.id == "maplestory-classic" }, "classic")
        try expect(classic.authFlow == .webNexonPlug, "classic auth flow")
        try expect(classic.executableName == "Maplestory_Classic.exe", "classic exe name")
        try expect(
            classic.loginURL?.absoluteString == "https://maplestoryclassic.beanfun.com/Main",
            "classic login url"
        )
    }

    private static func testGameLaunchArguments() throws {
        let mabinogi = try require(
            GameDefinition.all.first { $0.id == "mabinogi" },
            "Mabinogi definition missing"
        )
        try expect(
            mabinogi.gameArguments(accountID: "A2ACCOUNT", otp: "OTP123")
                == ["/N:A2ACCOUNT", "/V:OTP123", "/T:gamania"],
            "Mabinogi arguments mismatch"
        )
        let elsword = try require(
            GameDefinition.all.first { $0.id == "elsword" },
            "Elsword definition missing"
        )
        try expect(
            elsword.gameArguments(accountID: "AFACCOUNT", otp: "OTP456")
                == ["AFACCOUNT", "OTP456", "TW"],
            "Elsword arguments mismatch"
        )
        let classic = try require(
            GameDefinition.all.first { $0.id == "maplestory-classic" },
            "Classic definition missing"
        )
        try expect(
            classic.openArguments(executablePath: "/Games/Maplestory_Classic.exe", accountID: "id", otp: "otp")
                == ["-n", "/Games/Maplestory_Classic.exe"],
            "manual launch must not pass unverified arguments"
        )
    }

    private static func testShellQuote() throws {
        try expect(LaunchCommandBuilder.shellQuote("/Games/MapleStory.exe") == "'/Games/MapleStory.exe'", "plain path quote mismatch")
        try expect(
            LaunchCommandBuilder.shellQuote("/Games/Maple Story/MapleStory.exe") == "'/Games/Maple Story/MapleStory.exe'",
            "spaced path quote mismatch"
        )
        try expect(
            LaunchCommandBuilder.shellQuote("/Games/O'Brien/MapleStory.exe") == "'/Games/O'\\''Brien/MapleStory.exe'",
            "single-quote path escaping mismatch"
        )
    }

    private static func testOpenFullLaunchCommand() throws {
        let command = LaunchCommandBuilder.openCommand(
            executablePath: "/Games/Maple Story/MapleStory.exe",
            game: .mapleStory,
            accountID: "T9ACCOUNT",
            otp: "12345678"
        )
        try expect(
            command == "open -n '/Games/Maple Story/MapleStory.exe' --args tw.login.maplestory.beanfun.com 8484 BeanFun T9ACCOUNT 12345678",
            "MapleStory open full command mismatch"
        )

        let cyderCommand = LaunchCommandBuilder.openCommand(
            executablePath: "/Games/Maple Story/MapleStory.exe",
            game: .mapleStory,
            accountID: "T9ACCOUNT",
            otp: "12345678",
            launcher: .cyderMapleStoryOEM
        )
        try expect(
            cyderCommand == "open -n -b 'local.cyder.maplestory-oem25' '/Games/Maple Story/MapleStory.exe' --args tw.login.maplestory.beanfun.com 8484 BeanFun T9ACCOUNT 12345678",
            "MapleStory Cyder OEM open command mismatch"
        )

        let standardCyderCommand = LaunchCommandBuilder.openCommand(
            executablePath: "/Games/mabinogi.exe",
            game: try require(GameDefinition.all.first { $0.id == "mabinogi" }, "Mabinogi missing"),
            accountID: "A2ACCOUNT",
            otp: "OTP123",
            launcher: .cyder
        )
        try expect(
            standardCyderCommand == "open -n -b 'local.cyder.app' '/Games/mabinogi.exe' --args /N:A2ACCOUNT /V:OTP123 /T:gamania",
            "standard Cyder open command mismatch"
        )

        let classic = try require(GameDefinition.all.first { $0.id == "maplestory-classic" }, "Classic missing")
        let manual = LaunchCommandBuilder.openCommand(
            executablePath: "/Games/Maplestory_Classic.exe",
            game: classic,
            accountID: "id",
            otp: "otp"
        )
        try expect(manual == "open -n '/Games/Maplestory_Classic.exe'", "manual open full command must omit --args")
    }

    private static func testNexonWineFullLaunchCommand() throws {
        let command = LaunchCommandBuilder.nexonWineCommand(
            executablePath: "/Games/Maple Story/MapleStory.exe",
            accountID: "T9ACCOUNT",
            otp: "12345678"
        )
        let expected = """
        export CX_ROOT='/Applications/MapleStory Launcher.app/Contents/SharedSupport/maplestoryna'
        export PATH="$CX_ROOT/MapleStory Launcher:$PATH"
        export LANG=zh_TW.UTF-8
        export LC_ALL=zh_TW.UTF-8
        export LC_CTYPE=zh_TW.UTF-8

        wine --bottle maplestory --wait-children --enable-alt-loader macdrv --workdir '/Games/Maple Story' '/Games/Maple Story/MapleStory.exe' tw.login.maplestory.beanfun.com 8484 BeanFun T9ACCOUNT 12345678
        """
        try expect(command == expected, "Nexon Wine full command mismatch")

        let openFallback = LaunchCommandBuilder.fullCommand(
            style: .nexonWine,
            game: try require(GameDefinition.all.first { $0.id == "mabinogi" }, "Mabinogi missing"),
            executablePath: "/Games/mabinogi.exe",
            accountID: "A2ACCOUNT",
            otp: "OTP123"
        )
        try expect(
            openFallback.hasPrefix("open -n "),
            "non-MapleStory must not emit Wine command even if style is nexonWine"
        )
    }

    private static func testNexonPlugURLParser() throws {
        let url = try require(
            URL(string: "nexonplug://?game=2982@2141&passarg=4554314%20sessabc%202373%20944"),
            "classic url"
        )
        let parsed = try require(NexonPlugURLParser.parse(url), "parse classic")
        try expect(parsed.gameCode == "2982", "gameCode")
        try expect(parsed.obdTag == "2141", "obdTag")
        try expect(
            parsed.passargTokens == ["4554314", "sessabc", "2373", "944"],
            "passarg tokens"
        )
        try expect(NexonPlugURLParser.isMapleStoryClassic(gameCode: parsed.gameCode), "is classic")

        let plus = try require(
            URL(string: "NexonPlug://?game=2982@1&passarg=a+b"),
            "plus url"
        )
        let plusParsed = try require(NexonPlugURLParser.parse(plus), "parse plus")
        try expect(plusParsed.passargTokens == ["a", "b"], "plus as space")

        let encodedPlus = try require(
            URL(string: "nexonplug://?game=2982@1&passarg=a%2Bb"),
            "encoded plus url"
        )
        let encodedPlusParsed = try require(NexonPlugURLParser.parse(encodedPlus), "parse encoded plus")
        try expect(encodedPlusParsed.passargTokens == ["a+b"], "encoded plus preserved")

        let other = try require(URL(string: "nexonplug://?game=9999@1&passarg=x"), "other")
        let otherParsed = try require(NexonPlugURLParser.parse(other), "parse other")
        try expect(!NexonPlugURLParser.isMapleStoryClassic(gameCode: otherParsed.gameCode), "not classic")

        try expect(NexonPlugURLParser.parse(URL(string: "https://example.com")!) == nil, "wrong scheme")
        try expect(NexonPlugURLParser.parse(URL(string: "nexonplug://?passarg=x")!) == nil, "missing game")
    }

    private static func testMapleStoryWineLauncher() throws {
        let exe = "/Games/Maple Story/MapleStory.exe"
        let args = MapleStoryWineLauncher.arguments(
            executablePath: exe,
            accountID: "T9ACCOUNT",
            otp: "12345678"
        )
        try expect(args == [
            "--bottle", "maplestory",
            "--wait-children",
            "--enable-alt-loader", "macdrv",
            "--workdir", "/Games/Maple Story",
            exe,
            "tw.login.maplestory.beanfun.com",
            "8484",
            "BeanFun",
            "T9ACCOUNT",
            "12345678",
        ], "wine argv mismatch")

        let wineURL = MapleStoryWineLauncher.wineExecutableURL()
        try expect(
            wineURL.path.hasSuffix("/MapleStory Launcher/wine"),
            "wine path suffix"
        )
        try expect(
            wineURL.path.contains("SharedSupport/maplestoryna"),
            "wine under CX_ROOT"
        )

        let env = MapleStoryWineLauncher.processEnvironment()
        try expect(env["CX_ROOT"] == MapleStoryWineLauncher.cxRoot, "CX_ROOT")
        try expect(env["LANG"] == "zh_TW.UTF-8", "LANG")
        try expect(env["LC_ALL"] == "zh_TW.UTF-8", "LC_ALL")
        try expect(env["LC_CTYPE"] == "zh_TW.UTF-8", "LC_CTYPE")
        let path = try require(env["PATH"], "PATH")
        try expect(path.hasPrefix(MapleStoryWineLauncher.cxRoot + "/MapleStory Launcher:"), "PATH prefix")
    }

    private static func testQuarantineStatusWithoutAttribute() throws {
        let status = AppModel.quarantineStatus(forExtendedAttributes: [
            "com.apple.metadata:kMDItemWhereFroms",
            "com.apple.lastuseddate#PS",
        ])
        try expect(status == .notQuarantined, "missing quarantine attribute should be not quarantined")
    }

    private static func testQuarantineStatusWithAttribute() throws {
        let status = AppModel.quarantineStatus(forExtendedAttributes: [
            "com.apple.quarantine",
            "com.apple.metadata:kMDItemWhereFroms",
        ])
        try expect(status == .quarantined, "quarantine attribute should be detected")
    }

    private static func testQuarantineRemovalErrorDescription() throws {
        let message = AppModel.quarantineRemovalErrorDescription(
            path: "/Games/Maple Story/MapleStory.exe",
            underlying: "Operation not permitted"
        )
        try expect(
            message == "無法解除檔案的 macOS quarantine，請檢查檔案權限後再試一次：/Games/Maple Story/MapleStory.exe\nOperation not permitted",
            "quarantine removal error copy mismatch"
        )
    }

    private static func testClassicOpenArguments() throws {
        let args = NexonPlugURLParser.classicOpenArguments(
            executablePath: "/Games/Classic/Maplestory_Classic.exe",
            passargTokens: ["4554314", "sessabc", "2373", "944"]
        )
        try expect(args == [
            "-n",
            "/Games/Classic/Maplestory_Classic.exe",
            "--args",
            "4554314",
            "sessabc",
            "2373",
            "944",
        ], "classic open argv")

        let emptyArgs = NexonPlugURLParser.classicOpenArguments(
            executablePath: "/Games/Classic/Maplestory_Classic.exe",
            passargTokens: []
        )
        try expect(emptyArgs == [
            "-n",
            "/Games/Classic/Maplestory_Classic.exe",
        ], "classic open argv empty passarg")
    }

    private static func testClassicOpenArgumentsPreferCyder() throws {
        let args = NexonPlugURLParser.classicOpenArguments(
            executablePath: "/Games/Classic/Maplestory_Classic.exe",
            passargTokens: ["4554314", "sessabc", "2373", "944"],
            launcher: .cyder
        )
        try expect(args == [
            "-n",
            "-b",
            "local.cyder.app",
            "/Games/Classic/Maplestory_Classic.exe",
            "--args",
            "4554314",
            "sessabc",
            "2373",
            "944",
        ], "classic open argv with Cyder -b")
    }

    private static func testCyderInstallationDetectsPath() throws {
        var lookedUp: String?
        let installed = CyderInstallation.isOfficialCyderInstalled { id in
            lookedUp = id
            return "/Applications/Cyder.app"
        }
        try expect(lookedUp == OpenLauncher.cyderBundleIdentifier, "lookup must use official Cyder id")
        try expect(installed == true, "non-empty resolve path should count as installed")
    }

    private static func testCyderInstallationMissingPath() throws {
        try expect(
            CyderInstallation.isOfficialCyderInstalled { _ in nil } == false,
            "nil resolve should be not installed"
        )
        try expect(
            CyderInstallation.isOfficialCyderInstalled { _ in "" } == false,
            "empty resolve should be not installed"
        )
    }

    private static func testNxdlProgressParser() throws {
        let raw = "\u{001B}[32m[=========>          ]\u{001B}[0m  1.2 GiB/ 5.6 GiB (  3.4 MiB/s) Base.wz"
        let formatted = try require(
            NxdlProgressParser.formatProgressLine(raw),
            "progress line"
        )
        try expect(formatted.contains("1.2 GiB"), "downloaded bytes")
        try expect(formatted.contains("5.6 GiB"), "total bytes")
        try expect(formatted.contains("3.4 MiB/s"), "speed")
        try expect(formatted.contains("Base.wz"), "file name")

        let overallRaw =
            "⠙ [00:00:14] [=============>--------------------------] 950.77 MiB/2.76 GiB (65.06 MiB/s, ETA 29s)"
        let overall = try require(NxdlProgressParser.parseOverallProgress(overallRaw), "overall progress")
        try expect(overall.downloadedText == "950.77 MiB", "overall downloaded")
        try expect(overall.totalText == "2.76 GiB", "overall total")
        try expect(overall.speedText == "65.06 MiB/s", "overall speed")
        try expect(overall.etaText == "ETA 29s", "overall eta")
        try expect(overall.remainingTimeText == "29 秒", "overall remaining time")
        try expect(overall.elapsedText == "00:00:14", "overall elapsed")

        let expectedFraction = 950.77 / (2.76 * 1024.0)
        try expect(abs(overall.fraction - expectedFraction) < 0.000_001, "overall fraction from sizes")
        try expect(
            abs(
                NxdlProgressParser.fraction(
                    downloadedText: "950.77 MiB",
                    totalText: "2.76 GiB",
                    barFallback: "[====>----]"
                ) - expectedFraction
            ) < 0.000_001,
            "fraction helper from sizes"
        )
        try expect(
            NxdlProgressParser.parseByteCount("2.76 GiB") == 2.76 * 1024 * 1024 * 1024,
            "parse GiB"
        )
        try expect(
            NxdlProgressParser.remainingTimeText(fromETA: "ETA 1m 5s") == "1 分 5 秒",
            "remaining time minutes and seconds"
        )
        try expect(
            NxdlProgressParser.remainingTimeText(fromETA: "ETA 2h") == "2 小時",
            "remaining time hours"
        )
        try expect(
            NxdlProgressParser.remainingTimeText(fromETA: "ETA unknown") == "unknown",
            "remaining time falls back to raw text"
        )

        let fileRaw =
            #"  [===>---------------------]  84.00 MiB/586.71 MiB ( 6.88 MiB/s) Maplestory_Classic_Data\StreamingAssets\aa\w\spritesheet.bundle"#
        let file = try require(NxdlProgressParser.parseFileProgress(fileRaw), "file progress")
        try expect(file.displayName == "spritesheet.bundle", "file display name")
        try expect(file.downloadedText == "84.00 MiB", "file downloaded")
        try expect(file.speedText == "6.88 MiB/s", "file speed")

        let tracker = NxdlProgressTracker()
        _ = NxdlProgressParser.ingestLine(overallRaw, into: tracker)
        _ = NxdlProgressParser.ingestLine(fileRaw, into: tracker)
        try expect(tracker.state.overall != nil, "tracker overall")
        try expect(tracker.state.currentFileName == "spritesheet.bundle", "tracker current file")

        var oscBuffer = "progress\u{001B}]9;4;4;42\u{001B}\\more"
        let oscUpdates = NxdlProgressParser.consumeOSC94(from: &oscBuffer)
        try expect(oscUpdates.count == 1, "osc count")
        try expect(oscUpdates[0].state == 4, "osc state")
        try expect(oscUpdates[0].percent == 42, "osc percent")
        try expect(oscBuffer == "progressmore", "osc stripped from buffer")

        let plain = NxdlProgressParser.stripANSI("\u{001B}[1mhello\u{001B}[0m\u{001B}]9;4;4;7\u{0007}")
        try expect(plain == "hello", "ansi+osc strip")

        // A per-file line must never be mistaken for the aggregate bar, even when
        // a redraw glues it in front of the overall line.
        try expect(NxdlProgressParser.parseOverallProgress(fileRaw) == nil, "file line is not overall")
        let gluedRaw = "  [===>------] 84.00 MiB/586.71 MiB ( 6.88 MiB/s) a.bundle" + overallRaw
        let glued = try require(NxdlProgressParser.parseOverallProgress(gluedRaw), "glued overall")
        try expect(glued.totalText == "2.76 GiB", "glued overall keeps grand total")
    }

    private static func testNxdlVerifiedFileNameParser() throws {
        let name = try require(
            NxdlProgressParser.parseVerifiedFileName(
                "Data/Base/Base.wz already present and verified (skipping download)."
            ),
            "verified path"
        )
        try expect(name == "Data/Base/Base.wz", "verified basename path")

        try expect(
            NxdlProgressParser.parseVerifiedFileName("下載中：1 / 2") == nil,
            "non-verified line"
        )

        let tracker = NxdlProgressTracker()
        tracker.setDestinationURL(URL(fileURLWithPath: "/Games/MapleStory"))
        _ = NxdlProgressParser.ingestLine(
            "⠙ [00:00:01] [===>----] 1.0 GiB/10.0 GiB (2.5 GiB/s, ETA 4s)",
            into: tracker
        )
        _ = NxdlProgressParser.ingestLine(
            "Data/Base/Base.wz already present and verified (skipping download).",
            into: tracker
        )
        try expect(
            tracker.state.currentFileNamesText == "Base.wz"
                || tracker.state.currentFileNamesText?.contains("Base.wz") == true,
            "verified line publishes file name"
        )
    }

    private static func testNxdlOutputStreamParser() throws {
        // A PTY emits CRLF; Swift stores "\r\n" as one Character, so splitting on
        // "\n" or "\r" alone would merge every rendered line into one segment.
        let frame = "⠙ [00:00:14] [====>-----] 950.77 MiB/2.76 GiB (65.06 MiB/s, ETA 29s)\r\n"
            + #"  [==>-------] 84.00 MiB/586.71 MiB ( 6.88 MiB/s) Maplestory_Classic_Data\StreamingAssets\spritesheet.bundle"#
            + "\r\n"

        let parser = NxdlOutputStreamParser()
        _ = parser.ingest(frame)
        let overall = try require(parser.state.overall, "stream overall")
        try expect(overall.totalText == "2.76 GiB", "stream overall total")
        try expect(overall.downloadedText == "950.77 MiB", "stream overall downloaded")
        try expect(parser.state.currentFileName == "spritesheet.bundle", "stream current file")

        // Chunk boundaries must not corrupt parsing.
        let split = NxdlOutputStreamParser()
        let midpoint = frame.index(frame.startIndex, offsetBy: 40)
        _ = split.ingest(String(frame[..<midpoint]))
        _ = split.ingest(String(frame[midpoint...]))
        try expect(split.state.overall?.totalText == "2.76 GiB", "split chunk overall total")
        try expect(split.state.currentFileName == "spritesheet.bundle", "split chunk current file")

        // Parallel workers render one bar each per frame; all of them belong to
        // the aggregate bar that opens the frame.
        func renderFrame(files: [String]) -> String {
            var text = "⠙ [00:00:14] [====>-----] 950.77 MiB/2.76 GiB (65.06 MiB/s, ETA 29s)\r\n"
            for name in files {
                text += "  [==>-------] 84.00 MiB/586.71 MiB ( 6.88 MiB/s) Data\\\(name)\r\n"
            }
            return text
        }

        let parallel = NxdlOutputStreamParser()
        _ = parallel.ingest(renderFrame(files: ["a.bundle", "b.bundle", "c.bundle"]))
        try expect(
            parallel.state.currentFileNamesText == "a.bundle, b.bundle, c.bundle",
            "parallel files joined"
        )

        // A frame with fewer files only replaces the list once the frame ends,
        // which is signalled by the next aggregate line.
        _ = parallel.ingest(renderFrame(files: ["d.bundle"]))
        try expect(
            parallel.state.currentFileNamesText == "a.bundle, b.bundle, c.bundle",
            "shorter frame waits for frame end"
        )
        _ = parallel.ingest(renderFrame(files: ["d.bundle"]))
        try expect(parallel.state.currentFileNamesText == "d.bundle", "shorter frame committed")
    }

    private static func testOpenLauncherArguments() throws {
        let mapleStoryArgs = GameDefinition.mapleStory.openArguments(
            executablePath: "/Games/MapleStory.exe",
            accountID: "T9ACCOUNT",
            otp: "12345678",
            launcher: .cyderMapleStoryOEM
        )
        try expect(mapleStoryArgs == [
            "-n",
            "-b",
            "local.cyder.maplestory-oem25",
            "/Games/MapleStory.exe",
            "--args",
            "tw.login.maplestory.beanfun.com",
            "8484",
            "BeanFun",
            "T9ACCOUNT",
            "12345678",
        ], "MapleStory Cyder OEM argv")

        let cyderArgs = GameDefinition.mapleStoryClassic.openArguments(
            executablePath: "/Games/Maplestory_Classic.exe",
            accountID: "id",
            otp: "otp",
            launcher: .cyder
        )
        try expect(cyderArgs == [
            "-n",
            "-b",
            "local.cyder.app",
            "/Games/Maplestory_Classic.exe",
        ], "Classic Cyder argv")
    }

    private static func testWindowsPathFilenameNormalizer() throws {
        let parts = try require(
            WindowsPathFilenameNormalizer.relativeComponents(
                from: #"Maplestory_Classic_Data\Plugins\x86_64\VuplexWebViewChromium\locales\af.pak"#
            ),
            "backslash basename"
        )
        try expect(parts == [
            "Maplestory_Classic_Data",
            "Plugins",
            "x86_64",
            "VuplexWebViewChromium",
            "locales",
            "af.pak",
        ], "components")

        try expect(
            WindowsPathFilenameNormalizer.relativeComponents(from: "af.pak") == nil,
            "plain name needs no rewrite"
        )
        try expect(
            WindowsPathFilenameNormalizer.relativeComponents(from: #"trailing\"#) == nil,
            "single component after split is invalid"
        )
    }

    private static func testNormalizeWindowsPathFilenamesOnDisk() throws {
        let root = FileManager.default.temporaryDirectory
            .appendingPathComponent("beanfunotp-nxdl-path-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: root) }

        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        let malformed = root.appendingPathComponent(
            #"Maplestory_Classic_Data\Plugins\x86_64\VuplexWebViewChromium\locales\af.pak"#
        )
        try Data("pak".utf8).write(to: malformed)

        let downloader = NxdlDownloader()
        let restored = try downloader.normalizeWindowsPathFilenames(in: root)
        try expect(restored == 1, "one file restored")

        let expected = root
            .appendingPathComponent("Maplestory_Classic_Data", isDirectory: true)
            .appendingPathComponent("Plugins", isDirectory: true)
            .appendingPathComponent("x86_64", isDirectory: true)
            .appendingPathComponent("VuplexWebViewChromium", isDirectory: true)
            .appendingPathComponent("locales", isDirectory: true)
            .appendingPathComponent("af.pak")
        try expect(FileManager.default.fileExists(atPath: expected.path), "normalized path exists")
        try expect(!FileManager.default.fileExists(atPath: malformed.path), "malformed name removed")
        let contents = try String(contentsOf: expected, encoding: .utf8)
        try expect(contents == "pak", "file contents preserved")
    }

    private static func testNxdlBinaryIntegrity() throws {
        // Empty SHA-256 (known vector).
        try expect(
            NxdlBinaryIntegrity.sha256Hex(of: Data())
                == "e3b0c44298fc1c149afbf4c8996fb92427ae41e4649b934ca495991b7852b855",
            "empty sha256"
        )
        try expect(
            NxdlBinaryIntegrity.sha256Hex(of: Data("abc".utf8))
                == "ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad",
            "abc sha256"
        )
        try expect(
            NxdlDownloader.binarySHA256Hex == NxdlBinaryIntegrity.expectedSHA256Hex,
            "downloader pin matches integrity constant"
        )
        try expect(
            NxdlBinaryIntegrity.expectedSHA256Hex.count == 64,
            "sha256 hex length"
        )

        let root = FileManager.default.temporaryDirectory
            .appendingPathComponent("beanfunotp-nxdl-hash-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: root) }
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        let fileURL = root.appendingPathComponent("sample.bin")
        try Data("abc".utf8).write(to: fileURL)
        let fileHash = try NxdlBinaryIntegrity.sha256Hex(ofFileAt: fileURL.path)
        try expect(
            fileHash == "ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad",
            "file sha256"
        )

        do {
            try NxdlBinaryIntegrity.verifyFile(at: fileURL.path)
            throw TestFailure(message: "verify should reject non-nxdl payload")
        } catch let error as NxdlDownloaderError {
            guard case .binaryChecksumMismatch = error else {
                throw TestFailure(message: "expected checksum mismatch")
            }
        }
    }

    private static func testCmsdlBinaryPin() throws {
        try expect(
            GameClientToolConfig.cmsdlMapleStory.releaseTag == "v0.3.2",
            "cmsdl tag"
        )
        try expect(
            GameClientToolConfig.cmsdlMapleStory.sha256Hex
                == "adc39013aebb63c804d65284555f844bd57df8cc7beeac13609098a81d4e91ed",
            "cmsdl sha"
        )
        try expect(
            GameClientToolConfig.cmsdlMapleStory.gameAlias == "tms",
            "cmsdl alias"
        )
        try expect(
            GameClientToolConfig.cmsdlMapleStory.primaryExecutableName == "MapleStory.exe",
            "cmsdl exe"
        )
    }

    private static func testNxdlFailureMessage() throws {
        let preferred = NxdlFailureMessage.preferred(
            from: [
                "950.77 MiB/2.76 GiB",
                "Error: disk full while writing spritesheet.bundle",
                "nxdl: aborting",
            ],
            lastProgressLine: "950.77 MiB/2.76 GiB"
        )
        try expect(preferred == "nxdl: aborting", "prefer last error-like line")

        let progressOnly = NxdlFailureMessage.preferred(
            from: ["Manifest loaded: ok"],
            lastProgressLine: "100 MiB/2 GiB"
        )
        try expect(progressOnly == "100 MiB/2 GiB", "fall back to last progress")

        try expect(NxdlFailureMessage.isErrorLike("Error: boom"), "Error: prefix")
        try expect(NxdlFailureMessage.isErrorLike("nxdl: nope"), "nxdl: prefix")
        try expect(!NxdlFailureMessage.isErrorLike("950.77 MiB/2.76 GiB"), "progress is not error")
    }

    private static func testDiskSpaceGate() throws {
        let gib: UInt64 = 1_024 * 1_024 * 1_024

        try expect(
            DiskSpaceGate.evaluate(totalBytes: 10 * gib, freeBytes: 12 * gib).verdict == .ok,
            "small plenty → ok"
        )
        try expect(
            DiskSpaceGate.evaluate(totalBytes: 10 * gib, freeBytes: 11 * gib).verdict == .ok,
            "small at +1GiB still ≥ 1.05 → ok"
        )
        try expect(
            DiskSpaceGate.evaluate(totalBytes: 10 * gib, freeBytes: UInt64(10.7 * Double(gib))).verdict == .blocked,
            "small between 1.05 and +1GiB → blocked"
        )

        let largeTotal: UInt64 = 50 * gib
        try expect(
            DiskSpaceGate.evaluate(totalBytes: largeTotal, freeBytes: 53 * gib).verdict == .ok,
            "large comfortable → ok"
        )
        let warn = DiskSpaceGate.evaluate(totalBytes: largeTotal, freeBytes: 52 * gib)
        try expect(warn.verdict == .warn, "large mid band → warn")
        try expect(warn.minimumBytes == largeTotal + gib, "minimum = total + 1GiB")
        try expect(
            DiskSpaceGate.evaluate(totalBytes: largeTotal, freeBytes: 50 * gib + gib / 2).verdict == .blocked,
            "large below minimum → blocked"
        )
    }

    private static func testClientCheckJSONParser() throws {
        let cmsdl = #"{"region":"tms","build":0,"version":"V280","files":10,"total_size":13245678901}"#
        let cmsdlTotal = try ClientCheckJSONParser.totalSizeBytes(fromJSONText: cmsdl)
        try expect(cmsdlTotal == 13_245_678_901, "cmsdl total")

        let nxdl = #"{"appid":"2982@2141","game_name":"x","files_to_download":168,"total_size":2962637533}"#
        let nxdlTotal = try ClientCheckJSONParser.totalSizeBytes(fromJSONText: nxdl)
        try expect(nxdlTotal == 2_962_637_533, "nxdl total")

        do {
            _ = try ClientCheckJSONParser.totalSizeBytes(fromJSONText: #"{"files":1}"#)
            throw TestFailure(message: "missing total_size should throw")
        } catch is ClientCheckError {
            // ok
        } catch let error as TestFailure {
            throw error
        } catch {
            throw TestFailure(message: "unexpected error \(error)")
        }
    }

    private static func testIncrementalSizeCalculator() throws {
        let tmpDir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: tmpDir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: tmpDir) }

        let file1 = tmpDir.appendingPathComponent("file1.txt")
        let subDir = tmpDir.appendingPathComponent("sub")
        try FileManager.default.createDirectory(at: subDir, withIntermediateDirectories: true)
        let file2 = subDir.appendingPathComponent("file2.txt")

        try Data("hello world".utf8).write(to: file1)
        try Data("12345".utf8).write(to: file2)

        let manifest = ["file1.txt", "sub\\file2.txt"]
        let totalManifestBytes: UInt64 = 16

        let required = IncrementalSizeCalculator.calculateRequiredDownloadBytes(
            manifestFiles: manifest,
            totalManifestBytes: totalManifestBytes,
            destination: tmpDir
        )
        try expect(required == 0, "all files exist -> 0 required bytes")

        let missingManifest = ["file1.txt", "sub\\file2.txt", "missing.txt"]
        let reqMissing = IncrementalSizeCalculator.calculateRequiredDownloadBytes(
            manifestFiles: missingManifest,
            totalManifestBytes: 100,
            destination: tmpDir
        )
        try expect(reqMissing == 84, "missing file -> 100 - 16 = 84 required bytes")
    }

    private static func testNxdlManifestParser() throws {
        let sampleCmsdl = """
        cmsdl 0.2.5: checking for updates from region 'TMS'.
          product:    新楓之谷
          version:    V281
          files:      2
          total size: 66.19 GB (71,075,714,473 bytes)

        2 file(s):
          BlackCipher/BlackCall64.aes
          Data/Base/Base.wz
        """
        let cmsdlBytes = NxdlManifestParser.extractTotalBytes(from: sampleCmsdl)
        try expect(cmsdlBytes == 71_075_714_473, "parsed cmsdl total bytes")

        let cmsdlPaths = NxdlManifestParser.parseFilePaths(from: sampleCmsdl, config: .cmsdlMapleStory)
        try expect(cmsdlPaths == ["BlackCipher/BlackCall64.aes", "Data/Base/Base.wz"], "parsed cmsdl file paths")

        let sampleNxdl = """
        nxdl v0.1.2-prerelease2
          total size:          2.84 GiB (3,047,501,776 bytes)

        PATH                                                                     CHUNKS         SIZE
        ---------------------------------------------------------------------- -------- ------------
        D3D12\\D3D12Core.dll                                                           2      4.5 MiB
        GameAssembly.dll                                                             30    116.6 MiB
        """
        let nxdlBytes = NxdlManifestParser.extractTotalBytes(from: sampleNxdl)
        try expect(nxdlBytes == 3_047_501_776, "parsed nxdl total bytes")

        let nxdlPaths = NxdlManifestParser.parseFilePaths(from: sampleNxdl, config: .nxdlClassic)
        try expect(nxdlPaths == ["D3D12\\D3D12Core.dll", "GameAssembly.dll"], "parsed nxdl file paths")
    }

    private static func testSessionExpiredDetection() throws {
        let expiredError = BeanfunError.expired(BeanfunError.defaultExpiredMessage)
        try expect(expiredError.isSessionExpired, "expired error should be session expired")
        try expect(expiredError.localizedDescription == "登入階段已過期，請重新取得 QR Code 並掃描登入", "expired error message")

        let parseError = BeanfunError.parse("找不到 LongPolling key，登入可能已過期")
        try expect(parseError.isSessionExpired, "parse error with login phrase should be session expired")

        let rejectedError = BeanfunError.rejected("0;登入逾時")
        try expect(rejectedError.isSessionExpired, "rejected error with 登入逾時 should be session expired")

        let networkError = BeanfunError.network("連線逾時")
        try expect(!networkError.isSessionExpired, "network timeout is not session expiration")
    }

    private static func testClientUpdateUIHelpers() throws {
        try expect(
            ClientUpdateUI.forceUpdateButtonTitle(gameID: GameDefinition.mapleStory.id) == "檢查並修復檔案",
            "maple force title"
        )
        try expect(
            ClientUpdateUI.forceUpdateButtonTitle(gameID: GameDefinition.mapleStoryClassic.id) == "完整下載",
            "classic force title"
        )
        try expect(ClientUpdateUI.showsCheckButton(.none), "none → check")
        try expect(!ClientUpdateUI.showsCheckButton(.upToDate), "upToDate → no check")
        try expect(!ClientUpdateUI.showsCheckButton(.checking), "checking → no check")
        try expect(!ClientUpdateUI.showsPrimaryUpdateButton(.checking), "checking → no primary")
        try expect(!ClientUpdateUI.showsForceUpdateButton(.checking), "checking → no force")
        try expect(ClientUpdateUI.showsForceUpdateButton(.upToDate), "upToDate → force")
        try expect(ClientUpdateUI.showsForceUpdateButton(.maintenanceOrError("x")), "error → force")
        try expect(!ClientUpdateUI.showsForceUpdateButton(.updateAvailable), "available → no force")
        try expect(ClientUpdateUI.showsPrimaryUpdateButton(.updateAvailable), "available → update")
        try expect(!ClientUpdateUI.showsPrimaryUpdateButton(.upToDate), "upToDate → no primary update")
        try expect(ClientUpdateUI.statusCaption(.upToDate) == "版本檢查完成", "upToDate caption")
        try expect(ClientUpdateUI.statusCaption(.updateAvailable) == "發現可用更新", "available caption")
        try expect(ClientUpdateUI.statusCaption(.checking) == nil, "checking has no caption")
        try expect(ClientUpdateUI.statusCaption(.none) == nil, "none has no caption")
        if let msg = ClientUpdateUI.statusCaption(.maintenanceOrError("無法檢查更新")) {
            try expect(msg == "無法檢查更新", "error caption passthrough")
        } else {
            throw TestFailure(message: "expected error caption")
        }
    }

    private static func testNexonPlugHandlerStatus() throws {
        try expect(
            !NexonPlugHandlerStatus.isBound(currentHandlerBundleID: nil, selfBundleID: "local.ogom.beanfunotp"),
            "nil handler → unbound"
        )
        try expect(
            !NexonPlugHandlerStatus.isBound(
                currentHandlerBundleID: "com.nexon.plug",
                selfBundleID: "local.ogom.beanfunotp"
            ),
            "other handler → unbound"
        )
        try expect(
            !NexonPlugHandlerStatus.isBound(
                currentHandlerBundleID: "local.ogom.beanfunotp.legacy",
                selfBundleID: "local.ogom.beanfunotp"
            ),
            "Legacy handler is not Modern bound"
        )
        try expect(
            NexonPlugHandlerStatus.isBound(
                currentHandlerBundleID: "local.ogom.beanfunotp",
                selfBundleID: "local.ogom.beanfunotp"
            ),
            "same Bundle ID → bound"
        )
        try expect(
            NexonPlugHandlerStatus.isBound(
                currentHandlerBundleID: "local.ogom.beanfunotp.legacy",
                selfBundleID: "local.ogom.beanfunotp.legacy"
            ),
            "Legacy same Bundle ID → bound"
        )
    }

    private static func testNexonPlugLinkCheck() throws {
        let id = "local.ogom.beanfunotp"
        let me = URL(fileURLWithPath: "/Applications/CitrusGate.app")
        let old = URL(fileURLWithPath: "/Applications/Beanfun OTP.app")
        func eval(_ handlerID: String?, _ handler: URL?, name: String? = nil, selfURL: URL = me,
                  readOnly: Bool = false, copies: [URL] = []) -> NexonPlugLinkCheck {
            NexonPlugLinkCheck.evaluate(handlerBundleID: handlerID, handlerURL: handler, handlerName: name,
                                        selfBundleID: id, selfURL: selfURL, selfOnReadOnlyVolume: readOnly,
                                        sameIDCopies: copies)
        }
        try expect(eval(nil, nil).state == .unregistered, "no handler → unregistered")
        try expect(eval(id, me, copies: [me]) == NexonPlugLinkCheck(state: .linked, otherCopies: []),
                   "this copy handles links, self excluded from copies")
        try expect(eval(id, old, copies: [me, old]).state == .otherCopy(old),
                   "same bundle ID but old copy → otherCopy (bundle-ID check alone would pass)")
        try expect(eval("local.ogom.beanfunotp.legacy", URL(fileURLWithPath: "/Applications/CitrusGate Legacy.app"),
                        name: "CitrusGate Legacy").state == .otherApp(name: "CitrusGate Legacy"),
                   "Legacy holding the link → otherApp with its name")
        let linkedWithOld = eval(id, me, copies: [me, old])
        try expect(linkedWithOld.isLinked && linkedWithOld.otherCopies == [old] && linkedWithOld.needsAttention,
                   "linked but a duplicate exists → still flagged")
        try expect(eval(id, me, copies: [me, URL(fileURLWithPath: "/Users/x/.Trash/Beanfun OTP.app")]).otherCopies.isEmpty,
                   "copies in the Trash are ignored")
        try expect(eval(id, me, copies: [old, old]).otherCopies == [old], "duplicate copy URLs collapse")
        let translocated = URL(fileURLWithPath: "/private/var/folders/xy/T/AppTranslocation/ABC/d/CitrusGate.app")
        try expect(eval(id, translocated, selfURL: translocated).state == .temporaryLocation,
                   "translocated copy must not be treated as linked")
        try expect(eval(id, me, readOnly: true).state == .temporaryLocation, "read-only disk image → temporaryLocation")
        try expect(NexonPlugLinkCopy.fixTitle(eval(id, old)) == "改由這個 CitrusGate 處理", "otherCopy fix label")
        try expect(NexonPlugLinkCopy.fixTitle(eval(id, me, readOnly: true)) == nil, "no bind button from a temporary location")
        try expect(NexonPlugLinkCopy.copiesToReveal(eval(id, old, copies: [old])) == [old], "stray handler revealed once")
    }

    private static func testWebStartOTPQueryMatchesWPFOrder() throws {
        let url = try BeanfunWebStartOTP.makeURL(
            host: "tw.beanfun.com",
            sn: "aaaaaaaa-bbbb-cccc-dddd-eeeeeeeeeeee",
            webToken: "WEBTOKEN",
            secretCode: "SECRET",
            ppppp: "1F552AEAFF976018F942B13690C990F60ED01510DDF89165F1658CCE7BC21DBA",
            serviceCode: "610074",
            serviceRegion: "T9",
            serviceAccount: "T9ACCOUNT",
            createTime: "2010-01-01 12:00:00",
            d: "1750000000000"
        )
        try expect(
            url.absoluteString == "https://tw.beanfun.com/beanfun_block/generic_handlers/get_webstart_otp.ashx?SN=aaaaaaaa-bbbb-cccc-dddd-eeeeeeeeeeee&WebToken=WEBTOKEN&SecretCode=SECRET&ppppp=1F552AEAFF976018F942B13690C990F60ED01510DDF89165F1658CCE7BC21DBA&ServiceCode=610074&ServiceRegion=T9&ServiceAccount=T9ACCOUNT&CreateTime=2010-01-01%2012:00:00&d=1750000000000",
            "OTP query must keep WPF parameter order and encode CreateTime space as %20, got \(url.absoluteString)"
        )

        let plusURL = try BeanfunWebStartOTP.makeURL(
            host: "tw.beanfun.com",
            sn: "lpk",
            webToken: "WEB+TOKEN",
            secretCode: "SEC",
            ppppp: "PP",
            serviceCode: "610074",
            serviceRegion: "T9",
            serviceAccount: "SID",
            createTime: "2024-01-15 12:34:56",
            d: "1"
        )
        try expect(
            plusURL.absoluteString.contains("CreateTime=2024-01-15%2012:34:56"),
            "CreateTime space must be %20, got \(plusURL.absoluteString)"
        )
        try expect(
            !plusURL.absoluteString.contains("CreateTime=2024-01-15+12:34:56"),
            "CreateTime must not use + for space, got \(plusURL.absoluteString)"
        )
        try expect(
            plusURL.absoluteString.contains("?SN=lpk&WebToken="),
            "query must start with SN then WebToken, got \(plusURL.absoluteString)"
        )
    }

    private static func testWebStartOTPCacheBusterIsInt32() throws {
        let unixMillis = 1_786_937_969_703
        let date = Date(timeIntervalSince1970: TimeInterval(unixMillis) / 1000)
        let d = BeanfunWebStartOTP.cacheBuster(at: date)
        let expected = String(Int32(truncatingIfNeeded: unixMillis))
        try expect(d == expected, "d must wrap like Environment.TickCount, expected \(expected) got \(d)")
        try expect(d != String(unixMillis), "d must not be 13-digit unix millis")
        try expect((Int32(d) != nil), "d must parse as Int32, got \(d)")
    }

    private static func testWebStartOTPExtractsPPPPPFromPage() throws {
        let fallback = "1F552AEAFF976018F942B13690C990F60ED01510DDF89165F1658CCE7BC21DBA"
        let pagePPPPP = "AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA"
        let page = """
        var url = "get_webstart_otp.ashx?SN=" + key + "&ppppp=\(pagePPPPP)&ServiceCode=610074";
        """
        try expect(
            BeanfunWebStartOTP.ppppp(from: page, fallback: fallback) == pagePPPPP,
            "should prefer ppppp embedded in step2 HTML"
        )
        try expect(
            BeanfunWebStartOTP.ppppp(from: "<html></html>", fallback: fallback) == fallback,
            "should keep hardcoded fallback when page has no ppppp"
        )
        let hints = BeanfunWebStartOTP.pageHints(from: #"<script src="/js/game.js"></script><a href="foo.ashx?x=1">"#)
        try expect(hints.contains { $0.hasPrefix("HTML ") }, "should log HTML size, got \(hints)")
        try expect(hints.contains("script /js/game.js"), "should list script src, got \(hints)")
        try expect(hints.contains { $0.contains("foo.ashx") }, "should list ashx, got \(hints)")
        try expect(hints.contains("沒有 get_webstart_otp"), "should note missing OTP endpoint")
        try expect(hints.contains("沒有 GGM.LaunchGame"), "should note missing GGM launch")

        let ggmPage = """
        <script src="/beanfun_block/game_zone/scripts/ggm.js?0817"></script>
        <script>
        GGM.LaunchGame({region:'T9', sn:'610074', webToken:'34b9d2e5f1874440aa3a4fa5461b8108', secretCode:'aabb', data:'ServiceCode=610074&&&&CreateTime=2026-07-17 18:15:20'});
        </script>
        """
        let ggmHints = BeanfunWebStartOTP.pageHints(from: ggmPage)
        try expect(ggmHints.contains("含 GGM.LaunchGame"), "should detect GGM.LaunchGame, got \(ggmHints)")
        try expect(ggmHints.contains { $0.contains("片段") && $0.contains("LaunchGame") }, "should include LaunchGame snippet, got \(ggmHints)")
        try expect(!ggmHints.contains { $0.contains("34b9d2e5f1874440aa3a4fa5461b8108") }, "must redact webToken hex, got \(ggmHints)")

        let dataPage = """
        var MyAccountData = { ServiceCode: "610074" };
        var m_objData = { region: MyAccountData.ServiceRegion, sn: MyAccountData.ServiceCode, data: "x" };
        var supportService = "610074";
        function StartGame() { LaunchGame(); }
        """
        let dataHints = BeanfunWebStartOTP.pageHints(from: dataPage)
        try expect(dataHints.contains { $0.contains("MyAccountData 欄位") && $0.contains("ServiceRegion") }, "should list MyAccountData fields, got \(dataHints)")
        try expect(dataHints.contains { $0.contains("m_objData 欄位") && $0.contains("region") }, "should list m_objData fields, got \(dataHints)")
        try expect(dataHints.contains { $0.contains("片段") && $0.contains("m_objData") }, "should include m_objData snippet, got \(dataHints)")

        let jsonPage = """
        var supportService = ['610074'];
        var m_objData = { "region": "TW;Production", "sn": "aaaaaaaa-bbbb-cccc-dddd-eeeeeeeeeeee", "data": "ABCDEF0123456789ABCDEF0123456789FF" };
        """
        let launch = BeanfunWebStartOTP.launchObject(from: jsonPage)
        try expect(launch?.region == "TW;Production", "should parse GGM region, got \(String(describing: launch))")
        try expect(launch?.sn == "aaaaaaaa-bbbb-cccc-dddd-eeeeeeeeeeee", "should parse GGM sn")
        try expect(launch?.data.count == 34, "should parse GGM data, got \(launch?.data.count ?? -1)")

        // m_objData on the legacy (non-MapleStory) game_start_step2.aspx pages also embeds the
        // SecretCode/WebToken already paired with this session; launchObject must surface them
        // so callers don't have to fetch a mismatched SecretCode from a different host.
        // Use deterministic placeholders only — never commit live Beanfun session values.
        let mabinogiPage = """
        var supportService = ['600309'];
        var m_objData = { "region": "TW;Production", "sn": "bbbbbbbb-cccc-dddd-eeee-ffffffffffff", "webToken": "WEBTOKEN000000000000000000000001", "secretCode": "SECRETCODE0000000000000000000001", "data": "ABCDEF0123456789ABCDEF0123456789FF" };
        """
        let mabinogiLaunch = BeanfunWebStartOTP.launchObject(from: mabinogiPage)
        try expect(
            mabinogiLaunch?.secretCode == "SECRETCODE0000000000000000000001",
            "should parse m_objData.secretCode, got \(String(describing: mabinogiLaunch?.secretCode))"
        )
        try expect(
            mabinogiLaunch?.webToken == "WEBTOKEN000000000000000000000001",
            "should parse m_objData.webToken, got \(String(describing: mabinogiLaunch?.webToken))"
        )

        let jsonHints = BeanfunWebStartOTP.pageHints(from: jsonPage)
        try expect(
            jsonHints.contains { $0.contains("m_objData region=TW;Production") && $0.contains("data=34 chars") },
            "should summarize m_objData data length, got \(jsonHints)"
        )
        try expect(
            !jsonHints.contains { $0.contains("ABCDEF0123456789ABCDEF0123456789FF") },
            "must not dump GGM data blob, got \(jsonHints)"
        )
        try expect(
            BeanfunWebStartOTP.ggmCommand(serviceCode: "610074", html: jsonPage) == "06006",
            "MapleStory should use SmartLaunch Cmd 06006"
        )
        try expect(
            BeanfunWebStartOTP.ggmCommand(serviceCode: "999999", html: jsonPage) == "06004",
            "unsupported service should use LaunchGame Cmd 06004"
        )
    }

    private static func testGGMLaunchTicketURI() throws {
        let ticket = GGMLaunchTicket(
            region: "TW;Production",
            sn: "aaaaaaaa-bbbb-cccc-dddd-eeeeeeeeeeee",
            command: "06006",
            data: "ABCDEF0123456789"
        )
        try expect(
            ticket.uri == "gamaniagames://Region=TW;Production&&&&SN=aaaaaaaa-bbbb-cccc-dddd-eeeeeeeeeeee&&&&Cmd=06006&&&&Data=ABCDEF0123456789",
            "GGM URI must keep semicolon and &&&&, got \(ticket.uri)"
        )
        try expect(!ticket.uri.contains("%3B"), "Region semicolon must not be percent-encoded")
        let command = ticket.cyderOpenCommand(webStartPath: "/tmp/GGMWebStart.exe")
        try expect(
            command.hasPrefix("open -n -b 'local.cyder.app' '/tmp/GGMWebStart.exe' --args '"),
            "Cyder command prefix mismatch, got \(command)"
        )
        try expect(command.hasSuffix("'"), "URI must be a single quoted argv")
        try expect(command.contains(ticket.uri), "Cyder command must embed the raw URI")
        let args = BeanfunWebStartOTP.openArguments(
            uri: ticket.uri,
            webStartPath: "/tmp/GGMWebStart.exe"
        )
        try expect(
            args == [
                "-n",
                "-b",
                "local.cyder.app",
                "/tmp/GGMWebStart.exe",
                "--args",
                ticket.uri,
            ],
            "GGM open argv must use official Cyder and a single URI, got \(args)"
        )
    }

    private static func testGGMLaunchTicketState() throws {
        let ticket = GGMLaunchTicket(
            region: "TW;Production",
            sn: "aaaaaaaa-bbbb-cccc-dddd-eeeeeeeeeeee",
            command: "06006",
            data: "ABCDEF"
        )
        var state = GGMLaunchTicketState.none
        try expect(state.ticket == nil, "empty state has no ticket")
        try expect(state.isUsable == false, "empty state is not usable")
        state = .usable(ticket)
        try expect(state.isUsable, "usable state can launch GGM")
        state.consume()
        try expect(state.isUsable == false, "consumed ticket must not launch GGM")
        try expect(state.ticket?.data == "ABCDEF", "consumed state keeps Data for display")
        state.consume()
        try expect(state.isUsable == false, "consume is idempotent")
    }

    private static func testGGMManifestValidationAndOrdering() throws {
        let fallback = GGMManifest.fallback()
        try expect(fallback.isValid, "fallback manifest must be valid")
        try expect(
            fallback.mapleStory.ggmWebStartDllSha256.count == 64,
            "fallback hash must be 64 chars"
        )

        let newer = GGMManifest(
            schemaVersion: 1,
            updatedAt: "2026-08-19T00:00:00Z",
            mapleStory: .init(
                ggmClientVersion: "1.5.0.3",
                ggmWebStartDllSha256: String(repeating: "a", count: 64)
            )
        )
        try expect(newer.isValid, "newer manifest must be valid")
        try expect(newer.isNewer(than: fallback), "newer manifest ordering")

        let invalid = GGMManifest(
            schemaVersion: 1,
            updatedAt: "oops",
            mapleStory: .init(
                ggmClientVersion: "",
                ggmWebStartDllSha256: "xyz"
            )
        )
        try expect(invalid.isValid == false, "invalid manifest should fail validation")
    }

    private static func testGGMManifestDecodesPublishedJSON() throws {
        let json = """
        {
          "schemaVersion": 1,
          "updatedAt": "2026-08-18T00:00:00Z",
          "maplestory": {
            "ggmClientVersion": "1.5.0.2",
            "ggmWebStartDllSha256": "dfd568a69d87abcd8f4a93d1a4481ebb57712d1d28ab0b6fc018fcf140101e06"
          }
        }
        """
        let manifest = try JSONDecoder().decode(GGMManifest.self, from: Data(json.utf8))
        try expect(manifest.isValid, "published JSON must decode as a valid manifest")
        try expect(
            manifest.mapleStory.ggmClientVersion == "1.5.0.2",
            "published JSON must read CV from maplestory"
        )
        try expect(
            manifest.mapleStory.ggmWebStartDllSha256
                == "dfd568a69d87abcd8f4a93d1a4481ebb57712d1d28ab0b6fc018fcf140101e06",
            "published JSON must read hash from maplestory"
        )
    }

    private static func testGGMManifestStoreRoundTrip() throws {
        let root = URL(fileURLWithPath: NSTemporaryDirectory())
            .appendingPathComponent(UUID().uuidString, isDirectory: true)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: root) }

        let store = GGMManifestStore(
            fileManager: .default,
            bundle: .main,
            appSupportRoot: root
        )
        let empty = try store.loadCachedManifest()
        try expect(empty == nil, "cache should start empty")

        let manifest = GGMManifest(
            schemaVersion: 1,
            updatedAt: "2026-08-19T00:00:00Z",
            mapleStory: .init(
                ggmClientVersion: "1.5.0.3",
                ggmWebStartDllSha256: String(repeating: "b", count: 64)
            )
        )
        let metadata = GGMManifestCacheMetadata(
            etag: "\"etag-1\"",
            lastModified: "Tue, 18 Aug 2026 09:20:00 GMT",
            fetchedAt: "2026-08-18T17:30:00Z"
        )

        try store.saveCachedManifest(manifest, metadata: metadata)
        let cachedManifest = try store.loadCachedManifest()
        let cachedMetadata = try store.loadCachedMetadata()
        let fallback = try store.loadFallbackManifest()
        try expect(cachedManifest == manifest, "manifest cache round-trip")
        try expect(cachedMetadata == metadata, "metadata cache round-trip")
        try expect(fallback.isValid, "fallback manifest should load")
        let defaultDir = try store.cacheDirectory()
        try expect(
            defaultDir.lastPathComponent == GGMManifestStore.modernCacheFolderName,
            "default cache folder must be Beanfun OTP"
        )
    }

    private static func testGGMManifestStoreCacheFolderName() throws {
        let root = URL(fileURLWithPath: NSTemporaryDirectory())
            .appendingPathComponent(UUID().uuidString, isDirectory: true)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: root) }

        let store = GGMManifestStore(
            fileManager: .default,
            bundle: .main,
            cacheFolderName: GGMManifestStore.legacyCacheFolderName,
            appSupportRoot: root
        )
        let dir = try store.cacheDirectory()
        try expect(
            dir.lastPathComponent == "Beanfun OTP Legacy",
            "legacy cache folder must be Beanfun OTP Legacy, got \(dir.lastPathComponent)"
        )
        try expect(
            dir.path.hasPrefix(root.path),
            "legacy cache must live under the injected app-support root"
        )
    }

    private static func testGGMManifestUpdaterLogsOnMainThread() throws {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: folder) }
        var loggedOnMain: Bool?
        var finished = false
        let updater = GGMManifestUpdater(
            manifestURL: folder.appendingPathComponent("missing.json"),
            store: GGMManifestStore(appSupportRoot: folder),
            log: { _ in loggedOnMain = Thread.isMainThread }
        )
        updater.refreshIfNeeded(current: .fallback()) { _ in finished = true }
        let deadline = Date().addingTimeInterval(10)
        while !finished, Date() < deadline { RunLoop.main.run(until: Date().addingTimeInterval(0.02)) }
        try expect(finished && loggedOnMain == true, "the log feeds published UI state, so it must run on the main thread")
    }

    private static func testGGMManifestJSONSerializationRoundTrip() throws {
        let json = """
        {
          "schemaVersion": 1,
          "updatedAt": "2026-08-18T00:00:00Z",
          "maplestory": {
            "ggmClientVersion": "1.5.0.2",
            "ggmWebStartDllSha256": "dfd568a69d87abcd8f4a93d1a4481ebb57712d1d28ab0b6fc018fcf140101e06"
          }
        }
        """
        let decoded = try GGMManifest.fromJSONData(Data(json.utf8))
        try expect(decoded.isValid, "JSONSerialization decode must produce a valid manifest")
        try expect(decoded.mapleStory.ggmClientVersion == "1.5.0.2", "CV from JSONSerialization")
        let encoded = try decoded.jsonData()
        let roundTrip = try GGMManifest.fromJSONData(encoded)
        try expect(roundTrip == decoded, "JSONSerialization encode/decode round-trip")

        let metadata = GGMManifestCacheMetadata(
            etag: "\"abc\"",
            lastModified: "Tue, 18 Aug 2026 09:20:00 GMT",
            fetchedAt: "2026-08-18T17:30:00Z"
        )
        let metadataData = try metadata.jsonData()
        let metadataRoundTrip = try GGMManifestCacheMetadata.fromJSONData(metadataData)
        try expect(metadataRoundTrip == metadata, "metadata JSONSerialization round-trip")
    }

    private static func testGGMWebStartPathResolution() throws {
        try expect(
            BeanfunWebStartOTP.defaultWebStartPath.hasSuffix(
                "gamania Games/gamania Games Manager/GGMWebStart.exe"
            ),
            "default path must point at GGMWebStart.exe in the Cyder shared bottle"
        )
        try expect(
            BeanfunWebStartOTP.defaultWebStartPath.contains(
                "Library/Application Support/Cyder/bottles/shared/drive_c"
            ),
            "default path must live under Cyder bottles/shared/drive_c"
        )
        try expect(
            BeanfunWebStartOTP.resolvedWebStartPath(stored: "")
                == BeanfunWebStartOTP.defaultWebStartPath,
            "empty stored path must fall back to the Cyder default"
        )
        try expect(
            BeanfunWebStartOTP.resolvedWebStartPath(stored: "   ")
                == BeanfunWebStartOTP.defaultWebStartPath,
            "whitespace stored path must fall back to the Cyder default"
        )
        try expect(
            BeanfunWebStartOTP.resolvedWebStartPath(stored: "/custom/GGMWebStart.exe")
                == "/custom/GGMWebStart.exe",
            "non-empty stored path must win over the default"
        )
        let help = BeanfunWebStartOTP.webStartPathFinderHelp
        try expect(help.contains("GGMWebStart.exe"), "help must name the executable")
        try expect(help.contains("Cyder"), "help must mention Cyder")
        try expect(
            help.contains("bottles/shared/drive_c"),
            "help must include the default bottle relative path"
        )
        try expect(
            help.contains("MapleStory.exe") == false
                || help.contains("不要選 MapleStory.exe"),
            "help must warn against picking MapleStory.exe"
        )
        let missing = BeanfunWebStartOTP.missingWebStartPathDescription(
            path: "/missing/GGMWebStart.exe"
        )
        try expect(
            missing.contains("/missing/GGMWebStart.exe"),
            "missing-path error must include the tried path"
        )
        try expect(
            missing.contains("GGMWebStart.exe"),
            "missing-path error must mention GGMWebStart.exe"
        )
        try expect(
            missing.contains(BeanfunWebStartOTP.webStartPathFinderHelp),
            "missing-path error must include finder help"
        )
    }

    private static func testGGMDecryptLaunchData() throws {
        let fixture =
            "5ecca7da791bc4d2d4242d4ab791496d40461fc82c9e5983156690d28c9e5983156690d28c9e5983156690d28c9e5983156690d28c9e5983156690d28c9e5983156690d28c9e5983156690d286966d884d481ec8c68ff1f373a8bbac53843942bfb54ff0482dacc4a08e6f858994bf676a0e0061a9efee5de668edd41"
        let expectedTicket = String(repeating: "a", count: 64)
        let params = try GGMDataParam.decryptParam(fixture)
        let keyLens = params.map { "\($0.key):\($0.value.count)" }.sorted().joined(separator: ",")
        try expect(
            Array(params.keys).sorted() == ["LaunchTicket", "ServiceCode", "ServiceRegion"],
            "param keys/lens \(keyLens)"
        )
        let actualTicket = params["LaunchTicket"] ?? ""
        try expect(
            actualTicket == expectedTicket,
            "LaunchTicket mismatch len=\(actualTicket.count) hex=\(actualTicket.allSatisfy(\.isHexDigit))"
        )
        try expect(params["ServiceCode"] == "610074", "ServiceCode mismatch")
        try expect(params["ServiceRegion"] == "T9", "ServiceRegion mismatch")
        let ticket = try GGMDataParam.launchTicket(from: fixture)
        try expect(ticket == expectedTicket, "launchTicket helper")
        let expectedSN = "aaaaaaaa-bbbb-cccc-dddd-eeeeeeeeeeee"
        let otp = try GGMDataParam.decryptOTPEnvelope("12345678897923ff842ec7e73d7595a98bff809d")
        try expect(otp == "OTP12345", "otp_v2 envelope decrypt")
        let bakedHash = BeanfunWebStartOTP.ggmWebStartDLLHash
        try expect(bakedHash.count == 64, "baked Hash must be 64 hex chars")
        try expect(
            bakedHash == "dfd568a69d87abcd8f4a93d1a4481ebb57712d1d28ab0b6fc018fcf140101e06",
            "baked Hash must match GGM 1.5.0.2 GGMWebStart.dll, got \(bakedHash)"
        )
        try expect(bakedHash.allSatisfy(\.isHexDigit), "baked Hash must be hex")
        let body = BeanfunWebStartOTP.otpV2RequestBody(
            sn: expectedSN,
            launchTicket: expectedTicket
        )
        let json = String(data: body, encoding: .utf8) ?? ""
        try expect(
            json == "{\"SN\":\"\(expectedSN)\",\"LaunchTicket\":\"\(expectedTicket)\",\"CV\":\"1.5.0.2\",\"Hash\":\"\(bakedHash)\",\"arch\":\"x64\"}",
            "otp_v2 JSON key order, got \(json)"
        )
    }

    // Synthetic values only: never put a real link in this file.
    private static let webLinkSN = "aaaaaaaa-bbbb-cccc-dddd-eeeeeeeeeeee"
    private static let webLinkTicket = String(repeating: "a", count: 64)

    /// The inverse of `GGMDataParam.decryptParam`.
    private static func encryptLaunchData(_ text: String, offset: Int = 5) throws -> String {
        let key = "0123abcd"
        var plain = Array(text.utf8)
        while !plain.count.isMultiple(of: kCCBlockSizeDES) { plain.append(0) }
        var output = [UInt8](repeating: 0, count: plain.count + kCCBlockSizeDES)
        var length = 0
        let status = CCCrypt(CCOperation(kCCEncrypt), CCAlgorithm(kCCAlgorithmDES), CCOptions(kCCOptionECBMode),
                             Array(key.utf8), kCCKeySizeDES, nil, plain, plain.count, &output, output.count, &length)
        try expect(status == kCCSuccess, "fixture encryption")
        let cipher = output.prefix(length).map { String(format: "%02x", $0) }.joined()
        let payload = cipher.prefix(offset + 1) + key + cipher.dropFirst(offset + 1)
        let table = Array(GGMDataParam.substitutionTables[1 + offset % 4])
        return String(offset, radix: 16) + String(payload.map { table[$0.hexDigitValue!] })
    }

    private static func webLink(
        sn: String? = webLinkSN, command: String? = "06006", params: String, offset: Int = 5
    ) throws -> String {
        var fields = ["Region=TW;Production"]
        if let sn { fields.append("SN=\(sn)") }
        if let command { fields.append("Cmd=\(command)") }
        fields.append("Data=\(try encryptLaunchData(params, offset: offset))")
        return "gamaniagames://" + fields.joined(separator: "&&&&")
    }

    private static func webLinkParams(
        ticket: String = webLinkTicket, code: String = "610074", region: String = "T9", account: String? = "T9TESTACCOUNT"
    ) -> String {
        "LaunchTicket=\(ticket);ServiceCode=\(code);ServiceRegion=\(region)"
            + (account.map { ";ServiceAccount=\($0)" } ?? "") + ";BeanfunUrl=https://example.invalid/"
    }

    private static func webTokenLink(
        token: String = "PRIVATETOKEN/", secret: String = "PRIVATESECRET", params: String
    ) throws -> String {
        try webLink(command: "06004", params: params)
            .replacingOccurrences(of: "&&&&Data=", with: "&&&&WebToken=\(token)&&&&SecretCode=\(secret)&&&&Data=")
    }

    private static func webTokenParams(createTime: String = "2026-10-07 12:34:56", ppppp: String = "ABC123") -> String {
        "ServiceCode=300148;ServiceRegion=AF;ServiceAccount=T9TESTACCOUNT;CreateTime=\(createTime);ppppp=\(ppppp)"
    }

    private static func testGGMWebLinkValid() throws {
        let expected = GGMWebLink(game: .mapleStory, sn: webLinkSN, credential: .launchTicket(webLinkTicket), accountID: "T9TESTACCOUNT")
        for offset in 0...15 {
            let link = try webLink(params: webLinkParams(), offset: offset)
            let url = try require(URL(string: link), "link must survive URL parsing")
            try expect(GGMWebLink.handles(url), "scheme must be recognised")
            let parsed = try GGMWebLink.parse(url.absoluteString)
            try expect(parsed == expected, "valid link, offset \(offset)")
        }
        let link = try webLink(params: webLinkParams())
        for (id, code, region) in [("mabinogi", "600309", "A2"), ("elsword", "300148", "AF")] {
            for command in ["06004", "06006"] {
                let other = try GGMWebLink.parse(webLink(command: command, params: webLinkParams(code: code, region: region)))
                try expect(other.game.id == id && other.credential == .launchTicket(webLinkTicket) && other.accountID == "T9TESTACCOUNT",
                           "\(id) link, Cmd \(command)")
            }
        }
        // The shape of a real Elsword link: token and secret beside Data, no ticket.
        for time in ["2026-10-07 12:34:56", "2026-10-07%2012:34:56", "2026-10-07+12:34:56"] {
            let older = try GGMWebLink.parse(webTokenLink(params: webTokenParams(createTime: time)))
            try expect(older.game.id == "elsword" && older.sn == webLinkSN && older.accountID == "T9TESTACCOUNT", "older link")
            try expect(older.credential == .webToken("PRIVATETOKEN/", secretCode: "PRIVATESECRET", ppppp: "ABC123",
                                                     createTime: "2026-10-07 12:34:56"), "older link credential, \(time)")
        }
        let slash = try GGMWebLink.parse(link + "/")
        try expect(slash == expected, "trailing slash added by a browser")
        let encoded = try GGMWebLink.parse(link.replacingOccurrences(of: ";", with: "%3B"))
        try expect(encoded == expected, "percent-encoded Region")
        try expect(!GGMWebLink.handles(URL(string: "NexonPlug://x")!), "NexonPlug is not a web launch link")
        let redacted = DiagnosticRedactor.redact("error for \(link) end; LaunchTicket=\(webLinkTicket);ServiceAccount=T9TESTACCOUNT")
        for value in [webLinkSN, webLinkTicket, "T9TESTACCOUNT", "Data="] {
            try expect(!redacted.contains(value), "redaction must cover the whole link")
        }
    }

    private static func testGGMWebLinkRefusals() throws {
        func refusal(_ link: String) -> GGMWebLinkError? {
            do { _ = try GGMWebLink.parse(link); return nil } catch { return error as? GGMWebLinkError }
        }
        let good = webLinkParams()
        try expect(refusal(try webLink(sn: nil, params: good)) == .missingField("SN"), "missing SN")
        try expect(refusal(try webLink(command: nil, params: good)) == .missingField("Cmd"), "missing Cmd")
        try expect(refusal("gamaniagames://Region=TW;Production&&&&SN=\(webLinkSN)&&&&Cmd=06006") == .missingField("Data"), "missing Data")
        try expect(refusal(try webLink(sn: "x\",\"arch\":\"y", params: good)) == .invalidField("SN"), "SN must not reach the JSON body unchecked")
        try expect(refusal(try webLink(command: "06009", params: good)) == .unsupportedCommand("06009"), "GameSync command")
        try expect(GGMWebLinkError.unsupportedCommand("06009").logDescription.contains("06009"), "command code is logged")
        try expect(!GGMWebLinkError.unsupportedCommand("x=secret").logDescription.contains("secret"), "odd commands are not logged")
        try expect(refusal("gamaniagames://SN=\(webLinkSN)&&&&Cmd=06006&&&&Data=zzzz") == .undecryptableData, "bad Data")
        try expect(refusal("https://example.invalid/") == .malformed, "wrong scheme")

        let classic = refusal(try webLink(params: webLinkParams(code: "2982", region: "CL")))
        try expect(classic == .unsupportedGame(name: "新楓之谷：經典版"), "Classic uses NexonPlug, not this link")
        try expect(refusal(try webLink(params: webLinkParams(code: "300148", region: "A2"))) == .unsupportedGame(name: nil), "code and region must match")
        try expect(refusal(try webLink(params: webLinkParams(region: "XX"))) == .unsupportedGame(name: nil), "wrong region")

        try expect(refusal(try webLink(params: webLinkParams(ticket: "abc"))) == .invalidField("LaunchTicket"), "short ticket")
        for account in ["a b", "-flag", "a\"b", "帳號"] {
            try expect(refusal(try webLink(params: webLinkParams(account: account))) == .invalidField("ServiceAccount"), "unsafe account")
        }
        let tokenKeys = ["CreateTime", "ServiceAccount", "ServiceCode", "ServiceRegion", "ppppp"]
        let bare = refusal(try webLink(params: webTokenParams()))
        try expect(bare == .missingCredential(missing: ["WebToken", "SecretCode"], availableKeys: tokenKeys), "no ticket and no token")
        try expect(bare?.logDescription.contains("ABC123") == false, "credential error must not log values")
        let noSecret = refusal(try webTokenLink(secret: "", params: webTokenParams()))
        try expect(noSecret == .missingCredential(missing: ["SecretCode"], availableKeys: tokenKeys), "token without secret")
        try expect(noSecret?.logDescription.contains("缺少 SecretCode，") == true, "names only the missing field")
        try expect(noSecret?.logDescription.contains("PRIVATETOKEN") == false, "the token it has is not logged")
        let noToken = refusal(try webTokenLink(token: "", params: webTokenParams()))
        try expect(noToken == .missingCredential(missing: ["WebToken"], availableKeys: tokenKeys), "secret without token")
        for token in ["a&ServiceCode=1", "a#b", "a b", "a?b"] {
            try expect(refusal(try webTokenLink(token: token, params: webTokenParams())) == .invalidField("WebToken"), "unsafe token")
            try expect(refusal(try webTokenLink(secret: token, params: webTokenParams())) == .invalidField("SecretCode"), "unsafe secret")
        }
        try expect(refusal(try webTokenLink(params: webTokenParams(createTime: "1#2345678"))) == .invalidField("CreateTime"), "unsafe time")
        try expect(refusal(try webTokenLink(params: webTokenParams(ppppp: "a#b"))) == .invalidField("ppppp"), "unsafe ppppp")
        let missing = try require(refusal(try webLink(params: webLinkParams(account: nil))), "missing account")
        try expect(missing == .missingAccount(availableKeys: ["BeanfunUrl", "LaunchTicket", "ServiceCode", "ServiceRegion"]), "lists key names")
        try expect(!missing.logDescription.contains(webLinkTicket), "log text must not contain values")
    }

    private static func testGGMWebLinkDuplicateDelivery() throws {
        var gate = GGMWebLinkGate()
        try expect(!gate.isUsed(webLinkSN), "a new ticket is usable")
        let first = gate.markUsed(webLinkSN)
        let second = gate.markUsed(webLinkSN.uppercased())
        try expect(first && !second, "one SN is redeemed once")
        let linked = NexonPlugLinkCheck(state: .linked, otherCopies: [])
        try expect(!GGMWebLinkCopy.isActive(linked, accepted: false), "handler without consent is not active")
        try expect(GGMWebLinkCopy.claimTitle(linked, accepted: false) != nil, "consent can be given later")
        try expect(GGMWebLinkCopy.isActive(linked, accepted: true) && GGMWebLinkCopy.claimTitle(linked, accepted: true) == nil, "active")
        try expect(gate.isUsed(webLinkSN), "used ticket is remembered")
        try expect(!gate.isUsed("bbbbbbbb-bbbb-cccc-dddd-eeeeeeeeeeee"), "other tickets are unaffected")
    }

    /// Refusals only: nothing here gets far enough to open a panel or send a request.
    @MainActor private static func testAppUpdateBlocking() throws {
        let suite = "CitrusGateTests.appUpdate.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suite)!
        defer { defaults.removePersistentDomain(forName: suite) }
        let model = AppModel(defaults: defaults)
        try expect(!model.blocksAppUpdate, "an idle app can update")
        model.isBusy = true
        try expect(model.blocksAppUpdate, "a busy app cannot update")
        model.isBusy = false
        model.screen = .qr
        model.qrSecondsRemaining = 30
        try expect(model.blocksAppUpdate, "an active QR code must not be interrupted")
        model.qrSecondsRemaining = 0
        try expect(!model.blocksAppUpdate, "an expired QR code does not hold back updates")
    }

    @MainActor private static func testGGMWebLinkEntryPoint() throws {
        let suite = "CitrusGate.CoreTests.\(UUID())"
        let defaults = try require(UserDefaults(suiteName: suite), "test defaults")
        defer { defaults.removePersistentDomain(forName: suite) }
        // Without consent a valid link must not be used, whatever macOS decided.
        let valid = try require(URL(string: try webLink(params: webLinkParams())), "valid link")
        let undecided = AppModel(defaults: defaults)
        var asked = 0
        undecided.askGGMWebLaunch = { _ in asked += 1; return .cancel }
        undecided.handleOpenedURL(valid)
        try expect(asked == 1 && !undecided.isBusy && undecided.selectedGameID == nil, "no launch without consent")
        try expect(!undecided.ggmWebLaunchAccepted, "cancelling is not consent")

        let model = AppModel(defaults: defaults)
        model.askGGMWebLaunch = { _ in asked += 1; return .handleHere }
        let link = try webLink(params: webLinkParams(code: "2982", region: "CL"))
        let url = try require(URL(string: link), "test link")
        model.handleOpenedURL(url)
        try expect(model.errorMessage?.contains("「新楓之谷：經典版」") == true, "wrong game must be explained")
        try expect(asked == 2 && AppModel(defaults: defaults).ggmWebLaunchAccepted, "consent is asked once and remembered")
        try expect(model.selectedGameID == nil && !model.isBusy, "a refused link must not change the session")
        model.clearError()
        model.handleOpenedURL(url)
        try expect(model.errorMessage == nil, "a repeated delivery is ignored silently")
        try expect(model.logText.contains("忽略重複遞送"), "a repeated delivery is logged")
        for value in ["gamaniagames://", webLinkSN, webLinkTicket, "T9TESTACCOUNT", "Data="] {
            try expect(!model.logText.contains(value), "the log must not contain link values")
        }
    }

    private static func testGGMSchemeTargetsCyder() throws {
        let uri = "gamaniagames://Region=TW;Production"
        try expect(BeanfunWebStartOTP.openSchemeArguments(uri: uri) == ["-n", "-b", "local.cyder.app", uri],
                   "the link must not loop back to CitrusGate")
        try expect(BeanfunWebStartOTP.schemeOpenCommand(uri: uri) == "open -n -b 'local.cyder.app' '\(uri)'", "copied command")
    }

    private static func testClassicUpdateStatusEnum() throws {
        let none: ClassicUpdateStatus = .none
        let checking: ClassicUpdateStatus = .checking
        let upToDate: ClassicUpdateStatus = .upToDate
        let updateAvailable: ClassicUpdateStatus = .updateAvailable
        let maintenance: ClassicUpdateStatus = .maintenanceOrError("無法檢查更新（可能是伺服器維修中）")

        try expect(none == .none, "none equality")
        try expect(checking == .checking, "checking equality")
        try expect(upToDate == .upToDate, "upToDate equality")
        try expect(updateAvailable == .updateAvailable, "updateAvailable equality")
        try expect(maintenance != .upToDate, "maintenance inequality")
        if case let .maintenanceOrError(msg) = maintenance {
            try expect(msg.contains("伺服器維修中"), "maintenance message string")
        } else {
            throw TestFailure(message: "expected maintenanceOrError case")
        }
    }

    private static func expect(_ condition: @autoclosure () throws -> Bool, _ message: String) throws {

        if try !condition() { throw TestFailure(message: message) }
    }

    private static func require<T>(_ value: T?, _ message: String) throws -> T {
        guard let value else { throw TestFailure(message: message) }
        return value
    }

    private struct TestFailure: LocalizedError {
        let message: String
        var errorDescription: String? { message }
    }
}
