# 架構審查修正（R1–R5、R7–R9、§10）Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** 修正 2026-12-19 架構審查在 `bb03697` 上確認、且不需改動 v4 線上格式的問題：Rust 雙擊多按一次、Mac 停收時在途事件與 ACK、草稿送出結果、owner 交接丟幀、Windows 逐字等待卡住主迴圈、Linux 剪貼簿覆寫、非 Mac 主機的焦點限制說明、配對儲存一致性、中文引擎降級狀態、指標 41 bytes 檢查、IPA 的 DEBUG 字串檢查。

**Architecture:** 每項修正留在它原本的責任邊界內：純邏輯放 `RemoteKeyboardCore` 並以 `swift test` 驗證；Mac 接收端改 `EventPipeline`／`MacPairingStore` 並以 `MacReceiverTests` 驗證；Rust 接收端維持 sans-io 的 `App`，新行為用 `Rig` 與 `RecordingInjector` 驗證。v4 線上格式、觸控手感參數（#134 凍結值）、BLE 速率、nonce 與 OS 權限都不改。

**Tech Stack:** Swift 6（iOS 18、macOS 15）、XCTest；Rust workspace `receiver/`（`cargo test`、`cargo clippy -D warnings`）；bash 驗證腳本。

**Spec:**
- 審查報告：`/mnt/project-files/uploads/hearth/2b64c113-41a7-4485-bd36-b54ec1418181`（《Mac-keyboard｜架構、可靠性與跨平台審查》，基準 `bb03697`，§4–§11）
- 核對報告：`/mnt/project-files/reviews/2026-12-19-review-bb03697-verification.md`（§2 已確認、§3 修正：R7 已有 2 秒提示、R2-1 有兩個拒絕分支、Linux 已有段間中止）
- 協議：`docs/protocol/v4.md`（§8.3 指標封包、§8.4 按鍵狀態）

兩份審查文件不在 repo 內；執行者以上述路徑讀取。

## 主代理決定（Anson 批准計劃時可更改）

| 編號 | 決定 | 理由 |
|---|---|---|
| P1 | 本計劃只做「不改 v4 線上格式」的修正。R6（D25 可靠動作、actionId、stateSeq、pointerReleased、C5 開放段 150 ms 淘汰、C7 跟隨 Mac 雙擊間隔）、R7 的 Controller 拆分、R8 的佇列上限與診斷、R10 抖動定位、D25 M1–M8 不在本計劃 | 審查 §1 P1：「涉及協議者獨立審議」；R6／R10 需要版本協商或實機量度，各自另開計劃 |
| P2 | Task 1、5、6 會改變 Windows／Linux 接收端行為（`rk-receiver`、`rk-inject`）。Anson 批准本計劃即視為同意動這三個 Task；不批准時跳過它們，其餘 Task 不受影響 | 交接守則：動 rk-win／rk-linux 前要先問 |
| P3 | R1 的語義定為「每個點擊封包代表一次輕點，高 4 bit 是連擊序位」。Rust 每個左鍵 CLICK 只按放一次；`rk-inject` 的 `click(b, count)` 保留「重複 count 次」能力及其單元測試，只是 `App` 永遠傳 1 | 與 Mac `PointerInjector`（每包一組，序位寫入 clickState）一致；Windows／Linux 由 OS 依時間與位置自行判斷雙擊 |
| P4 | R3：Mac 在途事件遇到連線世代改變時，尚未注入就放棄（不記錄去重、不回 ACK）；已注入則照常記錄去重，但不回 ACK | ACK 只在原連線有意義；用新連線的握手封裝舊事件的 ACK 是審查指出的風險 |
| P5 | R2：草稿送出時逐段交給 `RemoteEventSink`，第一段被拒即停；被拒及之後的段落放回草稿（游標在末端），已交出的段落不自動重送。**2026-12-24 Anson 更改**：斷線時，已交出但沒有收到 ACK 的草稿段落也放回草稿，並提示可能已經輸入，由使用者核對後自行決定是否再送（Task 3B）；已有 ACK 的段落（包括被拒的回覆）不放回 | 審查 §4 R2：「可確定未交的部分留在草稿，已交但沒有 ACK 的部分……禁止自動重發」 |
| P6 | R2-2：新 controller 接手「已驗證且可送事件」的連線時，sender 與 frame 佇列一起保留；連線不可送時兩者一起重置，並把被丟下的未答事件數寫入診斷 log | 半條訊息的剩餘幀被清掉，Mac 端只能等重組逾時；保留佇列才符合「延續同一 session」 |
| P7 | R4 只處理 Windows 的逐字等待：等待改由 `App` 以計時器排程（`char_gap_ms` > 0 時逐個 Unicode scalar 注入），`WindowsInjector` 一律以 0 間隔建立。`char_gap_ms` 為 0（Linux 預設）時維持一次呼叫，不改 Linux 文字路徑 | Windows 預設 20 ms／字，2,000 bytes 的段落可佔住主迴圈逾 10 秒；Linux 已有段間 `stop` 檢查，貼上等待屬單段上限 |
| P8 | R5 剪貼簿：貼上後先讀剪貼簿，內容仍是本次貼上的文字才還原或清除；已被換成其他內容（包括非文字）就不動。讀取失敗時沿用現行還原 | 避免覆寫使用者在貼上等待期間複製的新內容。保留非文字原內容需要新的 portal 能力，不在本計劃 |
| P9 | R5 說明：在 App 配對確認頁、主機列表、鍵盤狀態詳情顯示「沒有密碼欄保護」；README 首段改為只對 Mac 承諾 | 審查 §5 R5：「在選主機、首次遠端輸入及草稿確認時清楚顯示能力」；首次遠端輸入以狀態詳情涵蓋 |
| P10 | R9 Mac：新增與替換配對用同一順序：key 先寫到暫存檔，再原子寫入 JSON，最後 `rename` 成正式 key 檔（唯一提交點）。`delete` 回傳是否兩個檔案都已不存在；啟動時清掉當機殘留的暫存檔 | 單一提交點；替換失敗時舊 key 保持可用；暫存檔可能含 key |
| P11 | R7：中文引擎載入失敗後，在候選列持續顯示降級文字，直到換方案、換頁或載入成功；2 秒提示保留 | 核對報告 §3：已有 2 秒提示，缺的是持續狀態 |
| P12 | 驗收紀錄寫在新檔 `docs/superpowers/verification/2026-12-19-review-fixes.md`，每個 Task 加一節；實機項目一律 TBD，模擬器結果另欄 | 專案守則：自動與實機分開，實機由 Anson 親測才算 PASS |

## Global Constraints

- 部署目標 iOS 18.0、macOS 15.0；Swift language mode 6。
- v4 線上格式不變：`KeyboardEvent.currentVersion`、0x02 分幀、0x03 指標 41 bytes、`AckCode` 的成員都不增減。
- 不改觸控手感凍結值（`docs/superpowers/specs/2026-11-17-trackpad-feel-baseline.md`）、BLE 連線間隔、nonce、CoreBluetooth 排程、OS 權限。
- log 只記事件種類、長度、時間、數量與結果；不記文字、草稿、候選字、剪貼簿內容或配對金鑰。
- 不承諾任意 App 的 exactly-once 送達；ACK 只代表接收端已處理。沒有 ACK 的事件不自動重送。
- 產品文字用台灣繁體中文用字。
- 一個 Task 一個 worktree、一條 branch、一個 PR；子代理不得 commit 或 push；主代理重跑測試並經獨立 reviewer 審查後才 merge。每個 Task 完成即停下回報，不自行開始下一個。
- 測試指令：Core `swift test --package-path Packages/RemoteKeyboardCore`；Mac `scripts/test-all.sh --only mac`；Rust `scripts/test-all.sh --only receiver` 與 `--only clippy`；iOS build `scripts/test-all.sh --only ios`。Swift 與 Xcode 只能在 Mac 上跑（Remote Control），Rust 可在任何 Linux 或 Mac 跑。
- 全新 clone 先跑 `scripts/rime/fetch.sh`、`scripts/rime/build-xcframework.sh`，再 `xcodegen generate`、`LANG=en_US.UTF-8 pod install`，才能 build workspace。
- 每個 Task 在驗收紀錄寫：改了什麼、測試指令與輸出摘要（測試數、失敗數）、實機待測項（TBD）。

## Review Focus

1. **連點三下（序位 1、2、1）與第一包遺失只收到 2**：Windows／Linux 應各只按放三次與一次，而不是四次或兩次。測試在 Task 1（`click_sequence_one_two_one_presses_three_times`、`a_lone_second_tap_presses_once`）。
2. **按「停止接收」時，Mac 正在等輸入法切換的那一筆文字**：不得在停收後才打出來，也不得把 ACK 送給之後連上的手機。測試在 Task 2（`testLinkLossDuringTheSwitchPostsNothingAndSendsNoAck`、`testLinkLossAfterPostingKeepsTheDedupRecordButSendsNoAck`）。
3. **草稿送到一半連線斷了**：未交出的段落要留在草稿，不能消失，也不能回報「已送出」全部段數。測試在 Task 3（`testSendDraftStopsAtTheFirstRefusalAndKeepsTheRest`）。
4. **Windows 正在逐字輸入長文字時按停止或開關觸控板**：停止要立即生效、餘下文字不再打出；觸控板開關的回覆不必等文字打完；同一事件的重送不得打第二次。測試在 Task 5（`stop_during_a_paced_text_types_nothing_more`、`pointer_open_is_answered_while_text_is_still_typing`、`a_resend_of_a_text_still_typing_is_not_typed_twice`）。
5. **Linux 貼上等待期間使用者複製了別的東西**：使用者的新內容要留著，不得被舊內容或清空覆寫。測試在 Task 6（`clipboard_changed_during_the_paste_is_left_alone`、`non_text_copied_during_the_paste_is_left_alone`）。

