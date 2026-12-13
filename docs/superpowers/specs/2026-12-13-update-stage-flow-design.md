# Update Stage Flow and Condition Checks Design

Date: 2026-12-13

Status: implemented in 0.10.0 (`ClientUpdateStages` in `Sources/NxdlDownloader.swift`; replay tests in `Tests/ReleaseTests.swift`). C1's volume-root check, C17 and the R1 final check remain follow-ups.

## Goal

The update sheet's stage strip (準備／檢查／下載／套用／完成, added in 0.10.0) must never move backwards, and each stage name must describe what is really happening. Today the stage is guessed from keywords in whatever text passes by, so it jumps around (user report: 下載 → 檢查 during 「檢查與更新」 on 新楓之谷).

This spec covers:

1. What nxdl and cmsdl actually print on each route, measured with the pinned binaries.
2. A stage model the app owns, per route, with a single forward-only rule.
3. The condition checks before, during and after a run, and what the user sees for each.
4. The tests that keep it that way.

It covers the Modern app. Legacy shares `NxdlDownloadProgressState.notePhase`, so the parser fix reaches it too; the Legacy section says what changes there in each phase.

## Evidence: what the tools print

Captured on 2026-12-13 under a PTY (`TERM=xterm-256color`, the same setup as `runDownload`). Binaries:

- cmsdl 0.3.2, SHA-256 `adc39013…91ed`.
- nxdl 0.1.3-prerelease1, SHA-256 `0f9d66f3…373d`. Both match the hashes pinned in the code.

All writes went to a scratch folder or to copy-on-write clones of the user's installs. The real installs were only read, by `--upgrade-path-check`.

