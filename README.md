# Remote Keyboard

中文 | [English](README.en.md)

https://github.com/user-attachments/assets/858cf045-bf5e-4028-a40e-83fda9a21d46

Remote Keyboard 讓 iPhone 變成 Mac 的藍牙鍵盤。在 iPhone 上切換到 Remote Keyboard 鍵盤，打的字會經藍牙加密傳到 Mac，直接輸入到 Mac 目前游標所在的文字欄位。鍵盤另有觸控板模式，可以用 iPhone 移動 Mac 的游標、點按與捲動。

目前是 v0.3.0 Alpha 版（build 7），透過 SideStore 安裝，不是 App Store 的正式版。

## 功能

- 遠端模式：在 iPhone 打字，文字出現在 Mac 目前的輸入欄位。
- 本機模式：同一個鍵盤也可以直接打字到 iPhone 的 App。
- 即時與草稿：即時模式每按一個鍵就送出；草稿模式先在鍵盤上編輯，按「傳送」才一次送出。
- 輸入方式：英文、符號、中文手寫、速成、倉頡、注音、粵拼、拼音、KeyKey 智慧粵語。
- 觸控板：移動、點按、雙擊、右鍵、拖曳、捲動。
- 首次引導與教學：第一次打開 App 有四頁引導，可以略過；之後在 App 的「使用教學」查看，Mac 選單列面板也有「使用教學」。
- 密碼保護（Mac）：系統標示為密碼欄的欄位、安全輸入與鎖定畫面不會收到文字。Windows 與 Linux 沒有密碼欄保護。其他情況見下方「隱私與安全」。

## 需求

| 項目 | 需求 |
|---|---|
| iPhone | iOS 18 以上 |
| 電腦（三選一） | Mac：macOS 15 以上，Apple 晶片。Windows：Windows 11，x64。Linux：Ubuntu 26.04，x86_64，GNOME 桌面，Wayland 工作階段，或 Debian 13，x86_64，Xfce 桌面，X11 工作階段 |
| 連線 | 藍牙（電腦端需要支援 Bluetooth LE）；安裝與續簽 iPhone App 時需要 Wi-Fi |
| Apple 帳號 | 你自己的免費 Apple 帳號，不需要付費的開發者計畫 |
| 安裝時 | 一條 USB 線，連接 iPhone 與 Mac 或電腦 |

## 如何取得

| 項目 | 說明 |
|---|---|
| iPhone App | 用 SideStore 安裝開發者提供的 IPA，以你自己的免費 Apple 帳號簽署 |
| Mac Receiver | GitHub Release 的 zip 檔，解壓縮後放進「應用程式」 |
| Windows 接收端 | GitHub Release 的安裝檔 `RemoteKeyboard-Setup-0.3.0-alpha.1.exe`，不需要系統管理員權限 |
| Linux 接收端 | GitHub Release 的 `remote-keyboard_0.3.0.alpha.1_amd64.deb`，用 `sudo apt install ./檔名.deb` 安裝。支援 Ubuntu 26.04（GNOME）與 Debian 13（Xfce） |
| 公證與簽章 | Mac Receiver 沒有經過 Apple 公證，第一次打開要到系統設定手動允許。Windows 安裝檔沒有簽章，SmartScreen 會警告，按「其他資訊」再按「仍要執行」 |
| 從 v0.1 升級 | 通訊協定升到 v4，iPhone App 與 Mac Receiver 都要更新，所有電腦都要重新配對 |
| 有效期 | 免費帳號簽署的 App 只有 7 天有效，要在到期前續簽 |
| 名額 | 免費帳號同時最多 3 個側載 App，SideStore 自己佔 1 個 |

## 安裝教學影片

