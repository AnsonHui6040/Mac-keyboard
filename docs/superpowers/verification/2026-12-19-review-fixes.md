# 架構審查修正驗收紀錄（2026-12-19）

範圍：依 `docs/superpowers/plans/2026-12-19-review-fixes.md` 修正 2026-12-19 架構審查確認的問題（R1–R5、R7–R9、§10）。基準分支：`main`（審查基準 `bb03697`）。

自動驗證與實機驗證分開列；實機項目標 TBD，Anson 親手測完才算 PASS。

## 目錄

- Task 1：Rust 點擊每包只按放一次（R1）
- Task 2：未開始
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
