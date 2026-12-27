# 0.11.0 發布與驗證紀錄

日期：2026-12-27（Asia/Taipei）；build 34；2026-12-27 正式發布

本版範圍：新楓之谷網頁啟動（`gamaniagames://`）。

## 正式版更新說明

### CitrusGate 0.11.0

- **從 Beanfun 網頁直接啟動新楓之谷**（Modern，選用）：在新楓之谷的「啟動前檢查」按「改由 CitrusGate 處理」後，按下 Beanfun 網頁的啟動按鈕，就會由 CitrusGate 取得 OTP 並開啟遊戲，不需安裝 Games Manager。
  - CitrusGate 不會自行接管連結；若 macOS 先把連結交過來，會先詢問。
  - 可在同一處隨時交還給 Cyder。
  - 目前只支援新楓之谷；其他遊戲的連結會顯示說明，不會啟動。
  - 若 CitrusGate 是由網頁連結開啟的，遊戲啟動後會自動結束。
- **「透過橘子遊戲管理器」改為直接指定 Cyder**（Modern 與 Legacy）：避免連結繞回 CitrusGate；此方式需要安裝 Cyder 正式版。

Modern 支援 macOS 13 以上、Apple Silicon／Intel；Legacy 支援 macOS 10.12 以上、Intel，不接收網頁啟動連結。內建下載工具需要 macOS 11 以上。

GitHub release：[v0.11.0](https://github.com/dspp779/CitrusGate/releases/tag/v0.11.0)。

## 驗證

- `./test.sh`：ReleaseTests、CoreTests 54 項、WebTokenTests（Modern／Legacy）通過。
- 作者以真實 Beanfun 連結實測：CitrusGate 關閉與已開啟時，皆能啟動新楓之谷並登入。
- 修正網頁啟動詢問視窗可能讓 App 停止回應的問題（僅出現在開發版），並以修正前後的 App 對照確認。

## 正式建置

- 2026-12-27 執行 `./build.sh --release`、`./build-legacy.sh --release`：兩版皆以 Developer ID 簽章、通過 Apple 公證並附加公證票證，版本為 0.11.0 build 34。
- `./scripts/verify-release.sh`：兩版皆通過；解壓 ZIP 後的 App 也通過。
- 發布檔與 SHA-256：

  | 檔案 | SHA-256 |
  | --- | --- |
  | `CitrusGate-0.11.0-macOS.zip` | `ffb33182996a7af077538b37178995fc2dcee7aade74f7073c08f31b3b421132` |
  | `CitrusGate-Legacy-0.11.0-macOS.zip` | `2c3419083aa948460c9ab510de327e2dddd951da29c2f5b89ef499439f8b9904` |

## 已知限制

- 「改由 CitrusGate 處理」與「交還給 Cyder」尚未逐項實機驗證。
- 已使用過的票券只在 App 執行期間記住；重複啟動時請重新整理 Beanfun 網頁。
