# 開發者文件

iPhone 第三方鍵盤 Extension，透過自訂 BLE GATT 將英文、符號、手寫、中文輸入法與語音文字送到電腦目前的可編輯焦點，並提供觸控板頁控制游標。接收端有 macOS（Swift，menu-bar Receiver）、Windows 與 Linux（Rust，`receiver/`）；手機與電腦在同一區域網路時，觸控板游標改走 Wi-Fi UDP。

## 狀態

| 項目 | 狀態 |
|---|---|
| 最新發佈 | v0.2.1 Alpha 1（2026-12-01）：iPhone 0.2.1 build 6，三個接收端 0.2.1-alpha.1；發佈說明見 `release-notes/v0.2.1-alpha.1.md` |
| 支援平台 | iOS 18 以上；macOS 15 以上（Apple 晶片）；Windows 11 x64；Ubuntu 26.04 x86_64（GNOME、Wayland）；main 另支援 Debian 13 x86_64（Xfce、X11，D32），未發佈 |
| 協定 | v4：一支 iPhone 可配多台主機，一台接收端可配多支手機（[docs/protocol/v4.md](protocol/v4.md)） |
| 鍵盤 | 英文、符號、手寫（Google ML Kit）、聽寫同步、觸控板頁；中文輸入改用 librime（D31），內建速成、倉頡五代、注音、粵拼、漢語拼音，倉頡與速成收 Big5 加 HKSCS |
| 接收端 | Mac 啟動即接收（D29）；Windows、Linux 接收端（D28）有 Windows 安裝程式與 Ubuntu .deb；Wi-Fi 輔助觸控板（D30） |
| 自動測試 | 全部：`scripts/test-all.sh`；發佈前：`scripts/prerelease-check.sh`（結果寫到 `release/prerelease-report.md`，不提交） |
| 實機驗收 | T01–T10、T13 實機 PASS；其餘多數只有自動驗證，實機 TBD：T16 總清單 `e2e/E2E-T16-RC.md`、librime C1／C2（含 v0.2.1 兩項修正、注音與拼音記憶體用量）、Windows／Linux 多主機、Wi-Fi 輔助手感 B1–B8、鍵盤手感 D20–D24、D26 |
| 已知問題 | 注音與拼音候選有簡體字（是否移除未決）；Linux 重連 p95 約 7 秒；Linux 連線中斷期間打的字會遺失；其餘見發佈說明的已知限制 |
| 擱置 | D27 觸控板頁 MacBook 鍵（本機分支 `trackpad-mac-keys`）；librime C3（匯入方案）與 C4（匯入鍵位）未寫計畫 |
| 下一步 | 使用者實機驗收，先做 v0.2.1 中文輸入，再做 T16 總清單；結果填回各驗收報告 |

最後更新：2026-12-06

## 建置

```
xcodegen generate && LANG=en_US.UTF-8 pod install
xcodebuild build -workspace RemoteKeyboard.xcworkspace -scheme RemoteKeyboardApp -destination 'generic/platform=iOS' -allowProvisioningUpdates -quiet
xcodebuild build -workspace RemoteKeyboard.xcworkspace -scheme RemoteKeyboardApp -destination 'platform=iOS Simulator,name=iPhone 18 Pro,OS=27.0' CODE_SIGNING_ALLOWED=NO -quiet
xcodebuild test -workspace RemoteKeyboard.xcworkspace -scheme MacReceiver -destination 'platform=macOS,arch=arm64' -allowProvisioningUpdates -quiet
swift test --package-path Packages/RemoteKeyboardCore
```

`pod install` 必須帶 `LANG=en_US.UTF-8`（終端機不是 UTF-8 時 CocoaPods 會當掉）。手寫使用 Google ML Kit（CocoaPods）。ML Kit 沒有 arm64 模擬器版本，`Podfile` 讓 App 與 Extension 只在真機連結它；模擬器 build 使用替身辨識器，手寫在模擬器不會產生候選字。

### 安裝 Mac Receiver

```
scripts/install-mac-receiver.sh
```

預設建置 Debug 版並安裝到 `/Applications/Remote Keyboard Receiver.app`，之後可從 Launchpad 或 Spotlight 開啟。`--configuration Release` 改建 Release，`--no-build` 只複製已建置的產物。

## 文件

| 文件 | 路徑 |
|---|---|
| 設計規格 | [docs/superpowers/specs/2026-10-29-remote-keyboard-design.md](superpowers/specs/2026-10-29-remote-keyboard-design.md) |
| 研究摘要 | [docs/superpowers/research/2026-10-29-remote-keyboard-research-summary.md](superpowers/research/2026-10-29-remote-keyboard-research-summary.md) |
| 實作計劃 | [docs/superpowers/plans/2026-10-29-remote-keyboard-implementation.md](superpowers/plans/2026-10-29-remote-keyboard-implementation.md) |
| 驗收報告 | [docs/superpowers/verification/2026-10-29-remote-keyboard-acceptance-report.md](superpowers/verification/2026-10-29-remote-keyboard-acceptance-report.md) |
| v1.0 原始交付包 | [docs/archive/planning-package-v1.0/](archive/planning-package-v1.0/) |

## 發佈與 SideStore 腳本

| 腳本 | 用途 |
|---|---|
| `scripts/build-sidestore-ipa.sh` | 建置給 SideStore 用的 IPA：Release、無發佈簽章，只用 ad-hoc 簽章寫入 entitlements；輸出到 `release/sidestore/` |
| `scripts/build-mac-receiver-release.sh` | 建置 Mac Receiver 的發佈 zip：Release、ad-hoc 簽章，沒有 Developer ID，也沒有公證 |
| `scripts/validate-ipa.sh` | 檢查 IPA 的結構，每項輸出 PASS、FAIL 或 BLOCKED；不代表能在 SideStore 安裝 |
| `scripts/validate-mac-app.sh` | 檢查 Mac Receiver zip 的結構；不代表能通過 Gatekeeper，也不是啟動測試 |
| `scripts/prerelease-check.sh` | 發佈前自動檢查，結果寫入 `release/prerelease-report.md`；真機項目不在其中 |
| `scripts/test-all.sh` | 依序跑完所有自動化測試（core、receiver、clippy、ios、mac、video、e2e），印出摘要表，log 在 `build/test-all/`；可用 `--only`、`--skip` 選 suite，任何失敗結束碼為 1 |

發佈前人手檢查見 [distribution/prerelease-manual-checklist.md](distribution/prerelease-manual-checklist.md)，測試者使用手冊見 [manual/README.md](manual/README.md)。
