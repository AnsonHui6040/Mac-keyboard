# 架構審查修正驗收紀錄（2026-12-19）

範圍：依 `docs/superpowers/plans/2026-12-19-review-fixes.md` 修正 2026-12-19 架構審查確認的問題（R1–R5、R7–R9、§10）。基準分支：`main`（審查基準 `bb03697`）。

自動驗證與實機驗證分開列；實機項目標 TBD，Anson 親手測完才算 PASS。

## 目錄

- Task 1：Rust 點擊每包只按放一次（R1）
- Task 2：Mac 處理中的事件與 ACK 綁定原本連線（R3）
- Task 3：未開始
- Task 4：未開始
- Task 5：未開始
- Task 6：未開始
- Task 7：未開始
- Task 8：未開始
- Task 9：未開始
- Task 10：未開始
- Task 11：未開始

## Task 1：Rust 點擊每包只按放一次（R1）

### 改了什麼

- `receiver/rk-receiver/src/app.rs`：`apply_pointer` 的 `PointerAction::Click` 分支改為固定呼叫 `injector.click(Button::Left, 1)`。v4 的高 4 bit 是連擊序位，只供作業系統判斷雙擊，接收端不再依序位重複按放。先前連點三下（序位 1、2、1）會按放四次，只收到序位 2 的封包時會按放兩次。
- `docs/protocol/v4.md` §8.3：`0x10` 一列與欄位、驗證規則的「次數」改為「連擊序位」，並寫明每個封包是一次輕點。線上格式不變。
- `rk-inject` 的 `click(button, count)` 與其單元測試保留，只是 `App` 永遠傳 1。
- 新增測試（`receiver/rk-receiver/src/app/tests.rs`）：
  - `click_sequence_one_two_one_presses_three_times`
  - `a_lone_second_tap_presses_once`
  - `right_click_and_click_during_drag_are_unchanged`

### 自動驗證

| 項目 | 指令（於 `receiver/`） | 結果 |
|---|---|---|
| RED（修正前） | `cargo test -p rk-receiver click_sequence`、`a_lone_second_tap` | 兩個測試 FAIL（序位 2 的封包看到 `Click(Left, 2)`）；`right_click_and_click_during_drag` PASS（回歸） |
| GREEN（修正後） | `cargo test --workspace` | 全部 PASS：rk-ble 150、rk-core 270（1 ignored）、rk-core loopback 7、swift_vectors 10、rk-inject 125、rk-receiver 264（1 ignored）、version_flag 1，失敗 0 |
| clippy | `cargo clippy --workspace --all-targets -- -D warnings` | PASS（無 `-A` 旗標） |

另：修正 `rk-core/src/pointer.rs` 中既有的 `clippy::collapsible_match`（Rust 1.97），行為不變。

### 實機驗證

| 項目 | 平台 | 狀態 |
|---|---|---|
| 連點兩下選取一個字（5 次） | Windows | TBD |
| 連點三下選取一行（5 次） | Windows | TBD |
| 連點兩下選取一個字（5 次） | Ubuntu | TBD |
| 連點三下選取一行（5 次） | Ubuntu | TBD |
| 同樣操作（對照） | Mac | TBD |

## Task 2：Mac 處理中的事件與 ACK 綁定原本連線（R3）

### 改了什麼

- `macOS/MacReceiver/Pipeline/EventPipeline.swift`：
  - `process` 開始時記下連線世代 `startedIn`；`handle`、`decide` 改回 `AckCode?`，`nil` 表示事件在注入前因斷線被放棄。
  - `decide` 在 guard 的焦點讀取、Escape 前的授權讀取、注入前的最後讀取之後，各檢查一次世代。世代已變（`discardQueued()` 由 `onLinkLost` 呼叫）時：不送 Escape、不注入、不記錄去重、不回 ACK；輸入源照常還原。接收端如再收到同一事件，視為新事件處理。
  - 已注入後才斷線：去重記錄保留，ACK 不送；如再收到同一事件，由去重器回原本的結果碼，不會再打一次字。
  - 丟棄 ACK 時 log 只記 `reason=link-lost`、事件種類與長度，不含文字。
  - 檔頭與 `discardQueued()` 文件註解改為「每個事件最多一次注入、最多一個 ACK」。
