# 在 macOS 玩新楓之谷（玩家教學）

> 本教學以 CitrusGate 0.11.0 的介面為準。右上「⋯」提供進階模式、啟動前檢查、舊版下載路徑修復與診斷匯出。內建下載工具需要 macOS 11 以上。

最後更新：2026-12-27

本教學依實際可玩流程整理，目標是讓一般玩家能在 Apple Silicon／Intel Mac 上安裝並啟動**新楓之谷**（台灣 Beanfun 版）。這不是官方支援路徑，遊戲與登入服務隨時可能變更。

新楓之谷：經典版請見 [`docs/macos-player-guide-classic.md`](macos-player-guide-classic.md)。

## 你會用到什麼

| 項目 | 用途 |
| --- | --- |
| CitrusGate（本專案 Modern 版，macOS 13+） | QR 登入取得 OTP，並啟動遊戲 |
| [Cyder 正式版](https://github.com/dspp779/CyderBits/releases/latest) **0.11.0 以上**（建議） | 執行新楓之谷與經典版 |
| 美版 [MapleStory Launcher](https://www.nexon.com/maplestory/)（替代方案） | 不使用 Cyder 時，改用它內建的 OEM Wine（CrossOver 25／Wine 10）跑新楓之谷 |
| [台灣官方新楓之谷主程式](https://maplestory.beanfun.com/download) | 下載 `MapleStory.exe`（手動下載可略過橘子遊戲管理器；App 內亦可一鍵下載，見下方） |
| Beanfun 帳號 | 登入憑證來源 |

Cyder 的系統需求以其[發布頁](https://github.com/dspp779/CyderBits/releases/latest)為準；0.15.0 起需要 macOS 12 以上，較舊的 macOS 請見該頁說明。

## 哪個環境開哪款（請先看）

| 環境 | 新楓之谷 | 新楓之谷：經典版 |
| --- | --- | --- |
| **[Cyder 正式版](https://github.com/dspp779/CyderBits/releases/latest) 0.11.0 以上**（建議） | 可用 | 可用 |
| **北美官方 MapleStory Launcher**（CrossOver 25／Wine 10） | 可用 | **不可用**（缺功能，例：`EventWriteEx`） |

Cyder 0.11.0 起，正式版已可執行新楓之谷，不再另外發布「新楓之谷分支」。若你還在用舊的分支版（檔名含 `maplestory-oem25`，或 `v0.7.0-maplestory`），請改裝正式版。

經典版完整步驟見 [`docs/macos-player-guide-classic.md`](macos-player-guide-classic.md)。

研究細節（OEM engine、Cyder、防作弊 lifecycle）見同目錄其他文件；一般遊玩不必閱讀。

## 注意事項（請先看）

1. **安裝路徑請選好找的地方**  
   遊戲若裝進 bottle 的 `Program Files`，之後很難在 Finder 找到。建議裝到 macOS「文件」底下，例如：  
   `~/Documents/gamania Games/MapleStory`  
   Wine 的「我的文件」通常對應你的 macOS `Documents`，選 Documents／文件即可。

2. **啟動參數必須是帳號 ID + OTP**  
   遊戲命令列需要 `ServiceAccountID`（形如 `T9...`）與短期 OTP。  
   **不要**把 Beanfun 顯示名稱或純數字 SN 當成帳號 ID，否則可能畫面正常卻顯示「未登錄的帳號」。

3. **OTP 很快過期**  
   請在取得後立刻啟動；不要把 OTP 寫進長期筆記或分享出去。

4. **Apple Silicon 需要 Rosetta**  
   Cyder 與美版 Launcher 內的 Wine 都是 x86_64。若系統尚未安裝 Rosetta，首次開啟相關程式時依提示安裝即可。

5. **繁體中文環境（Wine 路徑）**  
   新楓之谷會檢查繁中 code page。下方 Wine 指令會設定 `zh_TW.UTF-8`；若出現 Traditional Chinese／code-page 相關錯誤，請確認這三個變數都有設上。

---

## 步驟 0：準備目錄（建議）

安裝遊戲時，請指向 macOS「文件」目錄 `$HOME/Documents`（Wine 內通常對應 `C:\users\crossover\Documents`）。此目錄預設已存在，無須額外建立子資料夾。

---

## 步驟 1：準備 Wine 環境（二選一）

新楓之谷需要相容層。可選：

- **A. [Cyder 正式版](https://github.com/dspp779/CyderBits/releases/latest)**（建議）→ 直接在 CitrusGate 啟動
- **B. 北美 MapleStory Launcher**（內建 CrossOver 25／Wine 10）→ 用 CitrusGate 進階模式複製指令後，在終端機啟動

### 1A. 安裝 Cyder 正式版（建議）

1. 下載並安裝 [Cyder 正式版](https://github.com/dspp779/CyderBits/releases/latest)（0.11.0 以上），放到「應用程式」並開啟一次，依畫面完成初次設定。
2. 建議在 Finder 對 `MapleStory.exe` 按「取得資訊」，把「打開檔案的應用程式」設為 **Cyder**。  
   CitrusGate 會優先使用 `.exe` 的預設程式，沒有設定時，按「啟動」會直接使用 Cyder；但只有一個帳號時的自動啟動仍需要這項設定。若你裝了 CrossOver 等其他程式，`.exe` 可能會被它開啟。

### 1B. 安裝美版 MapleStory Launcher（替代方案）

1. 到北美楓之谷官方網站下載並安裝 macOS 版 **MapleStory Launcher**：  
   <https://www.nexon.com/maplestory/>  
   安裝說明也可參考 Nexon 支援文件（含 macOS）：  
   <https://support-maplestory.nexon.com/hc/en-us/articles/43855651499284-How-to-install-MapleStory>
2. 開啟 `/Applications/MapleStory Launcher.app`，完成首次啟動。  
   系統會建立 Wine bottle（約在 `~/Library/Application Support/MapleStoryNA/Bottles/maplestory`）。
3. **不必**下載或遊玩美版楓之谷本體；我們只要它的 Wine 環境（CrossOver 25／Wine 10 OEM）。

確認 Wine 工具存在：

```sh
ls "/Applications/MapleStory Launcher.app/Contents/SharedSupport/maplestoryna/MapleStory Launcher/wine"
```

若找不到上述路徑，代表 Launcher 尚未正確安裝。

---

<details>
  <summary>

  ## 步驟 2：用 Wine 安裝橘子遊戲管理器（通常可略過）

  </summary>

若你已從[官方下載頁](https://maplestory.beanfun.com/download)取得主程式，或打算用 CitrusGate 下載，可略過本步驟。CitrusGate 的掃描登入與網頁啟動都不需要橘子遊戲管理器。以下指令使用步驟 1B 的 Launcher Wine。

### 2.1 下載安裝檔

1. 開啟：<https://tw.beanfun.com/ggm/index.html>
2. 下載 **gamania Games Manager**（約十數 MB 的 Windows 安裝程式）。
3. 把下載到的 `.exe` 放到好找的位置，例如 `~/Downloads/`。

下列指令假設安裝檔名為 `~/Downloads/GamesManagerSetup.exe`；請依實際檔名修改。

### 2.2 設定環境並執行安裝

在終端機執行：

```sh
export CX_ROOT="/Applications/MapleStory Launcher.app/Contents/SharedSupport/maplestoryna"
export PATH="$CX_ROOT/MapleStory Launcher:$PATH"
export LANG=zh_TW.UTF-8
export LC_ALL=zh_TW.UTF-8
export LC_CTYPE=zh_TW.UTF-8

wine --bottle maplestory \
  --workdir "$HOME/Downloads" \
  "$HOME/Downloads/GamesManagerSetup.exe"
```

安裝精靈注意：

- 安裝路徑請改成例如：`C:\users\crossover\Documents\ggm`  
  （對應 macOS：`~/Documents/ggm`）
- 過程中若提示安裝 **.NET Desktop Runtime / .NET Framework 6**，請接受並完成安裝。
- 安裝完成後，管理器主程式通常是 `GGMWebStart.exe`。
- CitrusGate 會在啟動時檢查同 repo 的 GGM manifest 更新，成功後快取到本機；GitHub 暫時不可用時，會回退到本機快取或 app 內建值，不影響原生 OTP 流程。

之後若要再開管理器：

```sh
export CX_ROOT="/Applications/MapleStory Launcher.app/Contents/SharedSupport/maplestoryna"
export PATH="$CX_ROOT/MapleStory Launcher:$PATH"
export LANG=zh_TW.UTF-8
export LC_ALL=zh_TW.UTF-8
export LC_CTYPE=zh_TW.UTF-8

wine --bottle maplestory \
  --workdir "$HOME/Documents/ggm" \
  "$HOME/Documents/ggm/GGMWebStart.exe"
```

若你的實際路徑不同，把上面的 `ggm` 路徑改成你安裝時選的位置。

</details>

---

## 步驟 3：取得並確認新楓之谷主程式

1. **方式 A（App 內下載，建議）** — 在 CitrusGate 選「新楓之谷」，按「下載新楓之谷」，選擇目的地資料夾（建議 `~/Documents/gamania Games/MapleStory`）。App 會先檢查磁碟空間，再透過 [cmsdl](https://github.com/HikariCalyx/cmsdl) 下載並自動設定 `MapleStory.exe` 路徑。整合細節見 [`docs/cmsdl-maplestory-download.md`](cmsdl-maplestory-download.md)。
2. **方式 B（手動）** — 使用[官方主程式下載](https://maplestory.beanfun.com/download)，解壓／安裝到好找的資料夾（例如 `~/Documents/gamania Games/MapleStory`）。
3. 若改用橘子遊戲管理器安裝：登入 Beanfun／選擇**新楓之谷**，把遊戲目錄設到文件底下（詳見上方可收合的步驟 2）。
4. 確認存在：

```sh
ls "$HOME/Documents/gamania Games/MapleStory/MapleStory.exe"
```

路徑可依你實際安裝位置調整。重點是你要能在 Finder 或終端機輕易找到 `MapleStory.exe`。

5. 若使用 Cyder，建議把 `MapleStory.exe` 的預設開啟程式設為 Cyder（見步驟 1A）。

---

## 步驟 4：用 CitrusGate 啟動新楓之谷（建議）

新楓之谷不能只雙擊 `MapleStory.exe`；必須附上 Beanfun 的帳號 ID 與 OTP。

1. 建置或取得 **CitrusGate.app**（Modern，macOS 13+；見專案 `README.md`／Release）。
2. 若系統提示「無法驗證開發者」，到「系統設定 → 隱私權與安全性」允許開啟，或對 App 按右鍵 → 打開。（公證過的 Developer ID 建置通常可直接開。）
3. 開啟 App（預設為**一般模式**）：

   **選擇遊戲** — 點「新楓之谷」，第一次會要求指定 `MapleStory.exe`（若尚未安裝，可取消後按「下載新楓之谷」）：

   <img src="screenshots/0.11.0/home-light.png" alt="選擇遊戲" width="480">

   **確認啟動前檢查** — 主程式、用戶端版本與啟動環境會列在遊戲圖下方；需要處理的項目會附上修正按鈕。完成後按「產生登入 QR Code」。

   **登入 Beanfun** — 用 Gama Play App 掃描 QR Code。到期後可在原畫面重新產生：

   <img src="screenshots/0.11.0/qr-light.png" alt="QR Code 登入" width="480">

   **選擇帳號並啟動** — 選擇遊戲帳號，再按下方的「啟動」。只有一個帳號時，登入後會自動以 `.exe` 的預設程式啟動，請先完成步驟 1A 的第 2 點：

   <img src="screenshots/0.11.0/accounts-light.png" alt="選擇帳號" width="480">

   「啟動方式」會顯示這次用哪個程式開啟。要改用其他方式，按啟動鍵右側的「⌄」：

   - **以 Cyder 開啟**：不論 `.exe` 的預設程式為何，都使用 Cyder 正式版。
   - **以系統預設程式開啟**：使用 Finder 中設定的預設程式。
   - **透過橘子遊戲管理器**：把啟動連結交給 Cyder；需要 Cyder 正式版，且 Cyder 內已安裝橘子遊戲管理器。

   啟動後按鈕會暫時停用約 10 秒。

4. **進階模式**（可選）— 從選單「模式」切換後可複製完整終端機指令，並在 `open` 與 **Nexon Launcher Wine** 兩種形式間切換。  
   使用 Cyder 時選 `open`；使用步驟 1B 的 Launcher 時選 Nexon Launcher Wine，再把指令貼到終端機執行。

若工具介面有變，請改用下方手動指令。

### 從 Beanfun 網頁直接啟動（選用）

CitrusGate 0.11.0 起（Modern 版），可以直接按 Beanfun 網頁的啟動按鈕開啟新楓之谷，不必在 CitrusGate 掃描登入，也不需要橘子遊戲管理器。

1. 在 CitrusGate 選「新楓之谷」，確認已指定 `MapleStory.exe`。
2. 在「啟動前檢查」的「網頁啟動（選用）」按「改由 CitrusGate 處理」；若顯示的是「啟用」，按「啟用」即可。

   <img src="screenshots/0.11.0/web-launch-light.png" alt="設定網頁啟動" width="480">

3. 到 Beanfun 網頁登入，選擇帳號後按啟動。CitrusGate 會取得 OTP 並開啟遊戲。

補充說明：

- 每個啟動連結只能使用一次。要再次啟動，請先重新整理 Beanfun 網頁。
- 若 CitrusGate 是由網頁連結開啟的，遊戲啟動後會自動結束。
- 遊戲會以「啟動環境」那一列顯示的程式開啟。
- 0.11.0 只支援新楓之谷；之後的版本加入艾爾之光與新瑪奇（新瑪奇可開啟遊戲，但目前在 Cyder 下登入會失敗，見 [CyderBits#73](https://github.com/dspp779/CyderBits/issues/73)）。安裝了 Cyder 時，可在同一處按「交還給 Cyder」還原設定。

---

## 步驟 5：手動啟動新楓之谷（備援）

遊戲命令列格式固定為：

```text
MapleStory.exe tw.login.maplestory.beanfun.com 8484 BeanFun <ServiceAccountID> <OTP>
```

### 5.1 MapleStory Launcher Wine

在終端機（請替換帳號 ID、OTP，以及遊戲路徑）：

```sh
export CX_ROOT="/Applications/MapleStory Launcher.app/Contents/SharedSupport/maplestoryna"
export PATH="$CX_ROOT/MapleStory Launcher:$PATH"
export LANG=zh_TW.UTF-8
export LC_ALL=zh_TW.UTF-8
export LC_CTYPE=zh_TW.UTF-8

GAME_DIR="$HOME/Documents/gamania Games/MapleStory"
ACCOUNT_ID='T9你的帳號ID'
OTP='一次性OTP'

wine --bottle maplestory \
  --wait-children --enable-alt-loader macdrv \
  --workdir "$GAME_DIR" \
  "$GAME_DIR/MapleStory.exe" \
  tw.login.maplestory.beanfun.com 8484 BeanFun "$ACCOUNT_ID" "$OTP"
```

重點：

- `--workdir` 必須是 `MapleStory.exe` 所在目錄。
- `ACCOUNT_ID` 必須與該次 OTP 綁定的帳號一致。
- OTP 用過即失效；失敗時重新向 Beanfun／CitrusGate 取得一組再試。

### 5.2 Cyder／`open`

請先完成步驟 1A。`-b local.cyder.app` 會指定使用 Cyder 正式版：

```sh
open -n -b local.cyder.app '/path/to/MapleStory.exe' --args \
  tw.login.maplestory.beanfun.com 8484 BeanFun 'T9你的帳號ID' '一次性OTP'
```

---

## 常見問題

| 現象 | 可能原因 | 怎麼辦 |
| --- | --- | --- |
| 找不到遊戲或管理器 | 裝進 bottle 的 Program Files | 重裝並改裝到 `Documents`；或用 Finder 搜尋 `MapleStory.exe`／`GGMWebStart.exe` |
| 錯誤 5 | 沒帶有效 OTP | 用 CitrusGate 或手動指令帶上新 OTP |
| 「未登錄的帳號」 | 傳了顯示名稱／錯的 ID，或 ID 與 OTP 不符 | 改用該帳號的 `T9...` ServiceAccountID |
| Traditional Chinese／code-page 錯誤 | locale 不是繁中 | 確認 `LANG`／`LC_ALL`／`LC_CTYPE` 皆為 `zh_TW.UTF-8` 後再啟動 |
| `wine: command not found` | 未設定 `PATH`／未裝 Launcher | 重新執行步驟 5.1 的 `export`，或確認 Launcher 已安裝 |
| Apple Silicon 打不開 x86 程式 | 未裝 Rosetta | 依系統提示安裝 Rosetta 2 |
| 管理器裝完無法執行 | 缺少 .NET 6 | 回到安裝流程接受 .NET 元件，或再執行一次安裝程式補裝 |
| Launcher Wine 指令失敗 | 未裝／未開過 Launcher | 完成步驟 1B，確認 `wine` 路徑存在；或改用步驟 1A（Cyder） |
| 「以 Cyder 開啟」失敗／進不了遊戲 | Cyder 版本太舊，或用了舊的新楓之谷分支 | 更新到 [Cyder 正式版](https://github.com/dspp779/CyderBits/releases/latest)（0.11.0 以上） |
| 遊戲被 CrossOver 或其他程式開啟 | `.exe` 的預設程式不是 Cyder | 依步驟 1A 改設為 Cyder，或按「⌄」→「以 Cyder 開啟」 |
| 網頁按了啟動沒反應，或開到其他 App | 啟動連結未交給 CitrusGate | 在「網頁啟動（選用）」按「改由 CitrusGate 處理」 |
| 顯示啟動連結已經用過 | 連結只能使用一次 | 重新整理 Beanfun 網頁後再按啟動 |
| 用 Launcher 開不了經典版 | CrossOver 25（Wine 10）缺 `EventWriteEx` 等 | 經典版請用 Cyder 正式版；見[經典版教學](macos-player-guide-classic.md) |

---

## 路徑速查

以下為本教學建議／已驗證的常見位置（使用者名稱請自行對應）：

```text
MapleStory Launcher.app
  /Applications/MapleStory Launcher.app

OEM Wine（cxstart / wine）— 新楓之谷替代方案（CrossOver 25／Wine 10）
  .../Contents/SharedSupport/maplestoryna/MapleStory Launcher/

Bottle
  ~/Library/Application Support/MapleStoryNA/Bottles/maplestory

建議：遊戲管理器
  ~/Documents/ggm/GGMWebStart.exe

建議：新楓之谷
  ~/Documents/gamania Games/MapleStory/MapleStory.exe
```

---

## 免責

- 本流程使用 [Cyder 正式版](https://github.com/dspp779/CyderBits/releases/latest) 或北美 MapleStory Launcher 內建的 Wine 執行 Windows 版新楓之谷用戶端，可能違反遊戲服務條款，也有帳號風險。
- 北美 Launcher 不能開經典版（缺 `EventWriteEx` 等），見[經典版教學](macos-player-guide-classic.md)。
- Nexon、遊戲橘子、Beanfun 皆未為此 macOS 玩法提供官方支援。
- OTP、Cookie、帳號 ID 屬敏感資料，請勿貼到公開頻道或提交到任何版本庫。

經典版請見 [`docs/macos-player-guide-classic.md`](macos-player-guide-classic.md)。