---

### Task 1: Rust 點擊每包只按放一次（R1）

**Files:**
- Modify: `receiver/rk-receiver/src/app.rs`（`apply_pointer` 的 `PointerAction::Click` 分支）
- Modify: `docs/protocol/v4.md`（§8.3 opcode 表 `0x10` 一列，及表下一段）
- Test: `receiver/rk-receiver/src/app/tests.rs`
- Create: `docs/superpowers/verification/2026-12-19-review-fixes.md`（標題、範圍、各 Task 小節的骨架，本 Task 填第一節）

**Interfaces:**
- Consumes: `PointerPayload::new(opcode, buttons, dx, dy, dt, button_seq)`、`PointerPayload::click_arg(button, count)`、測試輔助 `pointer_rig()`、`packet(&mut channels, payload)`、`clicks(&rig)`。
- Produces: 行為約定「每個左鍵 CLICK 封包 → `injector.click(Button::Left, 1)` 一次」。`PointerAction::Click { count }` 型別不變。

- [ ] **Step 1: 寫失敗測試**

```rust
fn click_with_count(channels: &mut ChannelSet, count: u8, seq: u16) -> Vec<u8> {
    let mut click = PointerPayload::new(Opcode::Click, 0, 0, 0, 0, seq);
    click.arg = PointerPayload::click_arg(0, count);
    packet(channels, click)
}

#[test]
fn click_sequence_one_two_one_presses_three_times() {
    let (mut rig, mut phone, mut channels, grant) = pointer_rig();
    rig.send_event(&phone, 1, EventKind::PointerOpen { grant, wifi: None });
    rig.acks(&mut phone);
    for (seq, count) in [(2, 1), (3, 2), (4, 1)] {
        rig.notify(click_with_count(&mut channels, count, seq));
    }
    assert_eq!(rig.injector.calls().iter().filter(|c| **c == Call::Click(Button::Left, 1)).count(), 3);
    assert_eq!(clicks(&rig), 3);
}

#[test]
fn a_lone_second_tap_presses_once() {
    // The first tap was lost on the way: only the packet with count 2 arrives.
    let (mut rig, mut phone, mut channels, grant) = pointer_rig();
    rig.send_event(&phone, 1, EventKind::PointerOpen { grant, wifi: None });
    rig.acks(&mut phone);
    rig.notify(click_with_count(&mut channels, 2, 2));
    assert_eq!(rig.injector.calls().iter().filter(|c| matches!(c, Call::Click(..))).collect::<Vec<_>>(), vec![&Call::Click(Button::Left, 1)]);
}
```

另加 `right_click_and_click_during_drag_are_unchanged`：右鍵 CLICK → 一次 `Call::Click(Button::Right, 1)`；帶左鍵按下（`buttons = 1`、較新 `button_seq`）的左鍵 CLICK → 沒有 `Call::Click`。

- [ ] **Step 2: 跑測試確認失敗**

Run: `cargo test --manifest-path receiver/Cargo.toml -p rk-receiver click_sequence a_lone_second_tap right_click_and_click_during_drag`
Expected: 前兩個 FAIL（看到 `Click(Left, 2)`），第三個 PASS（現況即正確，作回歸）。

- [ ] **Step 3: `apply_pointer` 的 `PointerAction::Click { .. }` 改為 `self.injector.click(Button::Left, 1)`**

加一行註解指向 v4 §8.3：序位只供 OS 判斷雙擊，接收端不得依序位重複按放。

- [ ] **Step 4: 改 `docs/protocol/v4.md` §8.3**

`0x10` 一列的「接收端的動作」改為：「每個封包是一次輕點：左鍵按放一次，右鍵按放一次。高 4 bit 是連擊序位（1 到 3），接收端不得依序位重複按放；macOS 把序位寫入點擊事件的 clickState，Windows 與 Linux 由系統依時間與位置判斷雙擊。左鍵按住期間不執行」。欄位定義（「高 4 bit 為次數（1 到 3）」）改為「高 4 bit 為連擊序位（1 到 3）」。驗證規則（次數不在 1 到 3 丟棄）字面改為「序位」，條件不變。

- [ ] **Step 5: 跑測試確認通過**

Run: `scripts/test-all.sh --only receiver` 與 `scripts/test-all.sh --only clippy`
Expected: 全部 PASS；`rk-inject` 的 `Call::Click(Button::Left, 2)` 單元測試（`lib.rs`）仍 PASS。

- [ ] **Step 6: 建立驗收紀錄並填 Task 1 節**

自動驗證列出上述測試名與結果；實機 TBD：Windows 與 Ubuntu 上連點兩下選取一個字、連點三下選取一行（各 5 次），Mac 同樣操作作對照。

- [ ] **Step 7: Commit**

```bash
git add receiver/rk-receiver/src/app.rs receiver/rk-receiver/src/app/tests.rs docs/protocol/v4.md docs/superpowers/verification/2026-12-19-review-fixes.md
git commit -m "fix(receiver): one press per tap packet; v4 click count is the tap's place in a series"
```

---

### Task 2: Mac 停收時在途事件與 ACK 綁定原連線（R3）

**Files:**
- Modify: `macOS/MacReceiver/Pipeline/EventPipeline.swift`
- Test: `macOS/MacReceiverTests/EventPipelineTests.swift`
- Modify: `docs/superpowers/verification/2026-12-19-review-fixes.md`

**Interfaces:**
- Consumes: `EventPipeline.discardQueued()`（已在 `ReceiverCoordinator` 的 `security.onLinkLost` 呼叫）、`InputSourceSwitcher.withASCII(isAuthorized:_:)`。
- Produces: `process(_:)` 的約定改為「事件開始後連線世代改變：未注入 → 不記錄去重、不回 ACK；已注入 → 記錄去重、不回 ACK」。公開介面不變。

- [ ] **Step 1: 測試輔助**

`State` 加 `var onRead: ((Int) -> Void)?`，在 `next()` 的 `reads += 1` 之後呼叫 `onRead?(reads)`。`RecordingPoster` 加 `var onPost: (() -> Void)?`，在 `post(_:)` 記錄後呼叫。

- [ ] **Step 2: 寫失敗測試**

```swift
func testLinkLossDuringTheSwitchPostsNothingAndSendsNoAck() async throws {
    // Read 1 is the guard; read 2 is the re-check right before posting, after the switch.
    let h = harness(snapshots: [snapshot()], current: zhuyin)
    h.state.onRead = { n in if n == 2 { h.pipeline.discardQueued() } }
    await h.pipeline.process(try frame(.text("A")).0)
    XCTAssertEqual(h.poster.batches.count, 0)
    XCTAssertEqual(h.state.acks, [], "the link the event came on is gone")
    XCTAssertEqual(h.controller.current, zhuyin, "the input source is still restored")
}

func testLinkLossAfterPostingKeepsTheDedupRecordButSendsNoAck() async throws {
    let h = harness(snapshots: [snapshot()])
    h.poster.onPost = { h.pipeline.discardQueued() }
    let (event, id) = try frame(.text("A"))
    await h.pipeline.process(event)
    XCTAssertEqual(h.poster.batches.count, 1)
    XCTAssertEqual(h.state.acks, [])
    h.poster.onPost = nil
    await h.pipeline.process(event)            // the same event again, on the new link
    XCTAssertEqual(h.poster.batches.count, 1, "typed once")
    XCTAssertEqual(h.state.acks, [Ack(eventId: id, result: .posted)])
}

func testEventAbandonedBeforePostingIsTypedWhenItComesAgain() async throws {
    let h = harness(snapshots: [snapshot()], current: zhuyin)
    h.state.onRead = { n in if n == 2 { h.pipeline.discardQueued() } }
    let (event, id) = try frame(.text("A"))
    await h.pipeline.process(event)
    h.state.onRead = nil
    await h.pipeline.process(event)
    XCTAssertEqual(h.poster.batches.count, 1)
    XCTAssertEqual(h.state.acks, [Ack(eventId: id, result: .posted)])
}
```

另加 `testLinkLossBeforeEscapeNeverPostsEscape`：`FakeComposition(.composing)`、`onRead` 在第 2 次讀取時 `discardQueued()` → `composition.cancels == 0`、`acks == []`。

- [ ] **Step 3: 跑測試確認失敗**

Run: `xcodebuild -workspace RemoteKeyboard.xcworkspace -scheme MacReceiver -destination 'platform=macOS' test -only-testing:MacReceiverTests/EventPipelineTests`
Expected: 四個新測試 FAIL（現況會回 ACK、會記錄去重）。

- [ ] **Step 4: 實作**

在 `EventPipeline.swift`：
- `process(_:)` 開始時取 `let startedIn = generation`；`handle(_:startedIn:) async -> AckCode?`、`decide(_:startedIn:) async -> AckCode?`，`nil` 表示事件在注入前被放棄。
- `decide` 的 `isAuthorized` 與注入閉包，各在 `await snapshot()` 之後先檢查 `generation == startedIn`；不同時記下 `abandoned = true` 並回 `false`／不注入。`withASCII` 回來後 `abandoned` 為真 → 回 `nil`（輸入源照常還原）。
- `handle`：`decide` 回 `nil` 時不呼叫 `deduplicator.record`，回 `nil`。
- `process`：結果為 `nil` 或 `generation != startedIn` 時不呼叫 `sendAck`，log `event ack dropped reason=link-lost kind=… length=…`；其餘照舊。
- 更新檔頭與 `discardQueued()` 的文件註解：在途事件在下一個等待點檢查世代，ACK 只送回原連線。

