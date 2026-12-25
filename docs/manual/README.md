# Remote Keyboard 使用手冊

這份手冊說明如何在 iPhone 與電腦（Mac、Windows 11、Ubuntu 26.04；v0.2.1 之後的版本另支援 Debian 13 Xfce）上安裝、設定並使用 Remote Keyboard v0.2.1 Alpha 版。每一章都按步驟編號，附上畫面截圖，並在章節結尾寫明成功時應該看到什麼。

想先看一次完整流程，可以看安裝教學影片：[Remote Keyboard 安裝教學](https://youtu.be/dGhEuzRpAEg)。

## 章節

| 章節 | 內容 | 適合什麼時候看 |
|---|---|---|
| [01 開始之前](01-before-you-start.md) | 需要準備的東西、免費帳號的限制、安全原則、整體流程 | 第一次安裝前 |
| [02 安裝 SideStore](02-install-sidestore.md) | 在 iPhone 安裝側載工具 SideStore | 第一次安裝 |
| [03 安裝 iPhone App](03-install-iphone-app.md) | 用 SideStore 安裝 Remote Keyboard，加入鍵盤並開啟權限 | 第一次安裝 |
| [04 安裝 Mac Receiver](04-install-mac-receiver.md) | 在 Mac 安裝接收程式並授權 | 第一次安裝 |
| [04b 安裝 Windows 接收端](04b-install-windows-receiver.md) | 在 Windows 11 安裝接收程式，處理 SmartScreen 警告，認識系統匣選單 | 第一次安裝，電腦是 Windows 時 |
| [04c 安裝 Linux 接收端](04c-install-linux-receiver.md) | 在 Ubuntu 26.04 或 Debian 13（Xfce）安裝 `.deb`，在 Ubuntu 允許遠端桌面，認識系統匣選單 | 第一次安裝，電腦是 Linux 時 |
| [05 配對](05-pairing.md) | 把 iPhone 與 Mac 配成一組 | 第一次安裝，或需要重新配對時 |
| [06 使用鍵盤](06-using-the-keyboard.md) | 打字、手寫、速成、狀態提示與密碼的處理 | 每天使用 |
| [07 觸控板](07-trackpad.md) | 用 iPhone 控制 Mac 的游標 | 每天使用 |
| [08 App 設定](08-app-settings.md) | 主畫面、鍵盤回饋、觸控板、中文輸入與手寫、聽寫、使用教學、法律聲明 | 想調整時 |
| [09 續簽與更新](09-refresh-and-update.md) | 每 7 天續簽，以及更新版本 | 每週，或收到新版本時 |
| [10 疑難排解](10-troubleshooting.md) | 常見問題與處理方式 | 遇到問題時 |

## 建議順序

| 步驟 | 章節 | 說明 |
|---|---|---|
| 1 | 01 | 先確認需要的東西與限制 |
| 2 | 02 | 安裝 SideStore，並完成第一次續簽 |
| 3 | 03 | 安裝 iPhone App，加入鍵盤 |
| 4 | 04、04b 或 04c | 依你的電腦安裝接收端：Mac 看 04，Windows 看 04b，Linux 看 04c |
| 5 | 05 | 配對 |
| 6 | 06、07 | 開始使用 |
| 7 | 08 | 依需要調整設定 |
| 8 | 09 | 每週續簽，有新版本時更新 |

遇到問題時，先查看 [10 疑難排解](10-troubleshooting.md)。

## 相關文件

| 文件 | 內容 |
|---|---|
| [隱私說明](../distribution/privacy-note.md) | 文字的去向、需要的權限、手寫與 Google |
| [風險說明](../distribution/risk-note.md) | 測試版的限制與注意事項 |
| [接收端排錯](../troubleshooting-receiver.md) | Windows 與 Linux 接收端的 log、診斷資料與失敗種類 |
| [SideStore 安裝指南](../distribution/sidestore-install-guide.md) | 本手冊第 02 至 04、09、10 章的精簡版 |
