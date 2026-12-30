import CommonCrypto
import Darwin
import Foundation

/// Regression cases for the release contract: updates must not be inferred
/// from aggregate size, migration must preserve data, and logs must be shareable.
enum ReleaseTests {
    private struct Failure: Error { let message: String }
    private static func check(_ value: @autoclosure () throws -> Bool, _ message: String) throws {
        if try !value() { throw Failure(message: message) }
    }
    static func run() throws {
        try testAppReleaseCheck()
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("citrus-release-\(UUID())")
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: root) }
        for bad in ["-1", "true", "1.5", "18446744073709551615"] {
            do { _ = try ClientCheckJSONParser.totalSizeBytes(fromJSONText: "{\"total_size\":\(bad)}"); throw Failure(message: "invalid byte size accepted") }
            catch is ClientCheckError { }
        }
        try check(DiskSpaceGate.evaluate(totalBytes: UInt64.max, freeBytes: UInt64.max).verdict == .blocked, "overflow must block")
        try check(DiskSpaceGate.reserve(total: UInt64.max, patch: 1) == UInt64.max, "reserve saturates instead of trapping")
        try check(DiskSpaceGate.updateReserve(total: 100, patch: 7) == 207, "reserve private tree and patch scratch on non-cloning volumes")
        let exeRoot = root.appendingPathComponent("exe-policy")
        try FileManager.default.createDirectory(at: exeRoot.appendingPathComponent("Data/Base"), withIntermediateDirectories: true)
        let baseBytes = Data("known current generation".utf8)
        try baseBytes.write(to: exeRoot.appendingPathComponent("Data/Base/Base.wz"))
        var pe = Data(repeating: 0, count: 4096)
        pe[0] = 0x4d; pe[1] = 0x5a; pe[0x3c] = 128
        pe[128] = 0x50; pe[129] = 0x45
        pe[132] = 0x64; pe[133] = 0x86; pe[134] = 1
        pe[148] = 240; pe[152] = 0x0b; pe[153] = 2
        let exeManifest: [String: Any] = ["files": [
            ["path": "Data/Base/Base.wz", "sha256": NxdlBinaryIntegrity.sha256Hex(of: baseBytes)],
            ["path": "MapleStory.exe", "sha256": NxdlBinaryIntegrity.sha256Hex(of: pe)]
        ]]
        let policyExe = exeRoot.appendingPathComponent("MapleStory.exe")
        try pe.write(to: policyExe)
        try check(!(try TMSExecutablePolicy.shouldRetainExecutable(in: exeRoot, manifest: exeManifest)), "pristine EXE still receives minor update")
        try check(try TMSExecutablePolicy.minorPatchState(in: exeRoot, manifest: exeManifest) == .pending, "pristine EXE: minor patch still pending")
        pe[4095] = 1
        try pe.write(to: policyExe)
        try check(try TMSExecutablePolicy.shouldRetainExecutable(in: exeRoot, manifest: exeManifest), "same-generation changed EXE must survive routine check")
        try check(try TMSExecutablePolicy.minorPatchState(in: exeRoot, manifest: exeManifest) == .applied, "changed EXE: minor patch already applied")
        let sidecar = exeRoot.appendingPathComponent("MapleStory.exe.cmsdl")
        try Data().write(to: sidecar)
        try check(!(try TMSExecutablePolicy.shouldRetainExecutable(in: exeRoot, manifest: exeManifest)), "unfinished EXE must not be retained")
        try check(try TMSExecutablePolicy.minorPatchState(in: exeRoot, manifest: exeManifest) == nil, "unfinished EXE: state unknown")
        try FileManager.default.removeItem(at: sidecar)
        try Data("old generation".utf8).write(to: exeRoot.appendingPathComponent("Data/Base/Base.wz"))
        try check(!(try TMSExecutablePolicy.shouldRetainExecutable(in: exeRoot, manifest: exeManifest)), "old major EXE must not survive cross-major repair")
        try check(try TMSExecutablePolicy.minorPatchState(in: exeRoot, manifest: exeManifest) == nil, "stale base data: state unknown")
        try baseBytes.write(to: exeRoot.appendingPathComponent("Data/Base/Base.wz"))
        try Data(repeating: 0, count: 4096).write(to: policyExe)
        try check(!(try TMSExecutablePolicy.shouldRetainExecutable(in: exeRoot, manifest: exeManifest)), "same-size zero placeholder must be replaced")
        try check(NxdlProgressParser.formatProgressLine("[-------------------------] 0 B/0 B (0 B/s)") == nil, "idle worker bars must not replace real progress")
        let jsonWithWarning = "{\"total_size\":42}\nwarning: temporary diagnostic\n"
        guard let extracted = ClientCheckJSONParser.extractJSONObjectText(from: jsonWithWarning) else { throw Failure(message: "JSON followed by stderr warning lost") }
        try check(try ClientCheckJSONParser.totalSizeBytes(fromJSONText: extracted) == 42, "extract valid JSON from merged output")
        try check(ClientCheckJSONParser.extractJSONObjectText(from: "{broken}\nwarning") == nil, "do not accept invalid JSON fragments")
        let minor = """
        current version: 283
        target version:  283
        patches needed:  0 (0 B)
        minor patch:     V283 ExePatch.dat (176.88 MiB)
        full client:     version V283 (68.27 GiB)
        """
        let plan = try ClientUpdateInspection.cmsdl(exitCode: 0, output: minor)
        try check(plan.operation == .patch && !plan.isCurrent, "same major version must not skip minor patch")
        try check((plan.downloadBytes ?? 0) > 185_472_992, "rounded upstream sizes need conservative allowance")
        let applied = try ClientUpdateInspection.cmsdl(exitCode: 0, output: minor, production: 283, minorPatch: .applied)
        try check(applied.isCurrent && applied.detail == "已是最新版本 V283，主程式小更新已套用。", "an applied minor patch is not offered again")
        let pending = try ClientUpdateInspection.cmsdl(exitCode: 0, output: minor, production: 283, minorPatch: .pending)
        try check(pending.isCurrent && pending.detail.contains("開啟遊戲即可完成主程式小更新"), "a pending minor patch points to opening the game")
        let behind = minor.replacingOccurrences(of: "current version: 283", with: "current version: 282")
            .replacingOccurrences(of: "patches needed:  0 (0 B)", with: "patches needed:  1 (8.86 GiB)")
        try check(!(try ClientUpdateInspection.cmsdl(exitCode: 0, output: behind, production: 283, minorPatch: .applied).isCurrent), "an older version is still offered")
        for code: Int32 in [1, 2, 3] {
            let fallback = try ClientUpdateInspection.cmsdl(exitCode: code, output: "")
            try check(fallback.operation == .download && !fallback.isCurrent, "explicit full download fallback")
        }
        for code: Int32 in [4, 100, 127] {
            do { _ = try ClientUpdateInspection.cmsdl(exitCode: code, output: minor); throw Failure(message: "unsafe exit accepted") }
            catch is NxdlDownloaderError { }
        }
        do { _ = try ClientUpdateInspection.cmsdl(exitCode: 0, output: "unknown output"); throw Failure(message: "unknown format accepted") }
        catch is NxdlDownloaderError { }
        let noMinor = "current version: 283\ntarget version: 283\npatches needed: 0 (0 B)"
        try check(tryCurrent(noMinor), "current only when no major/minor is offered")
        // cmsdl 0.3+ may target a build only the QA manifest publishes.
        let qaFlagged = "current version: 284\ntarget version:  285\npre-release:     yes (published in the QA manifest)\npatches needed:  1 (1.00 GiB)"
        try check(try ClientUpdateInspection.cmsdl(exitCode: 0, output: qaFlagged, production: 284).isCurrent, "QA-only patch route is not offered")
        let qaUnpublished = "current version: 284\ntarget version:  285\nerror: no applicable patch can be found"
        let unpublishedPlan = try ClientUpdateInspection.cmsdl(exitCode: 1, output: qaUnpublished, production: 284)
        try check(unpublishedPlan.isCurrent && unpublishedPlan.operation == .patch, "unpublished QA patch must not trigger a full rescan")
        try check(!(try ClientUpdateInspection.cmsdl(exitCode: 0, output: qaFlagged, production: 285).isCurrent), "released version is still offered")
        try check(try ClientUpdateInspection.cmsdl(exitCode: 1, output: qaUnpublished, production: nil).operation == .download, "unknown production keeps cmsdl's route")
        try check(NxdlDownloaderError.preReleaseOnly.localizedDescription.contains("測試頻道"), "QA guard explains the stop")
        let json = #"{"manifest_url":"https://example.invalid/af9e2524da1d4adc8f9fb4c44004e615","total_size":5}"#
        try check(try ClientUpdateInspection.classic(json: json, directory: root).operation == .download,
                  "old client without marker must not attempt differential patch")
        let marker = root.appendingPathComponent("2982.manifest.hash")
        try "not-a-version".write(to: marker, atomically: true, encoding: .utf8)
        try check(ClientUpdateInspection.classicMarker(in: root) == nil, "reject malformed marker before contacting CDN")
        try "af9e2524da1d4adc8f9fb4c44004e615".write(to: marker, atomically: true, encoding: .utf8)
        try check(try ClientUpdateInspection.classic(json: json, directory: root).isCurrent, "latest valid marker")
        try FileManager.default.createDirectory(at: root.appendingPathComponent("patchdata"), withIntermediateDirectories: true)
        try check(!(try ClientUpdateInspection.classic(json: json, directory: root)).isCurrent, "interrupted patch not current")

        let transactionRoot = root.appendingPathComponent("transaction-client")
        try FileManager.default.createDirectory(at: transactionRoot, withIntermediateDirectories: true)
        try Data("old".utf8).write(to: transactionRoot.appendingPathComponent("game.dat"))
        var interrupted: ClientUpdateTransaction? = try ClientUpdateTransaction(destination: transactionRoot, checkCancelled: {})
        try Data("mixed".utf8).write(to: interrupted!.working.appendingPathComponent("game.dat"))
        try check(try String(contentsOf: transactionRoot.appendingPathComponent("game.dat")) == "old", "interrupted patch must preserve source")
        do { _ = try ClientUpdateTransaction(destination: transactionRoot, checkCancelled: {}); throw Failure(message: "concurrent update acquired same client") }
        catch is NxdlDownloaderError { }
        do { try ClientUpdateTransaction.reclaimAbandoned(destination: transactionRoot); throw Failure(message: "cleanup removed active update") }
        catch is NxdlDownloaderError { }
        interrupted = nil // Simulate process exit: release lock, leave journal.
        try ClientUpdateTransaction.reclaimAbandoned(destination: transactionRoot)
        try check(!FileManager.default.fileExists(atPath: transactionRoot.deletingLastPathComponent().appendingPathComponent(".transaction-client.beanfun-update").path), "reclaim abandoned allocation before disk preflight")
        let restarted = try ClientUpdateTransaction(destination: transactionRoot, checkCancelled: {})
        try check(try String(contentsOf: restarted.working.appendingPathComponent("game.dat")) == "old", "restart must discard partially applied delta")
        try Data("verified-new".utf8).write(to: restarted.working.appendingPathComponent("game.dat"))
        try restarted.commit(checkCancelled: {})
        try check(try String(contentsOf: transactionRoot.appendingPathComponent("game.dat")) == "verified-new", "atomic exchange commits verified client")
        try check(!FileManager.default.fileExists(atPath: restarted.workspace.path), "committed backup cleaned")
        let linkedClient = root.appendingPathComponent("linked-client")
        try FileManager.default.createSymbolicLink(at: linkedClient, withDestinationURL: transactionRoot)
        do { _ = try ClientUpdateTransaction(destination: linkedClient, checkCancelled: {}); throw Failure(message: "symlink update accepted") }
        catch is NxdlDownloaderError { }
        let interruptedAgain = try ClientUpdateTransaction(destination: transactionRoot, checkCancelled: {})
        do { try interruptedAgain.commit(checkCancelled: { throw NxdlDownloaderError.cancelled }); throw Failure(message: "cancelled commit accepted") }
        catch is NxdlDownloaderError { }
        try check(try String(contentsOf: transactionRoot.appendingPathComponent("game.dat")) == "verified-new", "cancellation before exchange keeps source")
        interruptedAgain.discard()
        let lateCancel = try ClientUpdateTransaction(destination: transactionRoot, checkCancelled: {})
        do {
            try lateCancel.commit(checkCancelled: {
                if FileManager.default.fileExists(atPath: lateCancel.working.appendingPathComponent(".beanfun-update-commit.json").path) {
                    throw NxdlDownloaderError.cancelled
                }
            })
            throw Failure(message: "cancel immediately before exchange accepted")
        } catch is NxdlDownloaderError { }
        try check(try String(contentsOf: transactionRoot.appendingPathComponent("game.dat")) == "verified-new", "late cancellation after snapshot still preserves source")
        lateCancel.discard()
        let concurrent = try ClientUpdateTransaction(destination: transactionRoot, checkCancelled: {})
        try Data("user-change".utf8).write(to: transactionRoot.appendingPathComponent("game.dat"))
        do { try concurrent.commit(checkCancelled: {}); throw Failure(message: "overwrote concurrent source modification") }
        catch is NxdlDownloaderError { }
        try check(try String(contentsOf: transactionRoot.appendingPathComponent("game.dat")) == "user-change", "preserve concurrent source changes")
        concurrent.discard()
        var crashedCommit: ClientUpdateTransaction? = try ClientUpdateTransaction(destination: transactionRoot, checkCancelled: {})
        let crashWorking = crashedCommit!.working
        let crashWorkspace = crashedCommit!.workspace
        let ownerData = try Data(contentsOf: crashWorkspace.appendingPathComponent("owner.json"))
        let owner = try JSONSerialization.jsonObject(with: ownerData) as! [String: String]
        try Data("committed-before-crash".utf8).write(to: crashWorking.appendingPathComponent("game.dat"))
        try owner["token"]!.write(to: crashWorking.appendingPathComponent(".beanfun-update-commit.json"), atomically: true, encoding: .utf8)
        try check(renameatx_np(AT_FDCWD, transactionRoot.path, AT_FDCWD, crashWorking.path, UInt32(RENAME_SWAP)) == 0, "simulate crash immediately after atomic exchange")
        crashedCommit = nil
        try ClientUpdateTransaction.reclaimAbandoned(destination: transactionRoot)
        try check(try String(contentsOf: transactionRoot.appendingPathComponent("game.dat")) == "committed-before-crash", "crash cleanup must not restore old backup over committed client")
        try check(!FileManager.default.fileExists(atPath: crashWorkspace.path), "crash cleanup removes private backup")

        // Volumes without RENAME_SWAP (exFAT, FAT, HFS+) commit with two renames.
        let fm = FileManager.default
        func game(_ url: URL) throws -> String { try String(contentsOf: url.appendingPathComponent("game.dat"), encoding: .utf8) }
        func token(_ t: ClientUpdateTransaction) throws -> String {
            (try JSONSerialization.jsonObject(with: Data(contentsOf: t.workspace.appendingPathComponent("owner.json"))) as! [String: String])["token"]!
        }
        try Data("old".utf8).write(to: transactionRoot.appendingPathComponent("game.dat"))
        let probed = try ClientUpdateTransaction(destination: transactionRoot, checkCancelled: {})
        try check(probed.exchangeSupported, "APFS test volume supports atomic exchange")
        probed.discard()
        let renamed = try ClientUpdateTransaction(destination: transactionRoot, exchange: false, checkCancelled: {})
        let renamedWorkspace = renamed.workspace
        try Data("renamed-new".utf8).write(to: renamed.working.appendingPathComponent("game.dat"))
        try renamed.commit(checkCancelled: {})
        try check(try game(transactionRoot) == "renamed-new", "rename commit installs verified client")
        try check(!fm.fileExists(atPath: renamedWorkspace.path), "rename commit removes old copy")
        try check(!fm.fileExists(atPath: transactionRoot.appendingPathComponent(".beanfun-update-commit.json").path), "rename commit removes receipt")

        // Crash after the original moved aside, before the new copy moved in.
        var halfway: ClientUpdateTransaction? = try ClientUpdateTransaction(destination: transactionRoot, exchange: false, checkCancelled: {})
        let halfwayWorkspace = halfway!.workspace
        try Data("unverified".utf8).write(to: halfway!.working.appendingPathComponent("game.dat"))
        try check(rename(transactionRoot.path, halfwayWorkspace.appendingPathComponent("original").path) == 0, "simulate crash between renames")
        halfway = nil
        try ClientUpdateTransaction.reclaimAbandoned(destination: transactionRoot)
        try check(try game(transactionRoot) == "renamed-new", "crash between renames restores original")
        try check(!fm.fileExists(atPath: halfwayWorkspace.path), "recovery removes workspace after restoring")

        // Crash after both renames, before cleanup.
        var finished: ClientUpdateTransaction? = try ClientUpdateTransaction(destination: transactionRoot, exchange: false, checkCancelled: {})
        let finishedWorkspace = finished!.workspace, finishedWorking = finished!.working
        try Data("committed-by-rename".utf8).write(to: finishedWorking.appendingPathComponent("game.dat"))
        try token(finished!).write(to: finishedWorking.appendingPathComponent(".beanfun-update-commit.json"), atomically: true, encoding: .utf8)
        try check(rename(transactionRoot.path, finishedWorkspace.appendingPathComponent("original").path) == 0
                  && rename(finishedWorking.path, transactionRoot.path) == 0, "simulate crash after both renames")
        finished = nil
        try ClientUpdateTransaction.reclaimAbandoned(destination: transactionRoot)
        try check(try game(transactionRoot) == "committed-by-rename", "crash after renames keeps verified client")
        try check(!fm.fileExists(atPath: finishedWorkspace.path), "recovery removes old copy after commit")

        // discard() after the original moved aside puts it back.
        let aside = try ClientUpdateTransaction(destination: transactionRoot, exchange: false, checkCancelled: {})
        let asideWorkspace = aside.workspace
        try check(rename(transactionRoot.path, asideWorkspace.appendingPathComponent("original").path) == 0, "simulate failed second rename")
        aside.discard()
        try check(try game(transactionRoot) == "committed-by-rename", "discard restores original before deleting workspace")
        try check(!fm.fileExists(atPath: asideWorkspace.path), "discard removes workspace once original is back")

        // Never delete or overwrite when something else now occupies the original path.
        var blocked: ClientUpdateTransaction? = try ClientUpdateTransaction(destination: transactionRoot, exchange: false, checkCancelled: {})
        let blockedWorkspace = blocked!.workspace
        try check(rename(transactionRoot.path, blockedWorkspace.appendingPathComponent("original").path) == 0, "simulate crash between renames")
        blocked!.discard(); blocked = nil
        try check(try game(transactionRoot) == "committed-by-rename", "discard restored original")
        let occupied = try ClientUpdateTransaction(destination: transactionRoot, exchange: false, checkCancelled: {})
        let occupiedWorkspace = occupied.workspace
        try check(rename(transactionRoot.path, occupiedWorkspace.appendingPathComponent("original").path) == 0, "move original aside")
        try fm.createDirectory(at: transactionRoot, withIntermediateDirectories: false)
        occupied.discard()
        try check(fm.fileExists(atPath: occupiedWorkspace.appendingPathComponent("original/game.dat").path), "discard keeps original when its path is occupied")
        do { try ClientUpdateTransaction.reclaimAbandoned(destination: transactionRoot); throw Failure(message: "reclaim deleted the only original") }
        catch is NxdlDownloaderError { }
        try check(fm.fileExists(atPath: occupiedWorkspace.appendingPathComponent("original/game.dat").path), "reclaim keeps original when its path is occupied")
        try fm.removeItem(at: transactionRoot)
        try ClientUpdateTransaction.reclaimAbandoned(destination: transactionRoot)
        try check(try game(transactionRoot) == "committed-by-rename", "reclaim restores original once path is free")

        let verifyRoot = root.appendingPathComponent("verify-client")
        try FileManager.default.createDirectory(at: verifyRoot, withIntermediateDirectories: true)
        let remoteHash = String(repeating: "a", count: 32)
        try remoteHash.write(to: verifyRoot.appendingPathComponent("2982.manifest.hash"), atomically: true, encoding: .utf8)
        let fixtureFile = verifyRoot.appendingPathComponent("game.bin")
        try Data("abcde".utf8).write(to: fixtureFile)
        func sha1(_ value: String) -> String {
            let data = Data(value.utf8)
            var digest = [UInt8](repeating: 0, count: Int(CC_SHA1_DIGEST_LENGTH))
            data.withUnsafeBytes { raw in _ = CC_SHA1(raw.baseAddress, CC_LONG(data.count), &digest) }
            return digest.map { String(format: "%02x", $0) }.joined()
        }
        let encoded = Data("game.bin".utf8).base64EncodedString()
        VerificationURLProtocol.payloads = [
            "/game-info/2982@2141": try JSONSerialization.data(withJSONObject: ["manifest_name": remoteHash]),
            "/\(remoteHash)": try JSONSerialization.data(withJSONObject: ["chunk_size": 4, "files": [encoded: [
                "objects": ["0": sha1("abcd"), "1": sha1("e")], "hash": "not-the-uncompressed-file-hash"
            ]]]),
            "/maplestory/productInfo.json": try JSONSerialization.data(withJSONObject: ["files": [
                ["path": "game.bin", "sha256": NxdlBinaryIntegrity.sha256Hex(of: Data("abcde".utf8))]
            ]])
        ]
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [VerificationURLProtocol.self]
        let verifier = NxdlDownloader(session: URLSession(configuration: configuration))
        try verifier.verifyUpdatedClient(config: .nxdlClassic, directory: verifyRoot, checkCancelled: {})
        try verifier.verifyUpdatedClient(config: .cmsdlMapleStory, directory: verifyRoot, checkCancelled: {})
        let sync = root.appendingPathComponent("sync-client")
        try FileManager.default.createDirectory(at: sync, withIntermediateDirectories: true)
        let syncFile = sync.appendingPathComponent("game.bin")
        try Data("abcdX".utf8).write(to: syncFile)
        let syncManifest: [String: Any] = ["chunk_size": 4, "files": [encoded: [
            "uncompressed_size": 5, "objects": ["0": sha1("abcd"), "1": sha1("e")]
        ]]]
        var requests = 0
        let synchronized = try NGMClientSynchronization.synchronize(directory: sync, scratch: root, manifest: syncManifest,
            fetch: { _ in requests += 1; return Data([120, 156, 75, 5, 0, 0, 102, 0, 102]) }, checkCancelled: {}, report: { _, _, _ in })
        try check(try Data(contentsOf: syncFile) == Data("abcde".utf8), "NGM sync repairs changed object")
        try check(requests == 1 && synchronized.objects == 1, "NGM sync reuses authenticated unchanged object")
        _ = try NGMClientSynchronization.synchronize(directory: sync, scratch: root, manifest: syncManifest,
            fetch: { _ in throw Failure(message: "unchanged NGM file downloaded again") }, checkCancelled: {}, report: { _, _, _ in })
        try Data("abcdX".utf8).write(to: syncFile)
        do {
            _ = try NGMClientSynchronization.synchronize(directory: sync, scratch: root, manifest: syncManifest,
                fetch: { _ in Data([120, 156, 83, 4, 0, 0, 34, 0, 34]) }, checkCancelled: {}, report: { _, _, _ in })
            throw Failure(message: "unauthenticated NGM object accepted")
        } catch is NxdlDownloaderError { }
        try check(try Data(contentsOf: syncFile) == Data("abcdX".utf8), "failed object authentication preserves file")
        let deltaSource = root.appendingPathComponent("delta-source")
        let deltaFile = root.appendingPathComponent("delta-stream")
        let deltaOutput = root.appendingPathComponent("delta-result")
        try Data("ABCDEFGH".utf8).write(to: deltaSource)
        try Data([0x18, 2, 0, 4, 0, 0, 0, 0x40, 1, 0x21, 0]).write(to: deltaFile)
        try NGMDeltaCompatibility.apply(source: deltaSource, patch: deltaFile, output: deltaOutput, expectedSize: 5, checkCancelled: {})
        try check(try Data(contentsOf: deltaOutput) == Data("CDEF!".utf8), "NGM 0x18 reads u16 offset and u32 count")
        try Data([0x08, 1, 3, 0, 0, 0, 0x40, 1, 0x21, 0]).write(to: deltaFile)
        try NGMDeltaCompatibility.apply(source: deltaSource, patch: deltaFile, output: deltaOutput, expectedSize: 4, checkCancelled: {})
        try check(try Data(contentsOf: deltaOutput) == Data("BCD!".utf8), "NGM 0x08 reads u8 offset and u32 count")
        try Data([0x00, 6, 2, 0x08, 0, 2, 0, 0, 0]).write(to: deltaFile)
        try NGMDeltaCompatibility.apply(source: deltaSource, patch: deltaFile, output: deltaOutput, expectedSize: 4, checkCancelled: {})
        try check(try Data(contentsOf: deltaOutput) == Data("GHAB".utf8), "NGM 0x00 mid-stream is a u8/u8 copy, not a terminator")
        try Data([0x0C, 0, 0]).write(to: deltaFile)
        do { try NGMDeltaCompatibility.apply(source: deltaSource, patch: deltaFile, output: deltaOutput, expectedSize: 1, checkCancelled: {}); throw Failure(message: "unknown NGM opcode accepted") }
        catch is NxdlDownloaderError { }
        try Data([0x18, 7, 0, 4, 0, 0, 0, 0]).write(to: deltaFile)
        do { try NGMDeltaCompatibility.apply(source: deltaSource, patch: deltaFile, output: deltaOutput, expectedSize: 4, checkCancelled: {}); throw Failure(message: "out-of-range NGM copy accepted") }
        catch is NxdlDownloaderError { }
        try check(!FileManager.default.fileExists(atPath: deltaOutput.path), "failed NGM decode removes partial output")
        try Data("abXde".utf8).write(to: fixtureFile)
        for config in [GameClientToolConfig.nxdlClassic, .cmsdlMapleStory] {
            do { try verifier.verifyUpdatedClient(config: config, directory: verifyRoot, checkCancelled: {}); throw Failure(message: "accepted corrupt target despite successful marker") }
            catch is NxdlDownloaderError { }
        }

        let canonical = root.appendingPathComponent("Data/Base.wz")
        try FileManager.default.createDirectory(at: canonical.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Data("correct".utf8).write(to: canonical)
        let malformed = root.appendingPathComponent(#"Data\Base.wz"#)
        try Data("stale".utf8).write(to: malformed)
        do { _ = try NxdlDownloader().normalizeWindowsPathFilenames(in: root); throw Failure(message: "collision silently overwritten") }
        catch is NxdlDownloaderError { }
        try check(try Data(contentsOf: canonical) == Data("correct".utf8), "preserve canonical file")
        try check(FileManager.default.fileExists(atPath: malformed.path), "preserve conflicting source")
        try check(WindowsPathFilenameNormalizer.relativeComponents(from: #"..\escape\file"#) == nil, "reject traversal")
        try check(WindowsPathFilenameNormalizer.relativeComponents(from: #"C:\escape\file"#) == nil, "reject drive path")
        try FileManager.default.removeItem(at: malformed)
        let outside = root.appendingPathComponent("outside")
        try FileManager.default.createDirectory(at: outside, withIntermediateDirectories: true)
        let install = root.appendingPathComponent("install")
        try FileManager.default.createDirectory(at: install, withIntermediateDirectories: true)
        try FileManager.default.createSymbolicLink(at: install.appendingPathComponent("Data"), withDestinationURL: outside)
        try Data("unsafe".utf8).write(to: install.appendingPathComponent(#"Data\Bad.wz"#))
        do { _ = try NxdlDownloader().normalizeWindowsPathFilenames(in: install); throw Failure(message: "symlink escaped install") }
        catch is NxdlDownloaderError { }
        try check(!FileManager.default.fileExists(atPath: outside.appendingPathComponent("Bad.wz").path), "no file outside installation")

        let secret = "SYNTHETIC_SECRET_78234"
        for line in ["NexonPlug://launch?opaque=\(secret)", "forward → gamaniagames://start/\(secret)",
                     "args=/N:user /V:\(secret)", "Cookie: bfUID=\(secret)",
                     "\"webToken\": \"\(secret)\"", "OTP=\(secret)",
                     "https://example.invalid/?WebToken=\(secret)&Data=\(secret)"] {
            try check(!DiagnosticRedactor.redact(line).contains(secret), "diagnostic secret leaked")
        }
        let exe = root.appendingPathComponent("MapleStory.exe")
        try Data([0]).write(to: exe)
        try check(LaunchPreflight.fileProblem(path: exe.path, expectedName: "MapleStory.exe") == nil, "readable matching executable")
        try check(LaunchPreflight.fileProblem(path: exe.path, expectedName: "Maplestory_Classic.exe") != nil, "wrong game's executable")
        try check(LaunchPreflight.fileProblem(path: root.path, expectedName: "MapleStory.exe") != nil, "directory is not executable")
        try check(LaunchPreflight.destinationProblem(root) == nil, "writable destination")
        try testUpdateStages()
        print("ReleaseTests: update routing, migration safety, redaction, preflight and progress regressions passed")
    }
    private static func testAppReleaseCheck() throws {
        for (new, old) in [("1.0.0", "0.11.0"), ("0.11.1", "0.11.0"), ("0.10.0", "0.9.1"), ("1.0.1", "1.0")] {
            try check(AppReleaseCheck.isNewer(new, than: old), "\(new) is newer than \(old)")
            try check(!AppReleaseCheck.isNewer(old, than: new), "\(old) is not newer than \(new)")
        }
        for (new, old) in [("1.0", "1.0.0"), ("1.0.0-beta", "0.11.0"), ("", "0.11.0"), ("1..0", "0.11.0"), ("-1", "0.1")] {
            try check(!AppReleaseCheck.isNewer(new, than: old), "\(new) must not be offered over \(old)")
        }
        func parse(_ tag: String, asset: String = "CitrusGate-Legacy-1.0.0-macOS.zip", extra: String = "") -> AppReleaseCheck.Release? {
            AppReleaseCheck.release(fromJSON: Data("{\"tag_name\":\"\(tag)\",\"assets\":[{\"name\":\"\(asset)\"}]\(extra)}".utf8))
        }
        try check(parse("v1.0.0")?.version == "1.0.0", "release tag parsed")
        try check(parse("v1.0.0", asset: "CitrusGate-1.0.0-macOS.zip") == nil, "release without a Legacy download is ignored")
        try check(parse("v1.0.0", extra: ",\"prerelease\":true") == nil, "prerelease is ignored")
        try check(parse("nightly") == nil, "non-version tag is ignored")
        try check(AppReleaseCheck.release(fromJSON: Data("oops".utf8)) == nil, "invalid JSON is ignored")
        let now = Date()
        try check(AppReleaseCheck.isDue(lastCheck: nil, now: now), "first check is due")
        try check(!AppReleaseCheck.isDue(lastCheck: now.addingTimeInterval(-3600), now: now), "checked an hour ago")
        try check(AppReleaseCheck.isDue(lastCheck: now.addingTimeInterval(-86400), now: now), "checked a day ago")
        try check(AppReleaseCheck.isDue(lastCheck: now.addingTimeInterval(3600), now: now), "clock moved back")
    }
    private static func tryCurrent(_ text: String) -> Bool {
        (try? ClientUpdateInspection.cmsdl(exitCode: 0, output: text).isCurrent) == true
    }
}

private final class VerificationURLProtocol: URLProtocol {
    static var payloads: [String: Data] = [:]
    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }
    override func startLoading() {
        guard let url = request.url, let data = Self.payloads[url.path],
              let response = HTTPURLResponse(url: url, statusCode: 200, httpVersion: nil, headerFields: nil) else {
            client?.urlProtocol(self, didFailWithError: URLError(.resourceUnavailable)); return
        }
        client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
        client?.urlProtocol(self, didLoad: data)
        client?.urlProtocolDidFinishLoading(self)
    }
    override func stopLoading() { }
}

// MARK: - Update stage strip (docs/superpowers/specs/2026-12-13-update-stage-flow-design.md)

extension ReleaseTests {
    /// Feeds updates the way AppModel does and records every slot shown.
    private final class StageRecorder {
        var stages = ClientUpdateStages()
        var visited: [ClientUpdateSlot] = [.prepare]
        var sawProgress: Set<ClientUpdateSlot> = []
        var details: [String] = []
        var bars: Set<String> = []
        private var lastStatus = ""

        func feed(_ update: NxdlDownloadUpdate) throws {
            let before = stages.slot
            let routeBefore = stages.route
            switch update {
            case let .message(text):
                stages.noteToolLine(text)
            case let .progress(state):
                if state.statusMessage != lastStatus { stages.noteToolLine(state.statusMessage); lastStatus = state.statusMessage }
                stages.noteToolBar(state.overall)
            case let .stage(event):
                stages.apply(event)
            }
            if stages.route == routeBefore {
                try check(stages.slot >= before, "slot moved back from \(before) to \(stages.slot)")
            }
            try check(stages.slots.contains(stages.slot), "slot \(stages.slot) is not on the route")
            if visited.last != stages.slot { visited.append(stages.slot) }
            if stages.progress != nil { sawProgress.insert(stages.slot) }
            if details.last != stages.detail { details.append(stages.detail) }
            if let bar = stages.progress { bars.insert("\(bar.downloadedText)/\(bar.totalText)") }
        }

        func message(_ text: String) throws { try feed(.message(text)) }
        func event(_ event: ClientUpdateStageEvent) throws { try feed(.stage(event)) }

        func tool(_ fixture: String) throws {
            let url = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
                .appendingPathComponent("Fixtures/update-logs/\(fixture).ptylog")
            let raw = String(decoding: try Data(contentsOf: url), as: UTF8.self)
            let parser = NxdlOutputStreamParser()
            var index = raw.startIndex
            while index < raw.endIndex {
                let end = raw.index(index, offsetBy: 4096, limitedBy: raw.endIndex) ?? raw.endIndex
                for update in parser.ingest(String(raw[index..<end])) { try feed(update) }
                index = end
            }
            for update in parser.finish() { try feed(update) }
        }

        /// The app's own messages around a transactional run. They contain
        /// 驗證／套用／下載 and must not move the strip.
        func transactionalRun(route: ClientUpdateRoute, fixture: String, between: () throws -> Void = {}) throws {
            try message("正在查詢用戶端大小…")
            try message("正在建立安全更新副本；完成驗證後才會切換遊戲資料夾。")
            try event(.route(route, notice: nil))
            try message("正在執行更新工具…")
            try event(.toolStarted)
            try tool(fixture)
            try between()
            try event(.appStep(.confirm, "切換前逐檔確認更新副本"))
            try message("正在驗證更新後的遊戲檔案…")
            try event(.confirmProgress(done: 40, total: 100))
            try check(stages.progress?.fraction == 0.4, "final check shows its own progress")
            try event(.committed)
            try check(stages.isCommitted, "commit recorded")
        }
    }

    static func testUpdateStages() throws {
        // Spinner-less cmsdl patch bars are the current step's progress.
        let step = NxdlProgressParser.parseStepProgress("[=====>----------] 1.20 GiB/8.86 GiB (60.00 MiB/s, ETA 2m)")
        try check(step?.fraction ?? 0 > 0.13 && step?.etaText != nil, "spinner-less step bar parses")
        try check(NxdlProgressParser.parseStepProgress("    [=====>-----] 1.20 GiB/8.86 GiB (60.00 MiB/s, ETA 2m)    ") != nil,
                  "cmsdl indents the step bar")
        try check(NxdlProgressParser.parseStepProgress("  [==>----] 84.00 MiB/586.71 MiB ( 6.88 MiB/s) Data/Base.wz") == nil,
                  "per-file bar is not a step bar")
        try check(NxdlProgressParser.parseStepProgress("[=====>---]   1.20 MiB/  8.58 MiB ( 2.99 MiB/s)") == nil,
                  "bar without ETA is not a step bar")

        // Forward-only, app messages inert, stale bars cannot return.
        var stages = ClientUpdateStages()
        try check(stages.slots == [.prepare], "only 準備 before the route is known")
        stages.apply(.route(.maplePatch, notice: nil))
        stages.apply(.toolStarted)
        try check(stages.slot == .download, "R3 starts in 下載")
        let bar = NxdlProgressBarInfo(downloadedText: "1 GiB", totalText: "8.86 GiB", speedText: "60 MiB/s", etaText: "ETA 2m", elapsedText: nil, fraction: 0.11)
        stages.noteToolBar(bar)
        try check(stages.progress == bar, "download shows its bar")
        stages.noteToolLine("[progress] loading_patch")
        try check(stages.slot == .apply && stages.progress == nil, "apply starts without the download's bar")
        stages.noteToolBar(bar)
        try check(stages.progress == nil, "a stale copy of the last bar does not return")
        stages.noteToolLine("[progress] begin_download(idx=2, cnt=2, total=1)")
        try check(stages.slot == .apply && stages.detail == "下載修補檔 2/2", "a later patch download stays in 套用")
        for text in ["正在建立安全更新副本；完成驗證後才會切換遊戲資料夾。", "正在驗證更新後的遊戲檔案…",
                     "正在套用更新…", "latest version: V284; starting download.", "done: 0 downloaded"] {
            stages.noteToolLine(text)
            try check(stages.slot == .apply, "free text must not move the strip: \(text)")
        }
        stages.apply(.route(.mapleFullCheck, notice: "差異更新未完成，改為完整檢查；原安裝仍保留。"))
        try check(stages.slot == .prepare && stages.slots == [.prepare, .compare, .confirm] && stages.notice != nil,
                  "fallback redraws the strip for the new route, with a notice")
        stages.apply(.toolStarted)
        try check(stages.currentTitle == "比對並補齊", "full check runs in 比對並補齊")

        // Every captured route, replayed through the real parser.
        let r2 = StageRecorder()
        try r2.transactionalRun(route: .mapleFullCheck, fixture: "cms-full")
        try check(r2.visited == [.prepare, .compare, .confirm], "R2 slots: \(r2.visited)")
        try check(r2.sawProgress.contains(.compare), "R2 compare shows a percentage")
        try check(r2.details.contains("比對 V284 完整檔案（76.31 GB），缺少或損壞的會重新下載"), "R2 names version and size")

        let r3 = StageRecorder()
        try r3.transactionalRun(route: .maplePatch, fixture: "cms-r3")
        try check(r3.visited == [.prepare, .download, .apply, .confirm], "R3 slots: \(r3.visited)")
        try check(r3.sawProgress.isSuperset(of: [.download, .apply]), "R3 patch download and apply show a percentage")
        for label in ["確認修補路線：V282 → V284", "下載修補檔 1/1", "讀取修補檔：新增 84、更新 986、刪除 2 個檔案",
                      "檢查原有檔案：1 個需要修復", "修復損壞的檔案 1/1：ResMan.dll", "主程式小更新已套用", "已更新至 V284"] {
            try check(r3.details.contains(label), "R3 shows \(label): \(r3.details)")
        }
        try check(r3.bars.contains("1247/1247 個檔案"), "R3 counts the pre-patch file check to the end")

        let r4 = StageRecorder()
        try r4.transactionalRun(route: .mapleExecutable, fixture: "cms-exeonly") {
            try check(r4.stages.detail == "主程式保持不變", "R4 says the executable was kept: \(r4.stages.detail)")
        }
        try check(r4.visited == [.prepare, .download, .confirm], "R4 slots: \(r4.visited)")

        let r5 = StageRecorder()
        try r5.transactionalRun(route: .classicPatch, fixture: "nx-r5") {
            try r5.message("工具遇到未支援的差異指令，正在以相容解碼完成已驗證的修補檔…")
            try r5.event(.appStep(.apply, "以相容方式解碼修補檔"))
            try r5.event(.appStep(.apply, "比對官方完整清單"))
            try r5.event(.appStep(.apply, "正在補齊新增或變更檔案：Maplestory_Classic_Data/resources.assets"))
            try r5.message("官方清單同步完成：補齊 16 個檔案、下載 100 個已驗證物件。")
        }
        try check(r5.visited == [.prepare, .download, .apply, .confirm], "R5 slots: \(r5.visited)")
        try check(r5.details.contains("下載 39 個修補檔（205.29 MiB）"), "R5 names the patch count and size")
        try check(r5.details.contains("已套用 28 個修補檔，11 個改用相容解碼"), "R5 reports the decode fallback")

        let current = StageRecorder()
        try current.transactionalRun(route: .classicPatch, fixture: "nx-patch")
        try check(current.details.contains("已是最新版本，無需下載修補檔"), "R5 says when there is nothing to download")

        // Fill-in counts files and keeps its bar across files.
        var fill = ClientUpdateStages()
        fill.apply(.route(.classicPatch, notice: nil))
        fill.apply(.appStep(.apply, "比對官方完整清單"))
        fill.apply(.count(done: 3, total: 173, detail: "補齊新增或變更檔案：a.bundle"))
        fill.apply(.count(done: 4, total: 173, detail: "補齊新增或變更檔案：b.bundle"))
        try check(fill.slot == .apply && fill.detail == "補齊新增或變更檔案：b.bundle"
                  && fill.progress?.downloadedText == "4" && fill.progress?.totalText == "173 個檔案", "fill-in count")
        try check(r5.sawProgress.contains(.download), "R5 patch download shows a percentage")

        let r6 = StageRecorder()
        try r6.transactionalRun(route: .classicFull, fixture: "nx-full")
        try check(r6.visited == [.prepare, .download, .confirm], "R6 slots: \(r6.visited)")
        try check(r6.details.contains("下載 173 個檔案（3.19 GiB）"), "R6 names the file count and size")

        let r1 = StageRecorder()
        try r1.message("正在查詢用戶端大小…")
        try r1.event(.route(.freshInstall, notice: nil))
        try r1.event(.toolStarted)
        try r1.tool("cms-dl1")
        try check(r1.visited == [.prepare, .download], "R1 slots: \(r1.visited)")
        try check(r1.stages.detail == "已下載 10 個檔案", "R1 result: \(r1.stages.detail)")
    }
}