- [ ] **Step 5: 跑測試確認通過**

Run: `scripts/test-all.sh --only mac`
Expected: 全部 PASS（含原有 `testDiscardQueuedDropsEventsThatHaveNotStartedAndLaterOnesStillRun`）。

- [ ] **Step 6: 驗收紀錄 Task 2 節**

實機 TBD：Mac 用注音輸入法、iPhone 草稿送出 300 字，送出瞬間在選單按「停止接收」，確認 Mac 沒有多打字、重新開始接收後新輸入正常；做 5 次。

- [ ] **Step 7: Commit**

```bash
git add macOS/MacReceiver/Pipeline/EventPipeline.swift macOS/MacReceiverTests/EventPipelineTests.swift docs/superpowers/verification/2026-12-19-review-fixes.md
git commit -m "fix(mac): an event in flight checks its link at every wait; its ack goes to that link only"
```

---

### Task 3: 草稿送出回報真實結果，超大字素不進草稿（R2-1、R2-3）

**Files:**
- Modify: `Packages/RemoteKeyboardCore/Sources/RemoteKeyboardCore/Keyboard/KeyAction.swift`（`RemoteEventSink`、`RouteOutcome`）
- Modify: `Packages/RemoteKeyboardCore/Sources/RemoteKeyboardCore/Keyboard/DraftBuffer.swift`
- Modify: `Packages/RemoteKeyboardCore/Sources/RemoteKeyboardCore/Keyboard/InputRouter.swift`
- Modify: `iOS/RemoteKeyboardExtension/Bluetooth/KeyboardBLEPeripheral.swift`（`RemoteEventSink` extension）
- Modify: `iOS/RemoteKeyboardExtension/KeyboardViewController.swift`（`ProbingRemoteSink.enqueue`、outcome 的 `switch`）
- Test: `Packages/RemoteKeyboardCore/Tests/RemoteKeyboardCoreTests/InputRouterTests.swift`、`DraftBufferTests.swift`
- Modify: `docs/superpowers/verification/2026-12-19-review-fixes.md`

**Interfaces:**
- Produces:
  - `public protocol RemoteEventSink { @discardableResult func enqueue(_ kind: EventKind) -> Bool }`：`true` = 已交給發送 FIFO；`false` = 沒有送出（未連線、未驗證、編碼失敗）。
  - `DraftBuffer.fitsInOneEvent(_ s: String) -> Bool`（static）：`s` 的每個 `Character` 的 UTF-8 長度都 ≤ `maxEventBytes`。
  - `DraftBuffer.keepUnsent(_ events: ArraySlice<EventKind>)`（mutating）：草稿換成這些事件的文字（`.text(s)` → `s`、`.returnKey` → `"\n"`、其他忽略），游標放末端。
  - `RouteOutcome.draftSendStopped(sent: Int, kept: Int)`：送出途中被拒；`sent` 段已交出，`kept` 段放回草稿。
  - `RouteOutcome.characterTooLarge`：要插入的字素單獨就超過一個事件的上限，草稿不變。

- [ ] **Step 1: 寫失敗測試**

`FakeRemoteSink` 加 `var acceptsFirst: Int = .max`，`enqueue` 在已收 `acceptsFirst` 個之後回 `false`（不記錄）。

```swift
func testSendDraftStopsAtTheFirstRefusalAndKeepsTheRest() {
    var draft = DraftBuffer(); _ = draft.insert("ab\ncd")
    let (router, _, remote) = makeRouter(); remote.acceptsFirst = 1
    XCTAssertEqual(router.route(.sendDraft, mode: .remote, transmit: .draft, ready: true, draft: &draft),
                   .draftSendStopped(sent: 1, kept: 2))
    XCTAssertEqual(remote.events, [.text("ab")])
    XCTAssertEqual(draft.text, "\ncd"); XCTAssertEqual(draft.cursor, 3)
}

func testSendDraftRefusedAtOnceKeepsTheWholeDraft() {
    var draft = DraftBuffer(); _ = draft.insert("hi")
    let (router, _, remote) = makeRouter(); remote.acceptsFirst = 0
    XCTAssertEqual(router.route(.sendDraft, mode: .remote, transmit: .draft, ready: true, draft: &draft),
                   .draftSendStopped(sent: 0, kept: 1))
    XCTAssertEqual(draft.text, "hi")
}

func testInstantKeyRefusedBySinkIsRejected() {
    var draft = DraftBuffer()
    let (router, _, remote) = makeRouter(); remote.acceptsFirst = 0
    XCTAssertEqual(router.route(.character("a"), mode: .remote, transmit: .instant, ready: true, draft: &draft), .rejected)
}

func testOversizedGraphemeIsRefusedAndDraftUnchanged() {
    let huge = "e" + String(repeating: "\u{0301}", count: 1_000)   // one Character, 2,001 UTF-8 bytes
    var draft = DraftBuffer(); _ = draft.insert("x")
    let (router, _, _) = makeRouter()
    XCTAssertEqual(router.route(.character(huge), mode: .remote, transmit: .draft, ready: true, draft: &draft), .characterTooLarge)
    XCTAssertEqual(draft.text, "x")
}
```

`DraftBufferTests`：`testKeepUnsentRestoresTakenTextExactly`（含換行、emoji 與一段超過 2,000 bytes 被切成兩個 `.text` 的長文字：`takeEvents()` 後 `keepUnsent(events[...])` 的 `text` 等於原文）、`testFitsInOneEvent`（2,000 bytes 的單一字素為 `true`、2,001 為 `false`、空字串為 `true`）。原有 `testSendDraftCountsEveryEventIncludingChunks` 不改，仍應 PASS。

- [ ] **Step 2: 跑測試確認失敗**

Run: `swift test --package-path Packages/RemoteKeyboardCore --filter "InputRouterTests|DraftBufferTests"`
Expected: 編譯失敗（`draftSendStopped`、`keepUnsent` 等未定義）。

- [ ] **Step 3: 實作 Core**

- `InputRouter.route` 的 `.sendDraft`：對 `draft` 的副本 `takeEvents()`，逐個 `remote.enqueue`，第一個 `false` 即停。全部接受 → `draft` 清空、`.draftSent(count)`；否則 `draft.keepUnsent(events[sent...])`、`.draftSendStopped(sent:kept:)`。
- `type(...)` 的即時路徑：`guard remote.enqueue(key.eventKind) else { return .rejected }`。
- `.character` 與 `.space` 之前（只在 Remote 模式）：`DraftBuffer.fitsInOneEvent(text)` 為假 → `.characterTooLarge`。

- [ ] **Step 4: 實作 iOS 端**

- `KeyboardBLEPeripheral`：`func enqueue(_ kind: EventKind) -> Bool { send(kind) != nil }`。
- `ProbingRemoteSink.enqueue` 回傳 `peripheral.send(kind)` 是否非 `nil`。
- `KeyboardViewController` 的 outcome `switch`：`.draftSendStopped` → `showNote("草稿未全部送出，餘下內容留在草稿")` 後 `refreshStatus()`；`.characterTooLarge` → `showNote("這個字元太長，無法送出")`。L632、L982 一類把 `.draftFull || .rejected` 視為無效的判斷，`.characterTooLarge` 同列。

- [ ] **Step 5: 跑測試確認通過**

Run: `scripts/test-all.sh --only core` 與 `scripts/test-all.sh --only ios`
Expected: Core 全部 PASS；iOS 模擬器 build 成功。

- [ ] **Step 6: 驗收紀錄 Task 3 節**

實機 TBD：草稿輸入三行，送出瞬間關掉 Mac 藍牙，確認未送出的部分仍在草稿並有提示；重開藍牙再送出，Mac 只收到餘下部分。

- [ ] **Step 7: Commit**

```bash
git add Packages/RemoteKeyboardCore iOS/RemoteKeyboardExtension docs/superpowers/verification/2026-12-19-review-fixes.md
git commit -m "fix(keyboard): sending a draft reports what was handed over and keeps the rest"
```

---

### Task 3B: 斷線時未確認的草稿段落放回草稿（R2，Anson 2026-12-24 決定）

遠端實機測試 3/3 次在送出草稿途中停止接收時，未到達 Mac 的段落消失：各段很快就全部進入藍牙佇列，草稿已清空。本 Task 與 Task 3 同在 PR #174。

**Files:**
- Modify: `Packages/RemoteKeyboardCore/Sources/RemoteKeyboardCore/Keyboard/{KeyAction,EventSender,DraftBuffer,InputRouter,StatusLine}.swift`
- Modify: `iOS/RemoteKeyboardExtension/Bluetooth/KeyboardBLEPeripheral.swift`、`iOS/RemoteKeyboardExtension/KeyboardViewController.swift`
- Test: `EventSenderTests.swift`、`DraftBufferTests.swift`、`InputRouterTests.swift`、`StatusLineTests.swift`
- Modify: `docs/superpowers/verification/2026-12-19-review-fixes.md`

**設計決定：**
- 只有由「傳送」交出的草稿事件會放回。即時輸入的按鍵沿用現有「N 個按鍵未確認是否送達」。兩者同時未確認時只顯示草稿提示（它影響使用者下一步），log 的數量仍包括全部。
- 任何 ACK 都算已處理，包括 `noFocus` 等拒收回覆，這些段落不放回（現有語義不變）。
- 放回的文字插在目前草稿之前（它比較早輸入），游標與它後面文字的相對位置不變；草稿原本是空的就放末端。不加入使用者沒有輸入過的分隔或換行。
- 放回後可超過 1,000 字上限，不截斷；超過時照舊不能再加字，可以刪除和送出。
- 提示分兩段：斷線當下顯示 2 秒提示「草稿可能已輸入，請先核對」；重新連線後，狀態格以「請核對草稿」取代「已連接」，直到草稿清空（送出或刪光）。不加確認步驟，不自動重送。
- 鍵盤關閉時放回的草稿與其他未送出的草稿一樣，只存在該 controller 的記憶體，隨它消失；新 controller 接手仍連線的 session 後才斷線，文字交給新 controller。
- 重新訂閱（狀態一直是 `.connected`）也是新連線：`beginConnection` 要先結算舊連線未確認的事件。
- log 不記文字，也不新增事件。