| Run | Command (app route) | What it printed | Time |
| --- | --- | --- | --- |
| cmsdl fresh, 10 files | `tms --download DIR --no-gui --filter=…` | Header lines, `Filter applied: 10 / 1334`, then one overall bar (`⠁ [hh:mm:ss] [bar] x/y (speed, ETA)`) plus per-file bars, then `done: 10 downloaded, 0 already up to date, 0 failed.` | 1.7 s |
| cmsdl same 10 files again | same | Same shape. The overall bar stopped at 13.61/112.70 MiB; `done: 0 downloaded, 10 already up to date` | <1 s |
| cmsdl, 3 of 10 damaged (in-place bytes, truncated, deleted) | same | Same shape; `done: 3 downloaded, 7 already up to date`. Damage is found by content hash, not size. | <1 s |
| **cmsdl full check of intact 76 GB V284 install** (「檢查與更新」, and fallback full repair) | `tms --download DIR --no-gui` | Header, `MapleStory.exe: already up to date; keeping the existing file.`, **one overall bar 0 → 75.75 of 76.13 GiB at up to 1.36 GiB/s**, `done: 0 downloaded, 1333 already up to date, 0 failed.` **No text says "verify" or "check".** | 60 s |
| cmsdl upgrade check (real install, read-only) | `tms --upgrade-path-check latest DIR -v` | `current version: 284`, `target version: 284`, `patches needed: 0 (0 B)`, `minor patch: V284 ExePatch.dat (186.83 MiB)`, exit 0 | 3 s |
| cmsdl executable-only (same base) | `tms --download DIR --filter=MapleStory.exe --no-gui` | `MapleStory.exe: already up to date; keeping the existing file.`; overall bar `0 B/0 B`; `done: 0 downloaded, 0 already up to date` | <1 s |
| cmsdl patch to latest, same base + minor | `tms --patch latest DIR --no-gui` | `latest TMS version: 284`, `current client version: 284`, `[progress] scanning`, `Update Minor Patch (V284): checking for ExePatch.dat...`, `[progress] minor_patch(V284, total=195907968)`, a bar without spinner (`[bar] x/186.83 MiB (speed, ETA)`), `Update Minor Patch (V284): MapleStory.exe updated.` | 2 s |
| nxdl check | `tms_cw --check --json` | One JSON line: 173 files, 3,422,077,587 bytes | 1 s |
| nxdl patch, already current | `tms_cw --patch DIR` | `nxdl v…`, `--patch (NGM)`, `target_path = …`, three manifest-hash lines, `Client is already at the target version — nothing to do.` | 1 s |
| **cmsdl patch V282 → V284** (clone of the retained historical V282 client; 8.86 GiB real download) | `tms --patch latest DIR --no-gui` | `[progress] scanning`, `trying patch: 282 -> 284 (…)`, `[progress] installing(282, 284)`, `[progress] begin_download(idx=1, cnt=1, total=9509150714)`, a **spinner-less** bar to 8.86 GiB, `applying 00282to00284.patch...`, `[progress] loading_patch`, `patch plan: 84 create, 986 rebuild, 2 delete (76.02 GiB total)`, `[progress] begin_verify(1247)` + 1247 `ok <file>` lines, `pre-validate fail: ResMan.dll`, `[progress] planning`, `[progress] begin_apply(files=1070, bytes=81620570582)`, a spinner-less bar to 76.02 GiB, `committing 2 deferred file(s)...`, `[progress] begin_repair(total=1, …)`, `[progress] repair_progress(1/1, ResMan.dll, …)`, `[progress] minor_patch(V284, total=195907968)`, a bar to 186.83 MiB, `Update Minor Patch (V284): MapleStory.exe updated.`, `patching successful: now at version 284.` | 5 min |
| **nxdl Classic patch af9e… → c228…** (clone of the retained historical client) | `tms_cw --patch DIR` | Manifest-hash lines, `Patch manifest loaded: 39 file(s) to patch (205.29 MiB compressed).`, overall bar to 205.29 MiB at ~16 MiB/s, `Done: 39 patch file(s) downloaded, 0 failed.`, then **no bar while applying**, `Patched: 28 file(s) applied, 11 failed.`, per-file `unknown patch opcode 0x08/0x18`, exit 1. This is the case where the app's compatibility decoder takes over (C11). | 25 s |
| **nxdl full download over intact 3.2 GB install** | `tms_cw --download DIR` | `Game:`, `Manifest URL:`, `Manifest loaded: 173 file(s), 3.19 GiB total.`, `After filtering: …`, overall bar to 3.19/3.19 GiB at ~100 MiB/s, `Done: 173 downloaded …`, `Saved manifest hash to: …`. **It re-downloads everything**; no "already present and verified" lines appear in this version. | 41 s |

The cmsdl binary also contains `[progress] purging`, `verify_progress(`, `apply_progress(` and `extracting(`, which none of these runs printed.

nxdl's patch route prints text such as `Patching:`, `Patched:`, `verified existing`, `… file(s) already patched in a previous run.`, `Moving any remaining patched files into appdata` and `failed to apply …`. It has no `[progress]` markers.

The app's own final check (`verifyUpdatedClient`) hashes every manifest file. Single-threaded SHA-256 measured 2.1 GiB/s on warm cache, so 76 GiB takes roughly 36 s warm and longer cold. It currently shows no progress at all.

### Findings that drive the design

