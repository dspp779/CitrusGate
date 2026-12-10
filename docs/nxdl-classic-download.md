# nxdl 與經典版下載／更新

最後更新：2026-12-10

Beanfun OTP 以子行程執行固定版本的官方上游工具；不內嵌 nxdl 原始碼。

| 項目 | 值 |
| --- | --- |
| 上游版本 | `v0.1.3-prerelease1`（預發行版） |
| 二進位 | `nxdl_darwin`，arm64 + x86_64 |
| SHA-256 | `0f9d66f337e9b546af8bd339b8ab6c681d54c4667171fde0df9d89b35fe0373d` |
| 遊戲別名 | `tms_cw` |
| 主程式 | `Maplestory_Classic.exe` |
| 工具最低系統 | macOS 11.0（已檢查兩個架構的 Mach-O） |

來源：[release](https://github.com/HikariCalyx/nxdl/releases/tag/v0.1.3-prerelease1)。每次重用／下載快取都驗證 SHA-256；不自動追蹤 latest。

prerelease1 相對 prerelease9 只修改 NXL 下載路線（`nxl.rs`、`resume.rs`、`cli.rs`）的續傳；經典版使用的 NGM 路線（`ngm.rs`）未變，仍不支援差分指令 `0x00`、`0x08`、`0x18`，App 的相容解碼仍是必要的。

## 路徑問題

上游 prerelease5 已加入 `relpath`，在解碼 manifest 與寫入檔案時統一 Windows 分隔符號。[上游修正](https://github.com/HikariCalyx/nxdl/blob/v0.1.2-prerelease5/src/relpath.rs)

新版不再於每次下載結束後掃描並搬移整棵目錄。一般模式「更多選項 → 修復舊版下載路徑」保留手動相容修復：拒絕穿越路徑、磁碟代號、符號連結逸出與既有目標衝突，不刪除或覆寫衝突檔案。沒有錯誤檔名時為 no-op。

## 差分更新邊界

```sh
nxdl_darwin tms_cw --check --json
nxdl_darwin tms_cw --download /path/to/client
nxdl_darwin tms_cw --patch /path/to/client
```

- 新下載成功後，上游寫入 `2982.manifest.hash`。
- 舊安裝沒有有效 marker 時，App 選擇完整下載，不能從檔案大小猜測來源版本。
- 有有效 marker 才提供差分路線。marker 支援上游實際使用的 32 字元雜湊；也接受 40／64 字元十六進位。
- marker 與遠端相同代表版本紀錄一致，不代表每個檔案經過完整性檢查；介面不再宣稱「檔案完整且已是最新」。
- 差分失敗時明確顯示改走完整檔案修復；兩種路線均在私人副本處理，完成目標物件校驗後才切換安裝。
- 取消保留原安裝並清除私人副本。重試從乾淨來源重新開始，可能重新下載補丁或完整檔案。

## 進度、空間與相容性

使用 PTY 擷取 indicatif；單一序列讀取流程處理 ANSI、換行、UTF-8 分段與程序結束，避免輸出讀取競爭。OSC 9;4 不作為下載總量來源。

既有目錄的磁碟檢查保守預留兩份完整大小，以涵蓋私人副本及補丁展開暫存；補丁路線再加下載量（未知時採完整大小）。APFS 共享複製通常使用較少空間。預留不是實際網路下載量，另加至少 1 GiB 安全空間。

Legacy 在 macOS 10.12–10.15 仍可登入；新版下載器本身要求 macOS 11，較舊系統會收到明確說明。

2026-10-29 已在隔離副本完成 173 個檔案、3,421,949,015 bytes 的完整下載，確認零反斜線檔名、marker 正確寫入，並實測同版本差分 no-op、缺少／無效 marker 的失敗邊界。現已另完成官方歷史 1.10.0→1.13.1 真實跨版本差分。

另已從官方舊版清單重建完整舊客戶端，實測差分不可用時的完整更新替代路線、直接完整修復，以及實際下載取消／恢復。真實工具的合成套用中斷測試重現了直接重套差分可能誤報成功的風險；新版透過私人副本及提交前驗證處理。完整證據與限制見 [D 驗證紀錄](differential-update-validation.md)。

## 官方歷史差分的相容處理

已從官方清單驗證來源 `9ae5648c8ec84da1ac5d6d94c8993b68`（1.10.0），透過 HTTP 200 的差分清單更新至 `457e2f2938a243aba86bb472828d6fb8`（1.13.1）。App 一般操作仍選擇官方目前版本，歷史目標僅供內部實測。

真實補丁遇到 nxdl prerelease9 未支援的 `0x18`，App 以經界限檢查的相容解碼完成；補丁物件先校驗 SHA-1，使用未修改的來源檔。官方 25 項差分未涵蓋所有目標檔案，後續補齊／修復 33 檔、373 個物件，全部目標物件通過 SHA-1 才提交。官方 binary 固定值未修改。

實際下載、檔案套用及物件同步三階段均完成取消／重試；每次原來源逐檔 SHA-256 不變。這條已驗證路線不保證所有歷史版本配對可用；差分不可用時仍走完整檔案修復。詳見 [D 驗證紀錄](differential-update-validation.md)。