**Interfaces:**
- `RemoteEventSink.enqueue(_ kind: EventKind, fromDraft: Bool) -> Bool`（取代 `enqueue(_:)`，不提供預設值，避免 conformer 漏傳）。
- `EventSender.make(_ kind: EventKind, focusEpoch: UInt64?, fromDraft: Bool = false) -> KeyboardEvent`
- `EventSender.Unconfirmed: Equatable, Sendable { public let count: Int; public let draft: [EventKind] }`；`linkLost() -> Unconfirmed`（`count` 是全部未確認按鍵，`draft` 是其中的草稿事件，依交出次序；回報後兩者清空）。
- `DraftBuffer.needsCheck: Bool`（`private(set)`）；`DraftBuffer.putBack(unconfirmed events: [EventKind])`（mutating）。`needsCheck` 在放回非空文字時為 `true`，草稿變空時為 `false`，其他編輯不改。
- `StatusLine.unconfirmedDraftNote = "草稿可能已輸入，請先核對"`、`StatusLine.checkDraftText = "請核對草稿"`；`StatusLine.display(..., draftNeedsCheck: Bool = false)`。

- [ ] **Step 1: 寫失敗測試**

`EventSenderTests`（原有 `linkLost()` 斷言改為比較 `.count`）：

```swift
func testLinkLostReturnsUnansweredDraftEventsInOrder() {
    var s = EventSender(sessionId: UUID())
    let first = s.make(.text("one"), focusEpoch: 1, fromDraft: true)
    _ = s.make(.returnKey, focusEpoch: 1, fromDraft: true)
    _ = s.make(.text("x"), focusEpoch: 1)
    _ = s.make(.text("two"), focusEpoch: 1, fromDraft: true)
    s.acknowledged(Ack(eventId: first.eventId, result: .posted))
    XCTAssertEqual(s.linkLost(), .init(count: 3, draft: [.returnKey, .text("two")]))
    XCTAssertEqual(s.linkLost(), .init(count: 0, draft: []))
}
func testARefusedDraftEventIsNotReturned()      // ack .noFocus → linkLost() == .init(count: 0, draft: [])
func testAnUnsentDraftEventIsNotReturned()      // unsent(event) → linkLost() == .init(count: 0, draft: [])
```

`DraftBufferTests`：

```swift
func testPutBackIntoAnEmptyDraftRestoresTheTextAndAsksForACheck()
    // [.returnKey, .text("cd")] → text "\ncd"、cursor 3、needsCheck true
func testPutBackGoesBeforeNewerTextAndKeepsTheCursorPlace()
    // 草稿 "xyz"、cursor 1，放回 [.text("ab"), .returnKey] → text "ab\nxyz"、cursor 4
func testPutBackMayPassTheCapWithoutLosingText()
    // 草稿 600 個 "b"，放回 600 個 "a" → 1,200 字；insert("c") 為 false；takeEvents() 接回原文
func testNeedsCheckEndsWhenTheDraftIsEmptied()
    // 放回 "a" 後 insert("b") 仍 true；deleteBackward 兩次後 false；另一份放回後 takeEvents() → false
func testPutBackOfNothingChangesNothing()       // [] 與 [.backspace] → 與原草稿相等、needsCheck false
func testKeepUnsentKeepsNeedsCheck()            // 放回後 keepUnsent(非空) 仍 true；keepUnsent(空) → false
```

`InputRouterTests`（`FakeRemoteSink` 加 `var fromDraft: [Bool]`）：

```swift
func testOnlySendDraftMarksEventsAsDraft()
    // 即時 "a" → [false]；草稿 "b\nc" 送出 → [false, true, true, true]
func testDraftPutBackAfterAPartialSendIsWholeAgain()
    // "ab\ncd"，acceptsFirst = 1，送出後 putBack([.text("ab")]) → text "ab\ncd"
```

`StatusLineTests`：

```swift
func testDisplayAsksToCheckTheDraftInPlaceOfConnected()
    // connected＋draftNeedsCheck → text "請核對草稿"、tone .problem，保留 title 與 switchesHost
func testDraftCheckYieldsToEveryOtherState()
    // 未配對、note、未授權、密碼欄、未連接、Local 模式：與 draftNeedsCheck: false 的結果相同
func testUnconfirmedDraftNote()                 // 兩個常數的字面值
```

- [ ] **Step 2: 跑測試確認失敗**（`swift test --package-path Packages/RemoteKeyboardCore --filter "EventSenderTests|DraftBufferTests|InputRouterTests|StatusLineTests"`；預期編譯失敗）
- [ ] **Step 3: 實作 Core**
- [ ] **Step 4: 接到 iOS**
  - `send(_:fromDraft: Bool = false)`；`enqueue(_:fromDraft:)` 與 `ProbingRemoteSink` 傳遞。
  - `appear(...)` 加 `onUnconfirmedDraft: @escaping ([EventKind]) -> Void`，與其他 callback 同時設定與清除。
  - `reportLinkLost()`：`count` 為 0 即返回；log 全部數量；`draft` 非空 → `onUnconfirmedDraft`，否則 → `onNote(unconfirmedText(count))`。
  - `beginConnection`：在新 handshake 建立之後、`feed(.subscribed)` 之前呼叫 `reportLinkLost()`。
  - controller 收到後 `draft.putBack(unconfirmed:)` 並 `showNote(StatusLine.unconfirmedDraftNote)`；`refreshStatus` 傳 `draftNeedsCheck`；`.cycleHost` 後草稿需要核對時不清除提示。
  - `reportLinkLost()` 不得在 `router.route(..., draft: &draft)` 執行期間同步觸發（`draft` 的獨佔存取）。
- [ ] **Step 5: 跑測試確認通過**（`scripts/test-all.sh --only core`、`--only ios`）
- [ ] **Step 6: 驗收紀錄**；遠端實機重做「三行草稿、第一行處理途中停止接收」3 次：未到達 Mac 的文字必須在草稿內、有提示、沒有自動補送。

---

### Task 4: owner 交接時延續佇列（R2-2）

**Files:**
- Create: `Packages/RemoteKeyboardCore/Sources/RemoteKeyboardCore/Keyboard/OutboundSession.swift`
- Modify: `iOS/RemoteKeyboardExtension/Bluetooth/KeyboardBLEPeripheral.swift`（`sender`、`queue` 改由 `outbound` 持有；`startSession()`）
- Test: `Packages/RemoteKeyboardCore/Tests/RemoteKeyboardCoreTests/OutboundSessionTests.swift`
- Modify: `docs/superpowers/verification/2026-12-19-review-fixes.md`

**Interfaces:**
- Consumes: `EventSender`、`NotifyQueue`。
- Produces:
  - `public struct OutboundSession: Sendable { public var sender: EventSender; public var queue: NotifyQueue; public init() }`
  - `public mutating func handOver(linkCanSendEvents: Bool) -> EventSender.Unconfirmed`：`true` → 什麼都不變，回 `.init(count: 0, draft: [])`；`false` → 新 `EventSender(sessionId: UUID())`、清空 `queue`，回舊 sender 的 `linkLost()`。`draft` 通常是空的（Task 3B 已在斷線或重新訂閱時交還）；例外是配對金鑰讀取失敗後握手失敗、Mac 尚未取消訂閱、又換了 controller，這時要把 `draft` 交給新 controller（審查發現，2026-12-24）。

- [ ] **Step 1: 寫失敗測試**

```swift
func testHandOverOnALiveLinkKeepsSessionQueueAndPending() {
    var s = OutboundSession()
    _ = s.sender.make(.text("a"), focusEpoch: 1)
    s.queue.enqueue(Data([1])); s.queue.enqueue(Data([2]))
    let id = s.sender.sessionId
    XCTAssertEqual(s.handOver(linkCanSendEvents: true), .init(count: 0, draft: []))
    XCTAssertEqual(s.sender.sessionId, id)
    XCTAssertEqual(s.queue.pendingCount, 2)
    XCTAssertEqual(s.sender.pendingCount, 1)
}

func testHandOverWithoutALiveLinkStartsFreshAndReportsWhatWasLeft() {
    var s = OutboundSession()
    _ = s.sender.make(.text("a"), focusEpoch: 1, fromDraft: true); _ = s.sender.make(.backspace, focusEpoch: 1)
    s.queue.enqueue(Data([1]))
    let id = s.sender.sessionId
    XCTAssertEqual(s.handOver(linkCanSendEvents: false), .init(count: 2, draft: [.text("a")]))
    XCTAssertNotEqual(s.sender.sessionId, id)
    XCTAssertEqual(s.queue.pendingCount, 0)
    XCTAssertEqual(s.sender.pendingCount, 0)
}
```

- [ ] **Step 2: 跑測試確認失敗**

Run: `swift test --package-path Packages/RemoteKeyboardCore --filter OutboundSessionTests`
Expected: 編譯失敗（`OutboundSession` 未定義）。

- [ ] **Step 3: 實作 `OutboundSession`（Core）**

- [ ] **Step 4: 接到 `KeyboardBLEPeripheral`**

