# Linux 接收端 X11（Xfce）輸入：驗收紀錄（D32）

- 設計：`docs/superpowers/specs/2026-12-25-linux-x11-input-design.md`
- 計畫：`docs/superpowers/plans/2026-12-25-linux-x11-input.md`
- 自動測試、MiniPC 自動測試和使用者實機驗收分開記錄。使用者未親手測試前，實機項目一律 TBD。

## 1. 開發前試打（MiniPC，拋棄式程式，2026-12-25 05:32–05:35）

Debian 13、Xfce、X11，已接上 Logitech 實體鍵盤，螢幕沒有鎖定，fcitx5 為英文狀態。每次 443 個字元，其中 360 個是隨機中文字，再逐字比對。

| 視窗 | 等候時間 | 次數 | 錯字 | 每字時間 | 最慢一個字 |
|---|---|---|---|---|---|
| mousepad | 10 ms | 3 | 0、0、0 | 23.2–23.3 ms | 35 ms |
| xfce4-terminal | 10 ms | 3 | 0、0、0 | 23.4–23.5 ms | 29 ms |
| mousepad | 5 ms | 3 | 0、0、0 | 12.7–12.8 ms | 24 ms |
| xfce4-terminal | 5 ms | 3 | 0、0、0 | 12.7–12.9 ms | 23 ms |

可用的鍵碼有 22 個。測試前後的鍵盤對照表相同。**未涵蓋**：中文輸入法開着、瀏覽器、電腦忙碌時。

## 2. Task 1：X11 打字和游標核心

### 自動測試

| 項目 | 結果 |
|---|---|
| `cargo test --workspace` | 879 項通過，0 項失敗 |
| X11 測試（`xvfb-run`，真正的 X server，沒有桌面程式） | 16 項通過；連續 5 次通過，另在 4 個 CPU 全滿時 3 次通過 |
| `cargo clippy --workspace --all-targets -- -D warnings` | 沒有警告 |
| Ubuntu 的 portal 路徑 | 現有測試全部保留；等候時間不變 |

### 用成品程式碼輸入真正的程式（雲端測試環境，Xvfb）

`linux_selftest --x11`，每次 443 個字元，四個同時執行：

| 程式 | fcitx5 | 錯字 |
|---|---|---|
| xfce4-terminal | 沒有執行 | 0 |
| mousepad | 拼音開着 | 0 |
| FeatherPad（Qt） | 拼音開着 | 0 |
| Chromium | 拼音開着 | 0 |

此測試在獨立審查的修正之前執行；修正沒有改動按鍵的次序和等候時間。

### 獨立審查

審查找到 1 個必須修正和 2 個應該修正的問題，全部先寫失敗的測試再修正：

1. 沒有英文的長文（約 200 個中文字以上）會被誤報為逾時，但是程式仍繼續輸入。
2. 結束接收端時，長文不會立即停止。
3. 接收端在輸入期間被強制終止後，鍵碼會留在已佔用狀態；全部佔用後就無法再連線。

已知並接受：使用者在輸入期間按兩次 Caps Lock 時，輸入後 Caps Lock 會是開着。

### MiniPC（成品程式碼）

TBD，等 CI 產生 `linux_selftest` 後執行。

### 使用者實機驗收

TBD，要到 Task 2 和 Task 3 完成後才可以由 iPhone 測試。
