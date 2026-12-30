# CitrusGate App 更新

這裡說明 CitrusGate 本身的更新，不是遊戲用戶端的更新。

## 使用者看到的行為

| | Modern | Legacy |
| --- | --- | --- |
| 檢查 | 預設每天一次，也可從選單手動檢查 | 預設每天一次，也可從選單手動檢查 |
| 有新版時 | 顯示更新內容，按「安裝更新項目」下載，再按「安裝並重新啟動」 | 顯示提示，前往 GitHub 下載頁自行更新 |
| 自動安裝 | 可選；預設關閉。開啟後在背景下載，結束 App 時安裝 | 不支援 |
| 設定位置 | 選單列「CitrusGate」 | 選單列第一個選單 |

- 登入、啟動或更新遊戲期間不會自動檢查，也不會重新開啟 App；掃描 QR Code 時也一樣。到期的檢查會延後到操作結束後進行。
- 由網頁連結開啟、啟動遊戲後就結束的那一次，不會檢查更新。
- App 需要放在「應用程式」等可寫入的位置。直接從「下載項目」執行時，macOS 可能讓 App 在唯讀位置執行，更新會失敗。
- 0.11.0 以前的版本沒有這項功能，需要手動更新一次。

Legacy 支援 macOS 10.12，而 Sparkle 2.11 需要 macOS 12，因此只提供提示。

## 運作方式

- Modern 使用 [Sparkle](https://sparkle-project.org) 2.11.1，讀取最新 GitHub release 附的 `appcast.xml`。更新檔必須通過 EdDSA 簽章驗證（`Info.plist` 的 `SUPublicEDKey`）。
- App 沒有使用沙盒，因此移除了 Sparkle 的 XPC services。
- Legacy 讀取 GitHub API 的最新 release；草稿、測試版，以及沒有附 Legacy ZIP 的 release 都會略過。

## 簽章金鑰

私鑰存放在建立者的登入鑰匙圈，帳號名稱是 `citrusgate`。**不得提交到 repo。** 請匯出一份，存放在密碼管理器等安全的地方，然後刪除匯出的檔案：

```sh
"$(./scripts/fetch-sparkle.sh)/bin/generate_keys" --account citrusgate -x citrusgate-update-key.txt
```

若私鑰遺失，可以建立新的金鑰並更新 `SUPublicEDKey`，再發佈一個以**相同 Developer ID** 簽章的版本。金鑰與 Developer ID 不能在同一版一起更換。

## 發佈步驟

每個 release 都必須附上 `appcast.xml`；缺少時，Modern 版會無法檢查更新。

1. 提高兩份 `Info.plist` 的版本與 `CFBundleVersion`。Sparkle 以 `CFBundleVersion` 判斷新舊，每次都要增加。
2. 寫好 `docs/release-<版本>.md`。`## 正式版更新說明` 段落會顯示在更新視窗中。
3. 執行 `./build.sh --release`，再用 `ditto -c -k --keepParent` 建立 `CitrusGate-<版本>-macOS.zip`。
4. 產生更新資訊檔。鑰匙圈詢問時請選擇允許：

   ```sh
   ./scripts/prepare-appcast.sh dist/CitrusGate-1.0.0-macOS.zip
   ```

5. 先建立草稿 release，上傳兩個 ZIP、`SHA256SUMS.txt` 與 `dist/appcast.xml`，全部到齊後再發佈。ZIP 在產生 `appcast.xml` 之後不能再更動。