`private var outbound = OutboundSession()`；移除原 `sender`、`queue` 兩個 stored property，事件 sender 與 frame 佇列的用法改為直接寫 `outbound.sender`、`outbound.queue`（不用 get／set 的 computed property：每次修改都會複製整個佇列陣列）。`queue.drain` 的 closure 內不得讀寫 `outbound`（獨佔存取）。`pointerSender` 的區域變數 `sender` 是另一個物件，不要改。`startSession()` 改為 `let dropped = outbound.handOver(linkCanSendEvents: handshake?.canSendEvents == true)`，`dropped.count > 0` 時寫 `KeyboardLifecycleLog` 一個只含數量的事件（新增 case `.sessionDropped(unanswered: Int)`）。`endSession()` 先 `handshake = nil` 再呼叫 `startSession()` 的順序不變，所以一定走重置分支。`dropped.draft` 非空時，在 `appear(...)` 設定新 callback 之後呼叫 `onUnconfirmedDraft`。更新 `startSession()` 與 `appear(...)` 的註解。

- [ ] **Step 5: 跑測試確認通過**

Run: `scripts/test-all.sh --only core` 與 `scripts/test-all.sh --only ios`
Expected: PASS；build 成功。

- [ ] **Step 6: 驗收紀錄 Task 4 節**

實機 TBD：草稿上限是 1,000 字，而且佇列通常在數十 ms 內清空，手動切換 App 很難剛好落在這段時間。改用數百行短行的草稿，送出同時切換 App；只有手機 log 出現 `hadPrevious=true` 且之前沒有 disappear，才算測到本 Task。Mac 收到完整文字，或文字回到草稿並有提示，不出現重組逾時。

- [ ] **Step 7: Commit**

```bash
git add Packages/RemoteKeyboardCore iOS/RemoteKeyboardExtension docs/superpowers/verification/2026-12-19-review-fixes.md
git commit -m "fix(keyboard): a new controller on a live link continues the queue it inherits"
```

---

### Task 5: Windows 逐字等待移到 App 計時器（R4）

**Files:**
- Modify: `receiver/rk-receiver/src/app.rs`
- Modify: `receiver/rk-receiver/src/platform/windows.rs`（`make_injector` 改用 `WindowsInjector::new(0)`）
- Modify: `docs/protocol/v4.md`（§7.4 `ping`／`probe` 的回覆次序）
- Test: `receiver/rk-receiver/src/app/tests.rs`（`Rig` 預設 `char_gap_ms = Some(0)`；新增 `Rig::with_char_gap(ms)`）
- Modify: `docs/superpowers/verification/2026-12-19-review-fixes.md`

**Interfaces:**
- Consumes: `Config::char_interval_ms(platform)`、`Injector::text/backspace/enter`、`DedupDecision`、`App::send_ack`。
- Produces（`app.rs` 內部）:
  - `struct PendingInput { conn_id: u64, event: KeyboardEvent, pieces: VecDeque<Piece>, next_at_ms: u64 }`；`enum Piece { Text(String), Backspace, Enter }`。
  - `App.pending_inputs: VecDeque<PendingInput>`，上限 `const MAX_PENDING_INPUTS: usize = 64`。
  - `fn pump_inputs(&mut self, now: u64, fx: &mut Vec<Effect>)`：由 `on_tick` 與 `handle_event` 呼叫；每次最多注入到期的一個 piece。
  - `next_wake_ms` 加入 `pending_inputs.front().next_at_ms`。

規則：
- `char_interval_ms == 0` 且沒有待處理輸入時，Text／Backspace／Return 照現行同步執行並立即 ACK（Linux 與 `Rig` 預設路徑不變）。
- 否則事件排入 `pending_inputs`：Text 拆成每個 Unicode scalar 一個 `Piece::Text`，Backspace／Return 各一個 piece；兩個 piece 之間相隔 `char_interval_ms`，第一個 piece 立即注入。排隊中的事件不先記錄去重、不先 ACK。
- 最後一個 piece 完成（或某個 piece 回錯）時：記錄去重（結果為 `Posted` 或 `inject_result(err)`），寫 `event_in` log；`conn_id` 等於目前已驗證連線的 `id` 才送 ACK。回錯時該事件餘下 pieces 丟棄。
- 連線釋放（`release`）或 `SetReceiving(false)`：清空 `pending_inputs`；在途事件記錄去重為 `InjectFailed`（已注入部分無法收回），不送 ACK。
- 去重檢查前，若 `pending_inputs` 已有同一 `event_id`：忽略此封包（不注入、不 ACK，原事件完成時會回）。
- 佇列已滿：該事件立即 ACK `InjectFailed`，不排入、不記錄去重。
- 實作前核對程式後的修正（2026-12-24，與上文不同時以這裡為準）：
  - 上限由 64 改為 4096：1,000 字的草稿若全是短行，可以一次送出約 1,000 個事件，64 會拒絕合法草稿的後半段。
  - 間隔由 App 統一計時（`next_piece_ms`），跨事件同樣有效，不是每個事件各自計時。
  - 只在 Windows 逐字排程；Linux 一向不讀 `char_gap_ms`，維持整段交給注入器。
  - `\r\n` 是一個 piece，否則會變成兩次 Enter。
  - 去重之外，再檢查佇列中同一 `sessionId` 的 `seq`，較舊的號碼回 `outOfOrder`。
  - 只有本機主動停止（停止接收、刪除手機、結束程式）才清空佇列；藍牙斷線後，已收到的文字照現行打完，不送 ACK。
  - Windows 的 tokio 計時器解析度約 15.6 毫秒，20 毫秒會變成約 31 毫秒；`runner.rs` 加精確計時器，避免打字變慢。
  - `--inject-selftest` 沒有 App 迴圈，保留原本的間隔。
  - `inject` log 仍是每段文字一行，不變成每字一行。
- Ping、Probe、PointerOpen、PointerClose 不排隊，照現行立即處理與 ACK。`docs/protocol/v4.md` §7.4 目前寫 `ping` 與 `probe` 和其他事件依序處理後才回覆，本 Task 要把該行改為允許主機在輸入文字途中先回 `pong`（線上格式不變）。這樣長文字不會令手機 2 秒的存活探測過期（Task 4 審查發現）。

- [ ] **Step 1: `Rig` 預設無間隔**

`Rig::build_with` 建 `Config` 後設 `char_gap_ms = Some(0)`；加 `fn with_char_gap(ms: u32) -> Self`。先跑 `cargo test -p rk-receiver` 確認全部原有測試仍 PASS（行為未改）。

- [ ] **Step 2: 寫失敗測試**

```rust
#[test]
fn paced_text_is_typed_one_scalar_per_gap_and_acked_at_the_end() {
    let mut rig = Rig::with_char_gap(20);
    let stored = rig.pair_phone(1);
    let mut phone = rig.authenticate(&stored.pair_key);
    rig.acks(&mut phone);
    let typed = rig.send_event(&phone, 1, EventKind::Text("ab🙂".into()));
    assert_eq!(rig.injector.calls(), vec![Call::Text("a".into())]);
    assert!(rig.acks(&mut phone).is_empty());
    rig.advance(20);
    rig.advance(20);
    assert_eq!(rig.injector.calls(), vec![Call::Text("a".into()), Call::Text("b".into()), Call::Text("🙂".into())]);
    assert_eq!(rig.acks(&mut phone), vec![Ack { event_id: typed.event_id, result: AckResult::Posted }]);
}

#[test]
fn stop_during_a_paced_text_types_nothing_more() {
    // same set-up; after the first scalar:
    rig.command(UiCommand::SetReceiving(false));
    rig.advance(200);
    assert_eq!(rig.injector.calls().iter().filter(|c| matches!(c, Call::Text(_))).count(), 1);
    assert!(rig.acks(&mut phone).is_empty());
}

#[test]
fn pointer_open_is_answered_while_text_is_still_typing() {
    // pointer_rig-style set-up with Rig::with_char_gap(20) and the trackpad switch on; send Text("abcdef") then PointerOpen.
    // The PointerOpen ack (Posted) is read before any advance; the Text ack only after 5 × 20 ms.
}

#[test]
fn a_resend_of_a_text_still_typing_is_not_typed_twice() {
    // send Text("abc"), then send_existing_event of the same event before advancing; after advance(20) twice:
    // exactly three Call::Text and one ack.
}

#[test]
fn keys_after_a_paced_text_keep_their_order() {
    // Text("ab") then Backspace then ReturnKey: calls are Text a, Text b, Backspace, Enter, each 20 ms apart; acks in that order.
}
```

`stop_during…` 等三個測試照第一個的設定寫完整（`pair_phone`、`authenticate`、清掉 status 的 `acks`）；`pointer_open…` 另需 `UiCommand::SetTrackpad(true)` 與 status 中的 grant，比照 `pointer_rig()`。

- [ ] **Step 3: 跑測試確認失敗**

Run: `cargo test --manifest-path receiver/Cargo.toml -p rk-receiver paced_text stop_during pointer_open_is_answered a_resend_of keys_after_a_paced`
Expected: FAIL（現況整段一次 `Call::Text("ab🙂")` 並立即 ACK）。

- [ ] **Step 4: 實作 `App`（規則見上）**

`handle_event` 拆成「決定是否排隊」與「完成」兩段；完成段共用給同步路徑與 `pump_inputs`。`release` 與 `set_receiving(false)` 呼叫同一個 `fn drop_pending_inputs(&mut self, why: &'static str)`，log `inputs_dropped count=… why=…`。

- [ ] **Step 5: Windows factory**

`platform/windows.rs` 的 `make_injector` 改 `WindowsInjector::new(0)`，加註解：逐字間隔由 `App` 依 `Config::char_interval_ms` 排程，主迴圈在字與字之間仍能處理停止、控制與看門狗。`WindowsInjector` 的 `char_interval_ms` 參數與 `typing_schedule` 保留（單元測試仍用）。