- **F1. cmsdl `--download` is check and download in one pass.** Bytes already on disk and bytes fetched move the same overall bar, so nothing in the output separates the two. Only speed hints at it (GiB/s = local). The `done:` line gives the split afterwards.
- **F2. Bars do not reach 100%.** The last frame before `done:` was 75.75/76.13 GiB and 13.61/112.70 MiB. A stage must be marked complete by its end event, not by its bar.
- **F3. nxdl `--download` over an existing install really downloads**, at network speed. For Classic, "download" is the honest word.
- **F4. cmsdl's patch route has structured `[progress]` markers; nothing else does.** Text matching must be limited to those markers plus a few exact nxdl phrases, never free text.
- **F7. cmsdl checks after it downloads.** On the patch route `begin_verify` (pre-patch check of the old files) comes after the patch download. A 檢查 slot before 下載 would run backwards on every real patch.
- **F8. The longest steps show no percentage today.** cmsdl's patch download (8.86 GiB), apply (76.02 GiB) and minor update use a bar without the spinner and elapsed time. Confirmed in `NxdlOutputStreamParser.updateForLine`: such a line is neither an overall bar (`parseOverallProgress` requires `[hh:mm:ss]`) nor a file bar (`parseFileProgress` requires indentation and a file name). It falls through to `formatProgressLine` and is sent as a `.message("下載中：0 B / 76.02 GiB（…）")`. So `overall` stays nil, the sheet shows stripes for minutes, and the word 下載中 moves the strip to 下載 even while applying. The parser must turn a spinner-less bar into the current step's progress, not a message.
- **F6. Two copies of the state fight.** `.message` updates mutate `AppModel`'s copy; each `.progress` replaces it with the tool tracker's copy, which starts again at 準備. That is the 套用 → 準備 jump in the Classic replay.
- **F5. The app's own messages contain stage keywords.** "正在建立安全更新副本；完成**驗證**後才會切換遊戲資料夾。" is read as 檢查. "正在驗證更新後的遊戲檔案…" turns the app's own final check (`.finishing`) back into 檢查 (`AppModel.swift:1429` re-runs `notePhase` on every progress update). "正在**套用**更新…" is read as 套用 before anything has downloaded.

### What the user saw, reproduced

「檢查與更新」 is a deep update, so it takes the full-check route. Replaying the captured 76 GB log through the app's real `NxdlOutputStreamParser` and the same update closure `AppModel` uses (a scratch harness compiled against `Sources/`) gives exactly the two screenshots:

```
stage 1 準備  heading「準備」          <- start
stage 2 檢查  heading「檢查檔案」      <- app: 正在建立安全更新副本；完成驗證後才會切換遊戲資料夾。
stage 3 下載  heading「下載」 0%       <- tool: first overall bar
stage 3 下載  heading「檢查檔案完整性」 4% <- tool: bar at 1.01 GiB/s          (screenshot 1)
stage 5 完成  heading「完成檢查」      <- tool: done: 0 downloaded, 1333 already up to date
stage 2 檢查  heading「檢查檔案」      <- app: 正在驗證更新後的遊戲檔案…   (screenshot 2)
```

The Classic patch route is worse:

```
準備 → 檢查 (safe-copy message) → 套用 (正在套用更新…) → 準備 (nxdl's first line resets to the tracker's own state)
→ 下載 (patch bar) → 完成 (Done: … downloaded) → 檢查 (app fill-in) → 下載 (fill-in objects) → 檢查 (app final check)
```

The real V282 → V284 patch (R3) goes 準備 → 檢查 → 套用 → 檢查 → 下載 → 套用 → 檢查 → 套用 → 下載 → 套用 → 下載 → 套用 → 檢查, with stripes the whole time (F8).

The other routes, replayed the same way:

- **R4** executable only: 準備 → 檢查 → 下載 → 完成 → 檢查.
- **R6** Classic full: 準備 → 檢查 → 準備 → 下載 → 完成 → 檢查.
- **R1** fresh install: 準備 → 下載 → 完成. This is the only route that does not move backwards; it has no app-side final check.

**Every route with a private copy ends by jumping back to 檢查**, because of the final-check message (F5).

Step by step for the user's run:

1. The safe-copy message contains 驗證, so the strip went to 檢查 (stripes).
2. cmsdl's header line "…starting download." matched `notePhase`'s "starting download" rule and moved the strip to 下載, ticking 檢查 though only the app's message had touched it. Once the overall bar ran at GiB/s, the heading switched to 檢查檔案完整性 (screenshot 1, 下載 segment).
3. cmsdl printed `done:`, and the strip went to 完成.
4. The app's final check sent "正在驗證更新後的遊戲檔案…". `notePhase` matched 驗證 and moved the strip back to 檢查, clearing the percentage (screenshot 2). That state lasts for the whole 76 GiB hash.

