# 0.10.0 候選版驗證紀錄

日期：2026-12-11（Asia/Taipei）；build 33

本版範圍：更名為 CitrusGate、一般模式介面改版、NexonPlug 連結檢查、深色模式按鈕對比。

## 正式版更新說明

### CitrusGate 0.10.0

- **更名為 CitrusGate**：本專案原名 Beanfun OTP。App 識別碼不變，既有設定、帳號選擇與 NexonPlug 連結會沿用。升級後請刪除舊的「Beanfun OTP.app」／「Beanfun OTP Legacy.app」，避免兩個同識別碼的 App 並存。
- **全新一般模式介面**：
  - 遊戲選擇會記住上次的遊戲，按 Return 即可繼續；⌘1–9 可直接選擇遊戲。
  - 啟動頁以步驟列與「啟動前檢查」卡片，顯示主程式、版本、登入連結與執行環境是否就緒。
  - 掃碼頁的 QR Code 外圈每秒倒數；到期時留在原畫面，按「重新產生」即可，不再跳出錯誤。
  - 帳號頁以單一主按鈕啟動，⌄ 選單可改用 Cyder、預設 App 或 GGM，並複製帳號與 OTP。
  - 經典版啟動後顯示確認提示。
- **更新進度依實際路線顯示**：只列出本次會經過的步驟（例如完整檢查為「準備・比對並補齊・確認並切換」，差分更新為「準備・下載・套用・確認並切換」），步驟只會往前，不再跳回先前階段。補丁下載、套用與最後的逐檔確認都會顯示百分比；差分失敗改走完整檢查時，畫面會明確標示。更新期間啟動頁按鈕顯示「正在更新…」。
- **NexonPlug 連結檢查**（Modern 與 Legacy）：偵測 `NexonPlug://` 連結被交給其他 App 或舊副本時，提示修復或刪除多餘副本。
- **深色模式**：主要按鈕改用亮色底與深色文字，提高可讀性。

Modern 支援 macOS 13 以上、Apple Silicon／Intel；Legacy 支援 macOS 10.12 以上、Intel，並包含更名與連結檢查，但沿用原本介面。內建下載工具需要 macOS 11 以上。

本段為待發布文案，不表示已建立 GitHub release。

## 發布檔名

自本版起，下載檔改為 `CitrusGate-0.10.0-macOS.zip` 與 `CitrusGate-Legacy-0.10.0-macOS.zip`。舊版說明中的 `Beanfun-OTP-…zip` 連結仍指向 0.9.1 以前的版本。

## 介面改版重點

- 視窗固定 480×660pt；內容延伸至標題列下方，「遊戲」返回鈕（⌘[）位於紅綠燈按鈕右側，「⋯」選單位於右上角。
- 一般模式的畫面切換為淡入淡出；進階模式維持原本的區塊式介面。
- QR Code 有效期 60 秒，倒數以到期時間計算，不受 2 秒輪詢間隔影響。
- 狀態列只在處理中、下載中，或結果與開啟時不同時出現，避免重複顯示。
- 更新步驟由 App 依更新路線決定，下載工具的輸出只更新進度與說明文字；設計與實測紀錄見 [更新步驟設計](superpowers/specs/2026-12-13-update-stage-flow-design.md)。

## 驗證

- `./test.sh`：ReleaseTests、CoreTests 48 項（移除已不適用的速度判斷測試）、WebTokenTests（Modern／Legacy）通過。ReleaseTests 以 2026-12-13 實際擷取的 nxdl／cmsdl 輸出（`Tests/Fixtures/update-logs/`）重播六種更新路線，確認步驟只往前且只經過該路線的步驟。
- `./build.sh`、`./build-legacy.sh`：開發建置（ad-hoc 簽章）通過，版本為 0.10.0 build 33。
- `./scripts/preview-ui.sh`：以合成資料產生所有一般模式狀態（首次／返回的遊戲選擇、就緒、已啟動、缺少環境、可更新、經典版已啟動、多帳號、QR 到期等），逐一目視檢查。
- 實機視窗量測為 480×660pt，與預覽一致。
- 實際使用：作者在實機上試用新介面，未發現問題。

發布前待辦：`./build.sh --release`、`./build-legacy.sh --release` 之 Developer ID 簽章、Apple 公證與 `./scripts/verify-release.sh` 驗證；建立 ZIP 與 `SHA256SUMS.txt`。

## 已知限制

- Legacy 未套用新介面。
- 未以 VoiceOver 或完整鍵盤操作逐頁檢查新介面。
- 改版提案中的左右推移轉場未實作，目前為淡入淡出。
- 多段補丁鏈、經典版差分全部成功、主程式實際被替換，以及差分失敗改走完整檢查等路線尚未以真實輸出擷取；步驟只往前的規則應可涵蓋，但屬推論。
- 首次安裝（資料夾尚不存在）沒有 App 端的最後逐檔確認，步驟為「準備・下載」。
- 快取資料夾名稱維持「Beanfun OTP」／「Beanfun OTP Legacy」，以沿用既有資料。