- [ ] **Step 6: 跑測試確認通過**

Run: `scripts/test-all.sh --only receiver`、`scripts/test-all.sh --only clippy`；CI 的 `receiver.yml` Windows job 需綠燈（`windows.rs` 只在 Windows 編譯）。
Expected: 全部 PASS。

- [ ] **Step 7: 驗收紀錄 Task 5 節**

實機 TBD（Windows 11）：草稿送出 1,000 字中文，輸入途中按托盤「停止接收」，確認停止在 0.1 秒內生效、之後不再出字；另一次輸入途中切換觸控板，觸控板頁不出現逾時。

- [ ] **Step 8: Commit**

```bash
git add receiver/rk-receiver docs/superpowers/verification/2026-12-19-review-fixes.md
git commit -m "fix(receiver): pace Windows typing on the app clock so stop and control stay live"
```

---

### Task 6: Linux 貼上後只還原仍屬本次的剪貼簿（R5）

**Files:**
- Modify: `receiver/rk-inject/src/linux.rs`（`paste_run`、`give_back_clipboard`、其測試模組）
- Modify: `receiver/rk-inject/src/keysym.rs`（`PORTAL_CALLS_PER_PASTE` 由 8 改 9，及其文件註解）
- Modify: `docs/superpowers/verification/2026-12-19-review-fixes.md`

**Interfaces:**
- Consumes: `PortalSession::clipboard_read()`、測試的 `World.on_read` hook 與 `Selection::{Foreign, NonText}`。
- Produces: `fn paste_run(&mut self, run: &str, original: Option<String>)` 在 `paste_keys()` 之後先讀一次剪貼簿：讀到 `Some(run)` → `give_back_clipboard(original)`；讀到其他值 → 不動，log `ev=clipboard_changed_during_paste`；讀取失敗 → `give_back_clipboard(original)`（現行行為）。

實作前核對程式後的修正（2026-12-24，與上下文不同時以這裡為準）：

- 不在每次貼上後重讀剪貼簿，改看 portal 的 `SelectionOwnerChanged`：本 session 寫入後，如果其他程式宣告成為擁有者才讀一次。重讀不能分辨「仍是本次的文字」與「新內容讀不到」，後者（太大、不是 UTF-8）會被舊內容覆蓋。
- 其他程式接手後讀到相同文字（剪貼簿管理工具重新提供）→ 照常還原；讀到其他內容或讀不到 → 不動。
- portal 沒有提供 `session_is_owner` 時視為沒有被接手，照常還原，避免留下輸入過的文字。
- 清除失敗後的重試與結束前的清除有同樣問題，一併處理。

- [ ] **Step 1: 寫失敗測試**

```rust
#[test]
fn clipboard_changed_during_the_paste_is_left_alone() {
    let mut rig = Rig::granted();
    rig.world.set_clipboard("ORIGINAL");
    let world = rig.world.clone();
    let reads = Arc::new(AtomicU32::new(0));
    let seen = reads.clone();
    *rig.world.on_read.lock().unwrap() = Some(Box::new(move || {
        // Read 1 is the original; read 2 is the check after Ctrl+V. The user copied something in between.
        if seen.fetch_add(1, Ordering::SeqCst) == 1 { world.set_selection(Selection::Foreign("NEW".into())); }
    }));
    rig.engine.text("\u{4e2d}").unwrap();
    assert_eq!(rig.world.clipboard().as_deref(), Some("NEW"));
    assert!(!rig.world.ops().contains(&Op::ClipSet("ORIGINAL".into())));
    assert!(!rig.world.ops().contains(&Op::ClipClear));
}

#[test]
fn non_text_copied_during_the_paste_is_left_alone() {
    // as above, but read 2 sees Selection::NonText; afterwards the selection is still NonText and there is no ClipClear.
}
```

`ReadHook` 型別依現有定義調整閉包寫法。原有 `clipboard_is_restored_after_paste`、`empty_original_clipboard_is_cleared_after_paste`、`non_text_original_does_not_leave_the_typed_run_behind` 必須繼續 PASS（第二次讀到的仍是本次貼上的文字）。

- [ ] **Step 2: 跑測試確認失敗**

Run: `cargo test --manifest-path receiver/Cargo.toml -p rk-inject clipboard_changed_during non_text_copied_during`
Expected: FAIL（現況寫回 ORIGINAL／清空）。在非 Linux 主機上，此模組受 `cfg(target_os = "linux")` 限制時，改在 Linux 容器或 CI 的 Ubuntu job 跑。

- [ ] **Step 3: 實作 `paste_run`（規則見 Interfaces）**

`self.calls` 照 `read_original` 的方式為這次讀取加一。更新 `paste()` 的文件註解第一段，說明「已被換掉就不動」。

- [ ] **Step 4: `PORTAL_CALLS_PER_PASTE` 改 9**

`worst_case_paste_makes_portal_calls_per_paste_calls_after_the_read` 與 `keysym.rs` 的 `paste_worst_case` 測試應自動符合；若前者斷言的呼叫序列寫死，依新增的一次讀取更新。

- [ ] **Step 5: 跑測試確認通過**

Run: `scripts/test-all.sh --only receiver`、`--only clippy`
Expected: PASS。

- [ ] **Step 6: 驗收紀錄 Task 6 節**

實機 TBD（Ubuntu 26.04 GNOME Wayland）：五種情況各一次並分列結果：原本純文字、原本圖片、原本空白、貼上等待期間另複製文字、portal 還原失敗。

- [ ] **Step 7: Commit**

```bash
git add receiver/rk-inject docs/superpowers/verification/2026-12-19-review-fixes.md
git commit -m "fix(linux): leave the clipboard alone when the user copied something during a paste"
```

---

### Task 7: 非 Mac 主機明示沒有密碼欄保護（R5 說明）

**Files:**
- Modify: `Packages/RemoteKeyboardCore/Sources/RemoteKeyboardCore/Shared/Identity.swift`（`HostPlatform` extension）
- Modify: `Packages/RemoteKeyboardCore/Sources/RemoteKeyboardCore/Keyboard/StatusLine.swift`（`text(...)` 非 Mac 分支）
- Modify: `iOS/RemoteKeyboardApp/PairingView.swift`（`.confirming` 的「要配對的電腦」section）
- Modify: `iOS/RemoteKeyboardApp/HomeView.swift`（`row(_:)`）
- Modify: `iOS/RemoteKeyboardApp/TutorialView.swift`（「密碼保護」section）
- Modify: `iOS/RemoteKeyboardApp/KeyboardPreviewView.swift`（非 Mac ready 預覽狀態的 `detail`）
- Modify: `README.md` L19、L70；`README.en.md` 對應兩處
- Modify: `docs/manual/01-before-you-start.md`、`06-using-the-keyboard.md` 與英文版（寫明密碼欄保護只在 Mac）
- Test: `Packages/RemoteKeyboardCore/Tests/RemoteKeyboardCoreTests/StatusLineTests.swift`
- Modify: `docs/superpowers/verification/2026-12-19-review-fixes.md`

**Interfaces:**
- Produces:
  - `HostPlatform.focusGuardNotice: String?`：`.mac` → `nil`；`.windows`、`.linux` → `"沒有密碼欄保護：文字會送到最前面的視窗"`。
  - `HostPlatform.focusGuardShortNotice: String?`：`.mac` → `nil`；`.windows`、`.linux` → `"沒有密碼欄保護"`（主機清單用）。
  - `StatusLine.text(...)` 在 Remote、已連線、平台非 Mac、trusted、`receiver.ready == true` 時回 `base + "（無密碼欄保護）" + latency`；Mac、未就緒、等待、未授權、未配對的文字不變。這一行只在 DEBUG build 作為狀態格的 accessibility label（VoiceOver 與 UI 測試讀到的文字），Release 的 VoiceOver 讀的是 `display(...)` 的文字；畫面上的狀態格來自 `display(...)`，不改，仍顯示「已連接」。
  - 傳送文字的行為不變。

- [ ] **Step 1: 寫失敗測試**

在 `StatusLineTests` 加測試，斷言完整文字（不只 `NotNil`），Windows 與 Linux 都測：

- `focusGuardNotice`、`focusGuardShortNotice`：Mac 為 `nil`，Windows、Linux 為上述文字。
- ready：`電腦（無密碼欄保護）`；有延遲時 `電腦（無密碼欄保護） (120 ms)`；有 appName 時 `電腦 → Notepad（無密碼欄保護）`。
- 未就緒、等待狀態、未授權的文字不含新文字。
- ready 的 Windows 主機，`display(...)` 仍為「已連接」／`.connected`。

檢查 `StatusLineTests` 內既有斷言非 Mac ready 文字的測試，改為新文字。

- [ ] **Step 2: 跑測試確認失敗**

Run: `swift test --package-path Packages/RemoteKeyboardCore --filter StatusLineTests`
Expected: FAIL。

- [ ] **Step 3: 實作 Core 兩處**

- [ ] **Step 4: App 四處**

`PairingView` 在 `Text(host.platform.displayName)` 下方，`focusGuardNotice` 非 `nil` 時加一行 `.foregroundStyle(.orange)` 的 `Text`；`HomeView.row` 的 footnote 改為 `displayName` 加（非 `nil` 時）「・」與 `focusGuardShortNotice`。`TutorialView` 的「密碼保護」section 在原兩行後加一行「Windows 與 Linux 電腦沒有密碼欄保護，文字會送到最前面的視窗，包括密碼欄。」。`KeyboardPreviewView` 中 ready 的非 Mac 預覽狀態，`detail` 由「電腦」改為「電腦（無密碼欄保護）」。