## Stage model

### Stages

Five fixed slots. Their labels depend on the route; a route can skip a slot.

| Slot | Default label | Meaning |
| --- | --- | --- |
| 1 | 準備 | Tool binary, update route, size, disk space, safe copy. |
| 2 | 比對並補齊 | R2 only: cmsdl compares the existing files and re-downloads what is missing or damaged, in one pass (F1). Replaces the old 檢查 slot, which no route uses on its own (F7). |
| 3 | 下載 | Fetch files or patches from the network. |
| 4 | 套用 | Apply patches, the minor update, the old-file check before applying, repair, or fill-in from the full list. |
| 5 | 確認並切換 | App-side hash of every required file in the private copy, then the atomic switch. |

**The last slot is renamed from 完成 to 確認並切換.** On R2 the tool has just compared the same 76 GiB, so a second "check" would read as repeating itself (the user's complaint). This slot's sub-label says why it is different: "切換前逐檔確認更新副本 12.3 / 76.1 GiB". It shows a ✓ only after `transaction.commit` succeeds. The finished state is the sheet closing plus the outcome message on the launch pad.

### Routes

The strip shows only the slots the route uses, so nothing gets a ✓ without having run. The route must therefore be known before the strip appears:

- **Predicate is "folder exists", not "installed".** `downloadClient` uses a transaction whenever the folder exists or the operation is `.patch`. A retry after a cancelled first install (folder exists, partial files) is R2/R6, not R1.
- **R3 versus R4 is decided after the safe copy, before the tool starts.** `executableOnly` is computed inside `runTransactionalUpdate` on the private copy, which is part of 準備. The route event is sent right after it, before the tool launches, so no slot past 準備 is ever shown without a route.
- Until the route is set, the sheet shows only the 準備 slot with "正在確認更新路線…"; the full strip appears once it is.

| Route | When | Slots shown | Tool |
| --- | --- | --- | --- |
| **R1 Fresh install** | Folder does not exist | 準備 · 下載 | cmsdl/nxdl `--download` straight into the folder. There is no app-side check or switch today; the tools hash each file as they write it. Adding 確認並切換 to R1 is a separate decision (see follow-ups). |
| **R2 MapleStory full check** | Folder exists and: 「檢查與更新」, `--upgrade-path-check` exit 1/2/3, or fallback | 準備 · 比對並補齊 · 確認並切換 | `tms --download` over the private copy |
| **R3 MapleStory patch** | Plan `.patch`, Base.wz differs | 準備 · 下載 · 套用 · 確認並切換 | `tms --patch latest` (cmsdl checks the old files inside 套用, F7) |
| **R4 MapleStory executable only** | Plan `.patch`, Base.wz current | 準備 · 主程式 · 確認並切換 | `tms --download --filter=MapleStory.exe` |
| **R5 Classic patch** | Plan `.patch` | 準備 · 下載 · 套用 · 確認並切換 | `tms_cw --patch`, then app compatibility decode and fill-in from the full list |
| **R6 Classic full** | Folder exists, plan `.download` | 準備 · 下載 · 確認並切換 | `tms_cw --download` (re-downloads everything, F3) |

R2 uses one merged slot, **比對並補齊**, because of F1: the tool does both at once and we cannot tell them apart while it runs.

- The sub-label is fixed: "比對既有檔案，缺少或損壞的會重新下載". **No speed heuristic.** The 10-file check ran at about 110 MiB/s against a 74 MiB/s real download, and exFAT or HDD volumes blur that further, so a threshold would be the same kind of guess that caused this bug.
- The bar shows bytes processed, without speed or ETA.
- After `done:`, the sub-label becomes the tool's split: "已比對 1333 個檔案，重新下載 0 個".

R4's slot is called **主程式**, not 主程式更新, because the run can keep the executable unchanged. Its end sub-label says what happened: "主程式已更新", "已保留遊戲自行更新的主程式" or "主程式已是最新". These come from the existing `minorInstalled` / `executableRetained` / `noMinorPublished` flags.

### The forward-only rule

1. **One owner.** `ClientUpdateStages` (new, in the downloader layer) holds the route, the current slot and the sub-step text. `AppModel` stops calling `notePhase` on messages (`AppModel.swift:1427` and `:1429` are removed). `NxdlProgressTracker` reports events, not phases.
2. **Advance only.** `advance(to:)` ignores any slot at or before the current one, and logs the attempt in debug builds.
3. **App boundaries move slots; tool markers only refine.** The slot changes at these points, each a call in `runTransactionalUpdate` or `runDownload`:
   - Tool binary ready, route and size known, safe copy made → slot 1 done.
   - Tool process launched → first tool slot of the route. This is the only way into it; rule 4's markers refine the sub-label and can only move to a later slot.
   - Tool exits 0 → its last slot done.
   - Classic fill-in starts → stays in 套用, sub-step 補齊檔案.
   - `verifyUpdatedClient` starts → 確認並切換.
   - Commit succeeds → 確認並切換 ✓.
4. **Tool markers that may advance within a tool run.** Only these, matched exactly; nothing else in tool or app text moves the slot.
   - **R3 (cmsdl `--patch`)**, anchored regex on `^\[progress\] name`:
     - `scanning`, `installing` → no slot change; sub-label "確認修補路線". They come before the download.
     - `begin_download` → 下載, sub-label "下載修補檔 1/1".
     - `loading_patch` → 套用. Then sub-steps only: `begin_verify` "檢查原有檔案", `planning` "規劃套用", `begin_apply` "套用修補檔", `begin_repair` / `repair_progress` "修復 1 個檔案", `minor_patch` "下載並套用主程式小更新", `purging` "清理舊檔".
     - This order matches the real V282 → V284 run. The repair download and the minor-update download stay in 套用; they are not a return to 下載.
   - **R5 (nxdl `--patch`)**, which has no markers:
     - The first overall bar → sub-label "下載修補檔" (already in 下載 since launch).
     - `^Done: \d+ patch file\(s\) downloaded` → 套用, sub-label "正在套用修補檔" with stripes, because nxdl prints no bar while applying.
     - `^Patched: ` ends the tool's part.
     - The app's compatibility decode and fill-in stay in 套用, with sub-steps "相容解碼" and "補齊檔案 12 / 100 個物件".
   - Every other route has one tool slot. The tool's output only updates its bar and sub-label.
5. **Route change is the one visible restart.** A patch that fails and falls back to full repair (`差異更新未完成，改用完整檔案修復`) switches the route to R2/R6. The strip redraws with the new route's slots, and a notice line reads "差異更新未完成，改為完整檢查；原安裝仍保留。" The strip never silently moves back.

### Progress inside a slot

- Spinner-less bars (`[bar] x/y (speed, ETA)` without `[hh:mm:ss]`) count as the current step's bar (F8), so the patch download and apply show a percentage.
- A percentage shows only while a determinate bar is active **for the current slot**. On a slot change the bar resets to that slot's own measure. It never carries over from the previous slot.
- A slot's end event fills its segment to 100% (F2). The number is not shown after the tool exits.
- Speed and ETA are hidden in 比對並補齊 and 確認並切換, where they describe disk reads, not network.
- **確認並切換 gets real progress**: `verifyUpdatedClient` reports bytes hashed / total bytes every 250 ms. The sub-label is "切換前逐檔確認更新副本 12.3 / 76.1 GiB".
- A bar total of `0 B` (R4 when the executable is kept) is shown as indeterminate, not 0%.

### Surrounding UI

- The launch-pad dock shows **正在更新…** while `isDownloadingGameClient` is true (today it says 正在準備登入…, `StandardViews.swift:388`).
- The status line under the sheet repeats the current slot's sub-label only, not raw tool text.
- The cancel footnote stays: "取消會保留既有安裝；重試可能重新下載。"

## Condition checks

Each check has a fixed slot and outcome. "Stop" means no tool was started or the transaction is discarded. The original install is untouched in every stop case.

| # | Condition | Where checked | Slot | User sees |
| --- | --- | --- | --- | --- |
| C1 | Game folder not writable (today's only check). Volume root gives a vague "無法建立更新鎖定檔" later (0.9.1 known limitation); move that check here. | `LaunchPreflight.destinationProblem` | 準備 | Stop. Specific reason, plus 更換位置… |
| C2 | Tool binary missing or hash mismatch | `ensureBinary` + `NxdlBinaryIntegrity` | 準備 | Re-download the tool once. If the hash still fails, stop with "下載工具驗證失敗". |
| C3 | Update server unreachable (cmsdl exit 100, HTTP failure) | `inspectClient` / `probeTotalSize` | 準備 | Stop: "無法連線至更新伺服器，請稍後重試。" |
| C4 | Local version newer than server (cmsdl exit 4) | `inspectClient` | 準備 | Stop: "本機版本比伺服器目標新，已停止以避免降版。" |
| C5 | Target only on QA manifest | `preReleasePlan`, `published in the qa manifest` | 準備 | Stop: "新版本尚未正式發布". Not an error tone. |
| C6 | No patch route, or patch larger than full, or version unreadable (exit 1/2/3) | `ClientUpdateInspection.cmsdl` | 準備 | Route R2. The detail line gives the reason. |
| C7 | Not enough disk space for copy + data | `DiskSpaceGate.updateReserve` (2 × client + patch, about 161 GB for V282 → V284; the real run grew disk use by about 77 GiB on APFS) | 準備 | Dialog with required and free space. Cancel keeps the install. |
| C8 | Abandoned transaction from an earlier crash | `reclaimAbandoned` | 準備 | Silent restore before anything else; logged. |
| C9 | User cancels | any | current | Process terminated, transaction discarded. Sheet shows 正在取消… then closes; message "已取消，既有遊戲檔案已保留". |
| C10 | Tool exits non-zero | `runDownload` | current | Patch routes fall back once to full (route change, rule 5). Full routes stop with the tool's last meaningful line. |
| C11 | Unknown NGM patch opcode (Classic) | `unsupportedPatchOpcode` | 套用 | Sub-step "相容解碼". If that fails, route change to R6. |
| C12 | Minor update not confirmed (`warning:` with patch/exe) | `runDownload` | 套用 | Stop: "主程式小更新尚未確認完成…已保留既有遊戲檔案。" |
| C13 | Final hash mismatch or missing file | `verifyUpdatedClient` | 確認並切換 | Stop and discard: "更新後檔案未通過完整性檢查：<path>". Offer 完整檢查 (R2/R6). |
| C14 | Classic marker not at server target after run | `verifyUpdatedClient` | 確認並切換 | Stop: "更新尚未到達伺服器目標版本". |
| C15 | Commit (directory exchange) fails | `transaction.commit` | 確認並切換 | Stop. The original stays in place; the error names the volume. |
| C16 | Original install changed while the update ran (game or launcher wrote to it) | `ClientUpdateTransaction` before exchange | 確認並切換 | Stop: "更新期間原安裝已被其他程式修改，已停止切換。請關閉遊戲後重試。" (exists today) |
| C17 | Game running when the update starts | **Deferred.** The game runs inside Wine, Cyder or CrossOver, so there is no reliable process to look for yet. C16 already protects the install. | — | — |

C1 gains the volume-root case and C17 is deferred; the others exist today. This spec only fixes which slot each one belongs to and keeps them from moving the strip.

## Still unobserved

Forward-only should absorb all of these. That is reasoning, not a capture.

- A multi-patch chain (`begin_download(idx=1, cnt=2…)`): whether cmsdl downloads all patches before applying, or alternates. If it alternates, 下載 and 套用 repeat; the strip must stay in 套用 and show "下載修補檔 2/2" as a sub-step.
- R5's success path (no unknown opcodes), where nxdl's `Patched:` line ends with 0 failed.
- R4 when the executable is replaced, not kept.
- The patch-fail → full-repair route change (rule 5), on either tool.

## Testing

- **Replay fixtures.** The captured PTY logs are in `Tests/Fixtures/update-logs/` (paths replaced with `GAME`): `cms-dl1`, `cms-dl3`, `cms-full`, `cms-exeonly`, `cms-patch`, `cms-r3`, `nx-patch`, `nx-full`, `nx-r5`. A test per route feeds them through `NxdlOutputStreamParser` + `ClientUpdateStages` and asserts:
  - the slot sequence is non-decreasing;
  - it matches the route's expected list, e.g. R2: 準備, 比對並補齊, 確認並切換;
  - no slot shows ✓ without having been entered.
- **Keyword traps.** Feed the app's own messages (safe copy, 正在套用更新…, 正在驗證更新後的遊戲檔案…) and assert no slot change.
- **Route change.** Simulate patch failure → full repair: the route switches to R2 once, and the notice is set.
- **Bars short of 100%.** Final frame 75.75/76.13 then `done:` → slot shows complete.
- **Verification progress.** `verifyUpdatedClient` on a fixture folder reports a monotonic byte count that ends at the total.
- **UI preview states.** `fresh` (R1), `compare` (R2), `update` and `minor` (R3), `classic-apply` (R5), `verifying` (確認並切換 with progress), `fallback` (route-change notice) and `cancelling`. R4 and R6 have no preview of their own; their slots are a subset of R3's.

## Legacy

Legacy calls the shared `notePhase`, so any parser change reaches it in the same release.

- **Minimal phase:** Legacy keeps its window. Its bar clears only on the slot changes `ClientUpdateStages` reports. Spinner-less bars now show a percentage there too (F8).
- **Full phase:** as below.

Legacy's `ClassicDownloadProgressWindow` has no stage strip. It uses the guessed phase in two places: to decide when to clear the bar on a `.message` (`ClassicDownloadProgressWindow.swift:56-61`), and as a fallback label when the status text is empty (`:67`). After this change:

- It clears the bar when `ClientUpdateStages` reports a slot change, instead of on keyword matches.
- The fallback label uses the slot's sub-label.
- `build-legacy.sh` and the WebToken Legacy tests must still pass.

## Phasing

**Decision (2026-12-13): the full design ships in 0.10.0**, which had not been released. The notes below record the options as they were weighed.

0.10.0 introduced the stage strip, and `release-0.10.0.md` and the README describe it as 準備／檢查／下載／套用／完成. Two options:

- **Minimal fix for 0.10.0.** Five fixed slots: 準備 · 比對並補齊 · 下載 · 套用 · 確認並切換. Slots a route does not use show dimmed with no ✓ (R2 dims 下載 and 套用; R4 runs in 下載, labelled 主程式, and dims 套用; R1 and R6 dim 套用; every route except R2 dims 比對並補齊). Single owner, forward-only, keyword matching removed from app messages (F5, F6), R3/R5 tool triggers in the observed order, spinner-less bars parsed as progress (F8), real progress for the final check, last slot renamed 確認並切換, dock label 正在更新…. The five fixed slots stay, and skipped slots show as dimmed instead of ✓. The release notes and README wording for the stages need updating.
- **Full design in 0.10.1.** Per-route slot lists, R2's merged slot, R3/R4 decided in planning, the Legacy change, and the fixture tests for every route.

## Out of scope / follow-ups
- R1 (fresh install) has no app-side final check or atomic switch. Adding one would make R1 match the other routes.
- Splitting R2 into separate check and download passes would need an upstream cmsdl flag (for example a verify-only mode). Worth asking upstream; not required here.
- nxdl `--download` re-downloading intact Classic files (F3) costs about 3.2 GB per full repair. A local pre-check against the NGM object hashes could skip that, but it is a separate change.