[Remote Keyboard 安裝教學](https://youtu.be/dGhEuzRpAEg)（約 5 分半鐘）帶你由零開始裝好並打出第一個字。影片對應 v0.1.0 Alpha 1；內容有出入時，以手冊為準。

## 使用手冊

第一次安裝請依章節順序閱讀。

| 章節 | 內容 |
|---|---|
| [手冊首頁](docs/manual/README.md) | 章節總表與建議閱讀順序 |
| [01 開始之前](docs/manual/01-before-you-start.md) | 需要準備的東西、免費帳號的限制、安全原則、整體流程 |
| [02 安裝 SideStore](docs/manual/02-install-sidestore.md) | LocalDevVPN、iloader、信任開發者、開發者模式、登入與第一次續簽 |
| [03 安裝 iPhone App](docs/manual/03-install-iphone-app.md) | 驗證並匯入 IPA、加入鍵盤、允許完整取用與藍牙 |
| [04 安裝 Mac Receiver](docs/manual/04-install-mac-receiver.md) | 下載、解壓縮、第一次打開、藍牙與輔助使用權限、選單列面板 |
| [04b 安裝 Windows 接收端](docs/manual/04b-install-windows-receiver.md) | 下載、驗證、安裝、SmartScreen、系統匣選單 |
| [04c 安裝 Linux 接收端](docs/manual/04c-install-linux-receiver.md) | 安裝 `.deb`、允許遠端桌面（Ubuntu）、系統匣選單、選用的連線間隔設定 |
| [05 配對](docs/manual/05-pairing.md) | 用六位數配對碼把 iPhone 與 Mac 配成一組 |
| [06 使用鍵盤](docs/manual/06-using-the-keyboard.md) | 本機與遠端、即時與草稿、中文輸入、狀態列提示、密碼的處理 |
| [07 觸控板](docs/manual/07-trackpad.md) | 觸控板手勢與設定 |
| [08 App 設定](docs/manual/08-app-settings.md) | 主畫面、鍵盤回饋、觸控板、中文輸入與手寫、聽寫、使用教學、法律聲明 |
| [09 續簽與更新](docs/manual/09-refresh-and-update.md) | 7 天續簽、更新 IPA 與 Mac Receiver、什麼情況會遺失資料 |
| [10 疑難排解](docs/manual/10-troubleshooting.md) | 安裝、配對與打字的常見問題 |

## 隱私與安全

- 文字只經藍牙加密傳到你配對的電腦（Mac、Windows 或 Linux），不會傳到開發者或任何伺服器。App 的紀錄只有事件種類、長度、時間與結果，不含文字內容。
- 鍵盤需要「允許完整取用」，Mac Receiver 需要「藍牙」與「輔助使用」權限，用途都寫在隱私說明裡。
- 手寫辨識使用 Google ML Kit，使用手寫時 ML Kit 會連到 Google 下載模型並傳送使用與效能資料。
- Windows 與 Linux 接收端沒有焦點安全閘，文字會送到目前最前面的視窗，包括密碼欄。
- 請不要用這個鍵盤輸入密碼。部分終端機的密碼提示、遠端桌面內的欄位等偵測不到，文字仍會送出。
- 請不要把 Apple 帳號密碼或雙重驗證碼交給任何人，包括開發者。

詳細內容請見 [隱私說明](docs/distribution/privacy-note.md) 與 [風險說明](docs/distribution/risk-note.md)。

## 法律聲明

本軟體為測試版，依現狀提供，不提供任何明示或默示的保證。在法律允許的最大範圍內，開發者不對因使用或無法使用本軟體造成的任何損害負責，包括資料遺失、輸入錯誤或輸入到錯誤的視窗。請勿用於醫療、金融交易等不容許錯誤的用途。

### 智慧財產權聲明

© 2026 AnsonHui6040。保留所有權利。

個人可免費下載、編譯、安裝及使用本軟體，限非商業用途。未經權利人事先書面同意，不得修改或重新散布本軟體或其原始碼、作商業用途，或將本專案的程式碼或元件整合至其他產品或服務。

權利人保留其就本專案的藍牙通訊、游標自適應處理及輸入事件調度等技術依法享有的專利申請權及專利權。除上述獲准使用所必要的範圍外，本聲明不授予其他專利授權。

第三方元件依各自的授權條款提供。KeyKey 智慧粵語使用 Keith Li 的 [KeyKey](https://github.com/keithligh/KeyKeyMac) 引擎（MIT 授權）與詞庫（各項資料的授權見 App 的「授權」頁），是非官方的 iOS 版本；資料來源、作者、可能涉及的權利問題和免責聲明，見 [KeyKey 權利來源說明](docs/distribution/keykey-rights-notice.md)。本聲明不限制適用法律不得排除的權利，亦不影響 GitHub 服務條款授予的權利。

Apple、iPhone、Mac、Google、ML Kit、SideStore 為各自權利人所有。本專案與上述公司及專案沒有關聯，也未獲其認可。