- [ ] **Step 5: README**

`README.md` L19 改為「密碼保護（Mac）：……Windows 與 Linux 沒有這項保護，見下方『隱私與安全』。」；L70 改為「文字只經藍牙加密傳到你配對的電腦（Mac、Windows 或 Linux）……」。`README.en.md` 同步。

- [ ] **Step 6: 跑測試確認通過**

Run: `scripts/test-all.sh --only core`、`--only ios`
Expected: PASS；build 成功。模擬器截圖 `PairingView` 確認頁（以 DEBUG 假主機或 UITest 既有配對流程）放入 `docs/superpowers/verification/evidence/R5-pairing-notice.png`，若無法在模擬器進入該頁則寫明 BLOCKED 與原因。

- [ ] **Step 7: 驗收紀錄 Task 7 節並 Commit**

```bash
git add Packages/RemoteKeyboardCore iOS/RemoteKeyboardApp README.md README.en.md docs/superpowers/verification
git commit -m "feat(app): say plainly that Windows and Linux hosts have no password-field guard"
```

---

### Task 8: 配對儲存一致性（R9）

**Files:**
- Modify: `iOS/Shared/PairingStore.swift`（`savePairKey`）
- Modify: `macOS/MacReceiver/Pairing/MacPairingStore.swift`（`save`、`delete`、protocol 的 `delete` 簽名）
- Modify: `delete(phoneId:)` 的呼叫端（`grep -rn "delete(phoneId:" macOS/`）
- Modify: `docs/distribution/privacy-note.md` L30
- Test: `macOS/MacReceiverTests/MacPairingStoreTests.swift`
- Modify: `docs/superpowers/verification/2026-12-19-review-fixes.md`

**Interfaces:**
- Produces:
  - iPhone `PairingStore.savePairKey(_:hostId:) -> OSStatus`：先 `SecItemUpdate`（更新 `kSecValueData` 與 `kSecAttrAccessible`）；回 `errSecItemNotFound` 才 `SecItemAdd`。不再先刪。
  - Mac `@discardableResult func delete(phoneId: Data) -> Bool`：先 key 後 JSON，兩個都一定嘗試；之後兩個檔案都不存在（`unlink` 成功或 `errno == ENOENT`）才回 `true`。呼叫端在 `false` 時寫 log `pairing delete failed`（不含 key、id、名稱）。
  - Mac `writeAtomically` 拆成 `stage(_:for:directory:)`（建 0600 暫存檔 `.<目標檔名>.<UUID>.tmp`、寫入、`fsync`，任一步失敗即移除）與 `commit(_:to:)`（`rename`；失敗時移除暫存檔並以 `rename` 的 errno 拋錯）。不另設 `.pending` 名稱。
  - Mac `save(_:)` 新增與替換用同一順序：stage key → 原子寫 JSON → commit key（唯一提交點）。任何失敗都移除暫存 key 並拋錯。新增配對（原本沒存）在 stage 之後、寫 JSON 之前刪掉同 id 的殘留 key 檔（新 key 安全落盤前不刪任何東西，因為檔案暫時讀不到時 `loadPhones` 也會當成沒存）；刪不掉就拋 `remove leftover key` 並保留原有檔案。過了這一步之後失敗（寫 JSON 或 commit），新增配對也刪掉 JSON。替換失敗時舊 key 可用、手機仍載入得到（key commit 失敗時名稱可能已是新的）。
  - Mac `init`：清掉 `phones/` 與儲存目錄裡符合 `.host.json.<UUID>.tmp`、`.<32 hex>.key.<UUID>.tmp`、`.<32 hex>.json.<UUID>.tmp` 的殘留一般檔案；不跟隨 symlink 目錄，不動其他檔案，目錄不存在時什麼都不建。同時跑第二個 App 副本可能刪掉第一個正要 commit 的暫存檔，該次 `save` 拋錯、舊 key 保留。

- [ ] **Step 1: 寫失敗測試（Mac）**

以 `chflags(path, UInt32(UF_IMMUTABLE))` 讓單一步驟失敗（檔案仍可讀，`defer` 內清除旗標）。涵蓋：JSON 寫不進／key 換不掉時舊 key 保留且無暫存檔；清旗標後可再存；殘留 key 被換掉、刪不掉時不寫 JSON；`delete` 的 `true`／`false` 各情形；啟動清暫存檔且不動無關檔案、不跟隨 symlink、不建目錄。`ReceiverSecurityTests` 加 `FakePairingStore.failDelete`：刪除失敗時手機仍在清單，連線仍中斷。

- [ ] **Step 2: 跑測試確認失敗**

Run: `xcodebuild … test -only-testing:MacReceiverTests/MacPairingStoreTests`
Expected（`delete` 只放一個回 `true` 的 stub）：JSON 寫不進的替換、`delete` 回 `false`、啟動清暫存檔的測試 FAIL。

- [ ] **Step 3: 實作 Mac 與呼叫端**

- [ ] **Step 4: 實作 iPhone `savePairKey`**

沒有單元測試 target；以 Step 6 的模擬器 `PairingUITests` 與實機重新配對驗證。

- [ ] **Step 5: privacy-note L30**

Mac 改為「每部 iPhone 一組檔案，放在 `~/Library/Application Support/RemoteKeyboardReceiver/phones/`」；Linux 改為「Secret Service（例如 GNOME 鑰匙圈）；沒有可用的 Secret Service 時，改存在只有你的帳號能讀的檔案（權限 0600），預設 `~/.local/share/remote-keyboard/phones.json`」。路徑以 `MacPairingStore.defaultDirectory` 與 `rk-receiver/src/platform/linux_logic.rs` 實際值為準。

- [ ] **Step 6: 跑測試確認通過**

Run: `scripts/test-all.sh --only mac`、`--only ios`；模擬器跑 `RemoteKeyboardUITests/PairingUITests`（結果列模擬器欄）。
Expected: PASS。

- [ ] **Step 7: 驗收紀錄 Task 8 節並 Commit**

實機 TBD：iPhone 對同一部 Mac 重新配對兩次後仍能連線；Mac 選單移除一部手機後清單即時更新。

```bash
git add iOS/Shared/PairingStore.swift macOS/MacReceiver macOS/MacReceiverTests docs/distribution/privacy-note.md docs/superpowers/verification/2026-12-19-review-fixes.md
git commit -m "fix(pairing): replace keys in place and commit a Mac re-pairing at one point"
```

---

### Task 9: 中文引擎降級狀態持續顯示（R7）

**Files:**
- Create: `Packages/RemoteKeyboardCore/Sources/RemoteKeyboardCore/Chinese/ChineseEngineNotice.swift`
- Modify: `iOS/RemoteKeyboardExtension/KeyboardViewController.swift`（`loadEngineIfNeeded`、`dropEngine`、`refreshStatus`）
- Modify: `iOS/RemoteKeyboardExtension/UI/KeyboardRootView.swift`（`KeyboardViewState` 加欄位）
- Modify: `iOS/RemoteKeyboardExtension/UI/TopAreaView.swift`（候選列顯示提示）
- Modify: `iOS/RemoteKeyboardApp/KeyboardPreviewView.swift`（預覽狀態 `engineNotice`、`engineNoticeQuick`）
- Test: `Packages/RemoteKeyboardCore/Tests/RemoteKeyboardCoreTests/ChineseEngineNoticeTests.swift`
- Modify: `docs/superpowers/verification/2026-12-19-review-fixes.md`

**Interfaces:**
- Produces:
  - `public enum ChineseEngineNotice { public static let keyedUnavailableText = "中文輸入暫時無法使用，請到 App 改用手寫"; public static let quickUnavailableText = "速成字碼表無法載入"; public static func text(page: KeyboardPage, method: ChineseInputMethodID?, failed: ChineseInputMethodID?) -> String? }`：`page == .chinese`、`method` 是鍵碼方案、`method == failed` 時回對應文字（速成用 `quickUnavailableText`），其餘 `nil`。
  - `KeyboardViewState.chineseNotice: String?`；`KeyboardViewController.engineFailed: ChineseInputMethodID?`。

- [ ] **Step 1: 寫失敗測試**

```swift
func testNoticeShowsOnlyOnTheChinesePageForTheFailedMethod() {
    XCTAssertEqual(ChineseEngineNotice.text(page: .chinese, method: .pinyin, failed: .pinyin), ChineseEngineNotice.keyedUnavailableText)
    XCTAssertEqual(ChineseEngineNotice.text(page: .chinese, method: .quick, failed: .quick), ChineseEngineNotice.quickUnavailableText)
    XCTAssertNil(ChineseEngineNotice.text(page: .english, method: .pinyin, failed: .pinyin))
    XCTAssertNil(ChineseEngineNotice.text(page: .chinese, method: .zhuyin, failed: .pinyin))
    XCTAssertNil(ChineseEngineNotice.text(page: .chinese, method: .handwriting, failed: .handwriting))
    XCTAssertNil(ChineseEngineNotice.text(page: .chinese, method: .pinyin, failed: nil))
}
```

另測：每個鍵碼方案（`isKeyed`）失敗時都有文字；從中文頁開的符號頁回 `nil`；`method` 為 `nil` 回 `nil`。

- [ ] **Step 2: 跑測試確認失敗**

Run: `swift test --package-path Packages/RemoteKeyboardCore --filter ChineseEngineNoticeTests`
Expected: 編譯失敗。

- [ ] **Step 3: 實作 Core**

- [ ] **Step 4: 接到 Extension**