- `macOS/MacReceiverTests/EventPipelineTests.swift`：測試用 `State.onRead`、`RecordingPoster.onPost` 掛鉤，在指定的焦點讀取或注入時模擬斷線。新增測試：
  - `testLinkLossDuringTheSwitchPostsNothingAndSendsNoAck`
  - `testLinkLossAfterPostingKeepsTheDedupRecordButSendsNoAck`
  - `testEventAbandonedBeforePostingIsTypedWhenItComesAgain`
  - `testLinkLossBeforeEscapeNeverPostsEscape`
  - `testLinkLossDuringTheGuardReadRecordsNothing`（獨立審查建議後加入）

### 自動驗證

在 Anson 的 Mac 上執行（Xcode 27.3（27C47）、Swift 6.4.4），獨立 worktree，`-workspace RemoteKeyboard.xcworkspace -scheme MacReceiver -destination 'platform=macOS'`。

| 項目 | commit | 結果 |
|---|---|---|
| RED（只有前 4 個新測試） | `dec1b8a` | EventPipelineTests：Executed 41 tests, with 7 failures；失敗的正是 4 個新測試（多注入 1 次、多送 ACK、重送時重複 ACK、送出 Escape） |
| GREEN | `9c27996` | EventPipelineTests：41 tests, 0 failures；`scripts/test-all.sh --only mac`：413 tests, 0 failures |
| RED（guard 讀取期間斷線） | `8f67823` | EventPipelineTests：42 tests, 2 failures，只有 `testLinkLossDuringTheGuardReadRecordsNothing`（重送收到 `staleFocus`，未打字） |
| GREEN（最終） | `5623280` | EventPipelineTests：42 tests, 0 failures；`scripts/test-all.sh --only mac`：414 tests, 0 failures |

兩個檔案沒有編譯警告。`9c27996` 第一次建置曾在 Xcode 的 CopySwiftLibs 步驟出現 "No such file or directory"，沒有改檔案，重跑後成功，之後三次建置都正常；原因未查明。

獨立審查：APPROVE WITH NITS，無阻擋問題。採納的建議：guard 讀取後也檢查世代、修正檔頭「exactly one ack」字眼、測試結束時清掉掛鉤避免 retain cycle。未採納：非 ABC 路徑被放棄時仍回報 `onInputSourceRestore(true)`，無害。

### 實機驗證

| 項目 | 平台 | 狀態 |
|---|---|---|
| Mac 用注音輸入法，iPhone 草稿送出 300 字，送出瞬間在選單按「停止接收」：Mac 沒有多打字；重新開始接收後新輸入正常（5 次） | Mac | TBD |

### 遠端自動實機測試

iPhone 17 Pro（iOS 27.3）裝 `3ee8b79` Debug，Mac（macOS 27.3）裝 `5623280` Release；iPhone 由 XCUITest 操作，Mac 由腳本按「停止接收」。2026-12-24 執行。這是遠端自動測試，不是 Anson 親手的 PASS，上表仍是 TBD。

基準（不停止，先後送出 10 字和 1 字）：Mac 收到 11 字。

| 次 | 停止時機 | 結果 | 判定 |
|---|---|---|---|
| 1、4、5 | 切換輸入法時，選單面板預先打開 | log 有 `event ack dropped reason=link-lost`（length=900）；輸入法已還原；重新開始接收後只收到新送的 1 字 | 停在事件途中：ACK 不送、輸入法還原、之後輸入正常 PASS；「停止後沒有多打字」未能驗證 |
| 2、3 | 切換輸入法時才打開面板 | 事件在停止前 30–35 ms 已完成；300 字齊全，無重複 | 不具代表性 |
| 6、7 | 第一個字出現時 | 事件在停止前 55–74 ms 已完成；300 字齊全，無重複 | 不具代表性 |

另有 1 次作廢（iPhone 未切到中文頁）。

- 限制：面板打開時，Receiver 打出的字到不了 TextEdit，所以第 1、4、5 次數不到停止當刻的字數。同一行 log 也不能分辨事件是注入前被放棄，還是已注入而只丟棄 ACK。注入前放棄的行為只有單元測試證據。
- iPhone 依 v4 規定不重送事件（`docs/protocol/v4.md`「不重送」），所以被放棄的文字不會補回。上文與單元測試中的「重送」只驗證接收端再次收到同一事件時的處理。
- 另外發現（未修正）：面板打開而不停止接收時，Receiver 記錄已處理 60 字和 1 字，但 TextEdit 仍是 0 字。只做了 1 次對照。