`loadEngineIfNeeded` 的兩個失敗分支（沒有版面檔、`method == nil`）設 `engineFailed = id`，成功載入設 `nil` 並更新畫面；`dropEngine` 清為 `nil`（下次出現時重試）。換方案不需另外清除：提示只在 `engineFailed` 等於目前方案時顯示。`engineID != id` 分支不可清除：失敗時 `engineID` 為 `nil`，每個按鍵都會進入該分支。`refreshStatus` 以 `ChineseEngineNotice.text(page: navigator.page, method: activeChineseMethod, failed: engineFailed)` 填 `chineseNotice`，非 `nil` 時 `composing` 為空、候選字為空。`TopAreaView` 在候選列顯示它（次要顏色、14 pt、單行、`rk.ime.notice`、不接收觸控），不改列數與鍵盤高度。2 秒 `showNote` 保留，但每次失敗只顯示一次（`engineFailed` 原本不是該方案時），避免每個按鍵都蓋住連線狀態；短訊文字取自同一函式（`page: .chinese`），與候選列一致。原本的 `keyedUnavailableText` 私有常數與速成的行內字串改用 Core 常數。

- [ ] **Step 5: 跑測試確認通過**

Run: `scripts/test-all.sh --only core`、`--only ios`
Expected: PASS；build 成功。

- [ ] **Step 6: 驗收紀錄 Task 9 節並 Commit**

模擬器：暫時移除拼音版面檔（或以 DEBUG 開關讓 loader 回 `nil`）截圖候選列，放 `docs/superpowers/verification/evidence/R7-engine-notice.png`；不能重現時寫 BLOCKED。實機 TBD。

```bash
git add Packages/RemoteKeyboardCore iOS/RemoteKeyboardExtension docs/superpowers/verification
git commit -m "feat(keyboard): keep saying the Chinese engine is unavailable while it is"
```

---

### Task 10: 觸控板開啟前確認可完整送出 41 bytes（R8）

**Files:**
- Modify: `Packages/RemoteKeyboardCore/Sources/RemoteKeyboardCore/Pointer/PointerPayload.swift`
- Modify: `iOS/RemoteKeyboardExtension/Bluetooth/KeyboardBLEPeripheral.swift`（`pointerAvailability`、`openPointer`）
- Modify: `iOS/RemoteKeyboardExtension/Bluetooth/KeyboardLifecycleLog.swift`（`pointerTooShort`）
- Modify: `Packages/RemoteKeyboardCore/Sources/RemoteKeyboardCore/Pointer/TrackpadPage.swift`（`availability` 加 `packetFits`）
- Test: `Packages/RemoteKeyboardCore/Tests/RemoteKeyboardCoreTests/PointerPayloadTests.swift`、`TrackpadPageTests.swift`
- Modify: `docs/superpowers/verification/2026-12-19-review-fixes.md`

**Interfaces:**
- Produces: `PointerPayload.sealedLength = 41`（1 類型 + 8 counter + 16 payload + 16 tag）；`static func fits(maximumUpdateValueLength: Int) -> Bool`（`>= sealedLength`）。
- Produces: `TrackpadPage.availability(linkConnected:status:channel:packetFits: Bool = true)`：`channel == .closed`、有 grant 而 `packetFits == false` 時回 `.failed`；其餘與現在相同。沒有這一步，頁面會一直顯示「正在連接觸控板…」。沿用 `.failed` 的現有文字，不加新文字。

- [ ] **Step 1: 寫失敗測試**

```swift
func testSealedLengthMatchesWhatTheChannelProduces() throws {
    let set = ChannelSet(pairKey: SymmetricKey(size: .bits256), hostNonce: Data(repeating: 1, count: 16), phoneNonce: Data(repeating: 2, count: 16))
    let packet = try set.sealer(.pointer).seal(PointerPayload(/* 依檔內既有建構 */).encode())
    XCTAssertEqual(packet.count, PointerPayload.sealedLength)
    XCTAssertTrue(PointerPayload.fits(maximumUpdateValueLength: 41))
    XCTAssertFalse(PointerPayload.fits(maximumUpdateValueLength: 40))
}
```

- [ ] **Step 2: 跑測試確認失敗**，**Step 3: 實作**，**Step 4: 在 `openPointer()` 現有 guard 之後立即檢查 `PointerPayload.fits(maximumUpdateValueLength: subscribedCentral.maximumUpdateValueLength)`**。不符時觸控板頁顯示 `.failed`，不送 `pointerOpen`、不起 Wi-Fi listener、不改連線間隔；`KeyboardLifecycleLog` 每次連線最多記一次 `pointerTooShort(maxUpdateValueLength:)`。長度每次即時讀取：連線後協商到較大長度，下一次刷新或重新進入頁面便可開啟。另測：`packetFits == false` 時 `.closed`＋有 grant 為 `.failed`；沒有 grant 仍為 `.denied`；未連線仍為 `.offline`；沒有 status 仍為 `.connecting`。

- [ ] **Step 5: 跑測試確認通過**

Run: `scripts/test-all.sh --only core`、`--only ios`
Expected: PASS。

- [ ] **Step 6: 驗收紀錄 Task 10 節並 Commit**

```bash
git add Packages/RemoteKeyboardCore iOS/RemoteKeyboardExtension docs/superpowers/verification/2026-12-19-review-fixes.md
git commit -m "fix(trackpad): open the channel only when a whole pointer packet fits one notification"
```

---

### Task 11: IPA 檢查加入 DEBUG 專用字串（§10）

**Files:**
- Modify: `scripts/lib/check-report.sh`（新增共用掃描函式）
- Modify: `scripts/validate-ipa.sh`（新增第 12 項檢查；失敗與 BLOCKED 分支的編號清單同步）
- Modify: `scripts/validate-mac-app.sh`（第 13 項改用共用函式）
- Modify: `docs/superpowers/verification/2026-12-19-review-fixes.md`

**Interfaces:**
- Produces: `scan_bundle_strings <目錄> <固定字串...>`，掃描目錄內每個 Mach-O（不看執行權限），直接對檔案執行 `LC_ALL=C grep -aqF`（0 找到、1 沒有、其他為無法掃描）；設定 `SCAN_FOUND`（字串與相對路徑，讀不到的檔案與列不完的目錄也列入）與 `SCAN_COUNT`（完整掃描的檔案數）。
- Produces: `DEBUG_ONLY_IPA=(RKMEAS MeasureLaunchConfig AdvertProbeView KeyboardPreviewView ProbingRemoteSink MeasurementRunner)`，掃描整個 `Payload/*.app`（含 `PlugIns`）。`SCAN_FOUND` 非空或 `SCAN_COUNT` 為 0 即 FAIL 12，否則 PASS 12；`validate-mac-app.sh` 第 13 項用同一函式與同樣規則，`DEBUG_ONLY` 不變。

- [ ] **Step 1: 選字串**

在 Mac 分別 build Debug 與 Release 的 `RemoteKeyboardApp`（含 Extension），從只在 `#if DEBUG` 內定義的型別或常數中挑 3–6 個 ASCII 識別字（候選：`ProbingRemoteSink`，以及 `iOS/RemoteKeyboardApp/Debug/` 內的型別名）。每個都要在 Debug 產物 `strings` 找得到、在 Release 產物找不到；兩份 `strings | grep -c` 的結果寫進驗收紀錄。

- [ ] **Step 2: 實作第 12 項**

在 `check-report.sh` 加共用函式，`validate-ipa.sh` 第 12 項與 `validate-mac-app.sh` 第 13 項都使用它，因為原寫法 `strings | grep -qF` 在 `pipefail` 下永遠判為找不到，而且 Mac Debug 的程式碼在 `MacReceiver.debug.dylib`，只掃主執行檔看不到；`macho_ok` 亦改為不用 pipe，以免檔案被略過而誤判 PASS。「沒有 IPA」、「無法解壓」、「找不到唯一的 .app」三處記 BLOCKED 12。

- [ ] **Step 3: 驗證**

Run: `scripts/build-sidestore-ipa.sh` 產出 Release IPA 後 `scripts/validate-ipa.sh <ipa>`
Expected: 12 為 PASS。再對 Debug 產物手動打包的 IPA 執行，12 為 FAIL（證明有鑑別力）；兩次輸出摘要寫進驗收紀錄。

- [ ] **Step 4: Commit**

```bash
git add scripts/lib/check-report.sh scripts/validate-ipa.sh scripts/validate-mac-app.sh docs/superpowers/plans/2026-12-19-review-fixes.md docs/superpowers/verification/2026-12-19-review-fixes.md
git commit -m "chore(release): the IPA check fails on DEBUG-only code"
```

---

## 不在本計劃（各需另開計劃或決定）

| 項目 | 原因 |
|---|---|
| R6 D25 差異：C5 開放段 150 ms 淘汰、可靠 CLICK（actionId、pointerAck）、stateSeq、pointerReleased、C7 跟隨 Mac 雙擊間隔、PointerEngine 先套按鍵再 click 的次序 | 改變線上格式或觸控手感，需要版本協商與舊新端矩陣（審查 §11 階段 4–5） |
| R7 Controller 拆分（KeyboardSession、IMECoordinator、render 不開關通道） | 審查 §11 階段 3，範圍大，需獨立計劃與序列測試基準 |
| R8 佇列上限、峰值與年齡診斷、UDP 晚到 MOVE | 需先量度峰值才能訂容量 |
| R10 Auto 抖動定位、D25 M1–M8 | 只能實機量度 |
| Linux 剪貼簿保留非文字原內容 | 需要 portal 列出 MIME 類型的能力 |
| 換主機後的草稿重新確認目的地 | 產品決定，需 Anson 選擇 |
| 架構圖更新（status／ACK 回路、草稿與佇列） | 圖不在 repo；可在本計劃完成後另做 |
