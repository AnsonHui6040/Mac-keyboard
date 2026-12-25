# 架構審查修正驗收紀錄（2026-12-19）

範圍：依 `docs/superpowers/plans/2026-12-19-review-fixes.md` 修正 2026-12-19 架構審查確認的問題（R1–R5、R7–R9、§10）。基準分支：`main`（審查基準 `bb03697`）。

自動驗證與實機驗證分開列；實機項目標 TBD，Anson 親手測完才算 PASS。

## 目錄

- Task 1：Rust 點擊每包只按放一次（R1）
- Task 2：Mac 處理中的事件與 ACK 綁定原本連線（R3）
- Task 3：草稿送出回報真實結果，超大字素不進草稿（R2-1、R2-3）
- Task 3B：斷線時未確認的草稿段落放回草稿（R2，Anson 2026-12-24 決定）
- Task 4：新 controller 接手連線時延續佇列（R2-2）
- Task 5：Windows 逐字等待移到 App 計時器（R4）
- Task 6：Linux 貼上後只還原仍屬本次的剪貼簿（R5）
- Task 7：非 Mac 主機明示沒有密碼欄保護（R5 說明）
- Task 8：配對儲存一致性（R9）
- Task 9：中文引擎載入失敗時持續提示（R7）
- Task 10：觸控板開啟前確認可完整送出封包（R8）
- Task 11：發佈檢查加入 DEBUG 專用字串（審查 §10）
- 最後驗證：全部 Task 合併後的自動測試與模擬器檢查
- 補充：2026-12-25 安裝到 iPhone 的版本缺少手寫辨識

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

## Task 3：草稿送出回報真實結果，超大字素不進草稿（R2-1、R2-3）

### 改了什麼

- `RemoteEventSink.enqueue` 改回 `Bool`：`true` 表示事件已交給藍牙發送佇列，`false` 表示沒有送出（未連線、未驗證、編碼失敗）。`KeyboardBLEPeripheral` 與 DEBUG 的 `ProbingRemoteSink` 以 `send(kind) != nil` 回報。
- `InputRouter` 送出草稿：逐個事件交出，第一次被拒即停。
  - 全部交出：清空草稿，回 `.draftSent(n)`。
  - 部分交出：未交出的部分放回草稿（`DraftBuffer.keepUnsent`），回 `.draftSendStopped(sent:kept:)`。
  - 第一個事件就被拒：草稿完全不動（游標也不動）。
  - 先前不論是否送出，草稿都會被清空。
- 即時模式下發送被拒時回 `.rejected`，不再回 `.enqueuedRemote`。
- Remote 模式下，要插入的字素超過一個事件的上限（2,000 bytes）時回 `.characterTooLarge`，草稿不變；插入後會與游標旁字元合併成超大字素的情況也一樣拒絕。
- 鍵盤提示（台灣用語）：「草稿未全部送出，餘下內容留在草稿」、「這個字元太長，無法送出」。
- 新增測試：
  - `InputRouterTests`：`testSendDraftStopsAtTheFirstRefusalAndKeepsTheRest`、`testSendDraftRefusedAtOnceKeepsTheWholeDraft`、`testSendDraftRefusedAtOnceKeepsTheCursor`、`testInstantKeyRefusedBySinkIsRejected`、`testOversizedGraphemeIsRefusedAndDraftUnchanged`、`testCombiningMarksThatWouldGrowAGraphemePastOneEventAreRefused`
  - `DraftBufferTests`：`testKeepUnsentRestoresTakenTextExactly`、`testKeepUnsentTakesOnlyTheGivenSliceAndIgnoresOtherKinds`、`testFitsInOneEvent`

### 自動驗證

在 Anson 的 Mac 上執行（Xcode 27.3、Swift 6.4.4），獨立 worktree。

| 項目 | commit | 結果 |
|---|---|---|
| RED（新測試，未修正） | `85f2f82` | 編譯失敗（`FakeRemoteSink` 的 `enqueue -> Bool` 不符合舊 protocol），如計劃預期 |
| GREEN | `3ddd4e0` | InputRouterTests＋DraftBufferTests 60/0；`scripts/test-all.sh --only core` 1261/0；`--only ios` BUILD SUCCEEDED；`--only mac` 409/0 |
| RED（審查補充的 2 個測試） | `45f7e30` | 62 tests, 3 failures：只有 `testSendDraftRefusedAtOnceKeepsTheCursor`（游標 11 ≠ 5）與 `testCombiningMarksThatWouldGrowAGraphemePastOneEventAreRefused`（回 `draftEdited`） |
| GREEN（最終） | `3ee8b79` | InputRouterTests＋DraftBufferTests 62/0；core 1263/0；ios BUILD SUCCEEDED |

最終 commit 只改了 `InputRouter.swift`，Mac Receiver 不使用 `InputRouter`／`DraftBuffer`，所以 Mac 測試沿用 `3ddd4e0` 的 409/0。改動檔案沒有編譯警告。iOS 鍵盤的實際行為只確認到模擬器可建置，未測試。

獨立審查：APPROVE WITH NITS。採納：第一個事件被拒時保留游標、檢查插入後合併的字素大小。未採納：編碼失敗時會先後出現「事件過大，未送出」與「草稿未全部送出」兩個提示；即時模式在已連線時被拒不顯示提示（修正前同樣沒有提示）。

### 實機驗證

| 項目 | 平台 | 狀態 |
|---|---|---|
| 草稿輸入三行，送出瞬間關掉 Mac 藍牙：未送出的部分仍在草稿並有提示；重開藍牙再送出，Mac 只收到餘下部分 | iPhone＋Mac | TBD |

### 遠端自動實機測試

iPhone 17 Pro（iOS 27.3）裝 `3ee8b79` Debug，Mac（macOS 27.3）裝 `5623280` Release；iPhone 由 XCUITest 操作，Mac 由腳本按「停止接收」。2026-12-24 執行。這是遠端自動測試，不是 Anson 親手的 PASS，上表仍是 TBD。以下是 Task 3B 之前的結果。

三行草稿共 182 字，在第一行處理途中按「停止接收」，做 3 次，結果相同：

| 檢查 | 結果 |
|---|---|
| 未到達 Mac 的文字留在草稿 | **FAIL**：草稿在送出後立即清空，第 2、3 行（約 120 字）既不在草稿，也沒有到達 Mac |
| 顯示「草稿未全部送出，餘下內容留在草稿」 | 沒有出現 |
| 重複輸入 | 沒有 |
| 重新開始接收後再送出、再輸入 | 草稿已空，沒有內容可送；短輸入正常 |

- 原因：各行事件很快就全部交給藍牙佇列，`enqueue` 都回 `true`，所以草稿照計劃 P5 清空。斷線後，手機佇列和 Mac 排隊中的事件都會丟棄，而手機依 v4 不重送。
- 本 Task 只處理「交不進佇列」的情況，「已交出但沒有 ACK」不在範圍內。這種遺失在修正前已存在：`main` 的 `sendDraft` 同樣在送出時清空草稿，Mac 斷線時也同樣丟棄排隊事件（依程式碼判斷，沒有在 `main` 的 build 上實測）。
- 測試用「停止接收」斷線，沒有測試關閉 Mac 藍牙。

## Task 3B：斷線時未確認的草稿段落放回草稿（R2，Anson 2026-12-24 決定）

### 改了什麼

- 由「傳送」交出的草稿事件，在收到 ACK 前保留在 `EventSender` 的記憶體內。斷線時，沒有 ACK 的段落依次序放回草稿最前面，游標與它後面文字的相對位置不變。
- 任何 ACK（包括拒收）都算已處理，不放回。沒有自動重送。
- 斷線當下顯示 2 秒「草稿可能已輸入，請先核對」；重新連線後，狀態格以「請核對草稿」取代「已連接」，直到草稿清空。
- 即時輸入的按鍵沿用「N 個按鍵未確認是否送達」；兩者同時發生時只顯示草稿提示。
- 重新訂閱而狀態沒有離開 `.connected` 時，也會結算舊連線未確認的事件（先前不會）。
- `KeyboardViewController` 改為把草稿副本交給 `InputRouter`。先前送出途中若有 callback 觸發 `refreshStatus()`，會與 `draft` 的 inout 存取重疊，Swift 會中止程式（依程式碼判斷，沒有重現過）。
- 文字只在記憶體，log 只有數量。

### 自動驗證

在 Anson 的 Mac 上執行（Xcode 27.3、Swift 6.4.4），獨立 worktree。

| 項目 | commit | 結果 |
|---|---|---|
| RED | `4f85333` | 編譯失敗（新 API 不存在），如計劃預期；不是斷言失敗 |
| GREEN | `326646d` | 四個測試類別 129/0；`--only core` 1277/0；`--only ios` BUILD SUCCEEDED；`--only mac` 409/0；改動檔案沒有編譯警告 |
| GREEN（審查修改後，最終） | `3c885af` | 四個測試類別 131/0；core 1279/0；ios BUILD SUCCEEDED；沒有編譯警告。與 `326646d` 只差 iOS controller 和兩個 Core 測試，所以 Mac 測試沿用 409/0 |

獨立審查：APPROVE WITH NITS。採納：切換主機時不留下舊主機的其他提示、補兩個測試、Task 4 的 `handOver` 交還草稿段落。`onUnconfirmedDraft`、`beginConnection`、切換主機的接線沒有自動測試，只能靠實機確認。

使用手冊以 v0.2.1 為準，尚未加入兩個新提示；下次發佈前要更新中英文第 06、10 章。

### 遠端自動實機測試

iPhone 17 Pro（iOS 27.3）裝 `3c885af` Release，Mac（macOS 27.3）裝 `5623280` Release；iPhone 由 XCUITest 操作，Mac 由腳本按「停止接收」和「開始接收」。2026-12-24 執行。這是遠端自動測試，不是 Anson 親手的 PASS，下表仍是 TBD。

草稿三行，每行 10 字，共 32 字（含 2 個換行）。4 次嘗試全部有效，沒有作廢。

| 檢查 | 第一行處理途中停止接收（3 次，結果相同） | 正常送出（1 次） |
|---|---|---|
| 未確認的文字回到草稿 | PASS：3 行 32 字，次序和內容與原草稿相同 | 不適用；草稿清空 |
| 「草稿可能已輸入，請先核對」 | PASS：送出後 0.1–0.2 秒出現 | 沒有出現，正確 |
| 重新接收後自動補送 | 沒有（6 秒後 TextEdit 仍是 0 字） | 不適用 |
| 重新連線後顯示「請核對草稿」 | PASS，草稿不變 | 不適用 |
| 再按「傳送」 | PASS：TextEdit 收到 3 行 32 字，沒有重複；草稿清空，狀態回到「已連接」 | TextEdit 收到 3 行 32 字 |

- 3 次中，Mac 都在停止前處理了第一行的 10 字，之後才丟掉它的 ACK。當時 Receiver 面板打開，字沒有進入 TextEdit；平時使用時，這一行會同時在文件和草稿內，正是提示要求核對的情況。
- 沒有測到：部分段落已收到 ACK 時斷線（只有自動測試覆蓋）、關閉 Mac 藍牙、切換主機、重新訂閱。
- 測試記錄的 `back_to_connected=false` 是測試本身比對錯誤（標籤前有主機名稱）；狀態序列顯示 3 次都回到「已連接」。

### 實機驗證

| 項目 | 平台 | 狀態 |
|---|---|---|
| 草稿輸入三行，送出瞬間在 Mac 按「停止接收」：未到達 Mac 的文字回到草稿，出現「草稿可能已輸入，請先核對」 | iPhone＋Mac | TBD |
| 重新開始接收：狀態格顯示「請核對草稿」，沒有自動補送；核對後送出，草稿清空並回復「已連接」 | iPhone＋Mac | TBD |
| 送出瞬間改為關閉 Mac 藍牙：結果相同 | iPhone＋Mac | TBD |
| 正常送出三行草稿：草稿清空，沒有提示 | iPhone＋Mac | TBD |

## Task 4：新 controller 接手連線時延續佇列（R2-2）

### 改了什麼

- 新增 Core 的 `OutboundSession`，把事件 sender 與 frame 佇列放在一起，由 `handOver(linkCanSendEvents:)` 決定延續或重置。
- 新的鍵盤 controller 接手「已驗證」的連線時，sender 與佇列一起保留。先前只保留 sender、清空佇列，傳到一半的訊息會缺少餘下的 frame，Mac 只能等重組逾時。
- 連線不可送事件時，兩者一起重置；未答事件的數量寫入 lifecycle log（只有數量），未確認的草稿文字交給新 controller（沿用 Task 3B 的提示）。

### 自動驗證

在 Anson 的 Mac 上執行（Xcode 27.3、Swift 6.4.4）。

| 項目 | commit | 結果 |
|---|---|---|
| RED | `f5907d6` | 編譯失敗（`OutboundSession` 不存在），如計劃預期；不是斷言失敗 |
| GREEN | `994d447` | OutboundSessionTests 3/0；`--only core` 1282/0；`--only ios` BUILD SUCCEEDED；鍵盤 extension 的 Release 版（模擬器與實機）建置成功；沒有編譯警告 |
| 審查補充測試（最終） | `10590c6` | OutboundSessionTests 3/0，沒有警告。只改了這個測試檔，其他結果沿用 `994d447` |

沒有改 Mac 程式，所以沒有重跑 Mac 測試；合併 Task 2、3 後的 `main`（`a2a6ebb`，與測試過的 `cea9aa0` 內容相同）是 414/0。

獨立審查：APPROVE WITH NITS。採納：測試加驗 `seq` 與 frame 次序、改寫實機步驟、把 Windows 長文字阻塞存活探測的問題列入 Task 5。`appear` 內的接線沒有自動測試。

已知限制（審查發現，未修改）：
- 新 controller 出現時會送存活探測，2 秒內沒有回覆就重設連線。主機要先處理完較早的文字才回覆，所以長文字未打完時切換 controller，正常的連線也可能被重設；未確認的草稿文字會放回草稿並提示。這在修正前已存在，本 Task 只在佇列未清空的短時間內略為增加機會。Windows 部分由 Task 5 處理；Mac 可另外改為「收到任何已驗證訊息就延後期限」，不在本計劃。
- 觸控板頁開啟時切換 controller，舊 controller 可能重新開啟指標通道；修正前已存在，文字不受影響。

### 實機驗證

| 項目 | 平台 | 狀態 |
|---|---|---|
| 數百行短行的草稿送出同時切換 App，手機 log 有 `hadPrevious=true` 且之前沒有 disappear：Mac 收到完整文字，或文字回到草稿並有提示，沒有重組逾時 | iPhone＋Mac | TBD |

## Task 5：Windows 逐字等待移到 App 計時器（R4）

### 改了什麼

- Windows 輸入文字時，每個字之間的 20 毫秒等待由注入器移到 `App` 的計時器。先前整段文字打完之前，主迴圈不能處理其他事情（1,000 字約 20 秒），停止接收、存活探測和觸控板控制都要等。
- `停止接收`、結束程式會清除所有未輸入的文字；刪除手機只清除該手機的文字。三者在藍牙已斷線時同樣有效。輸入到一半的文字記錄為 `injectFailed`，不送 ACK。
- 藍牙斷線時，已收到的文字照舊輸入到最後，不送 ACK（與修正前相同）。
- 較早的文字仍在等候時，`seq` 較舊的新事件回 `outOfOrder`；同一事件重複出現不會再輸入。
- 佇列上限是 4,096 個事件，超過時回 `injectFailed`。計劃原本寫 64，會拒絕合法草稿的後半段。
- `runner.rs` 新增精確計時：Windows 的一般計時器解析度約 15.6 毫秒，20 毫秒的間隔會變成約 31 毫秒。這是依據既有的 tick 量測（16 毫秒）推算，未在 Windows 上量度修正後的速度。
- `inject` log 仍是每段文字一行，只記數量、時間與結果。`--inject-selftest` 保留原本的間隔。
- Linux 不受影響，仍把整段文字交給注入器。
- `docs/protocol/v4.md` §7.4：不需要輸入的回覆可以先於較早的文字送出。線上格式不變；手機以 `eventId` 對應回覆，不需要更新。

### 自動驗證

在雲端 Linux 容器執行（於 `receiver/`）。

| 項目 | commit | 結果 |
|---|---|---|
| RED | `b35bb66` | rk-receiver 265 PASS、15 FAIL，原因如預期（整段一次輸入並立即 ACK） |
| GREEN | `3239f17` | `cargo test --workspace` 失敗 0（rk-receiver 283） |
| 審查修正 RED | `b293b3f` | 3 FAIL：藍牙斷線後刪除手機、刪除另一支手機、結束程式，剩餘文字仍會輸入 |
| 審查修正 GREEN（最終） | `2b8b7c0` | `cargo test --workspace` 852 PASS、失敗 0、2 ignored（rk-receiver 289） |
| clippy | `2b8b7c0` | Linux 與 `x86_64-pc-windows-gnu` 均無警告；後者只檢查編譯，沒有執行 |

獨立審查：REQUEST CHANGES，主要發現是藍牙斷線後刪除手機，剩餘文字仍會輸入；已修正並補測試。其餘意見（結束程式、測試缺口、協定用詞）亦已處理。

已知限制：
- 觸控板在輸入途中保持可用，所以途中點按會即時生效；如果點按切換了輸入位置，餘下的文字會進入新位置。
- `runner.rs` 的精確計時分支只有單元測試，實際打字速度要在 Windows 量度。

### 實機驗證

| 項目 | 平台 | 狀態 |
|---|---|---|
| 送出 1,000 字中文草稿，輸入途中按托盤「停止接收」：0.1 秒內停止，之後不再出字 | iPhone＋Windows 11 | TBD |
| 輸入途中切換觸控板：觸控板頁沒有逾時，文字完整 | iPhone＋Windows 11 | TBD |
| 送出 1,000 字草稿到記事本，不中斷：文字完整、次序正確，需時約 20–25 秒 | iPhone＋Windows 11 | TBD |

## Task 6：Linux 貼上後只還原仍屬本次的剪貼簿（R5）

### 改了什麼

- Linux 輸入中文時會借用剪貼簿貼上，約半秒後放回原本的內容。如果使用者在這段時間複製了其他東西，先前會被舊內容覆蓋或清空；現在保留新複製的內容，並寫一行 `ev=clipboard_changed_during_paste`（不含文字）。
- 判斷方法是 portal 的 `SelectionOwnerChanged`：其他程式成為剪貼簿擁有者時才讀一次內容。沒有人接手時，portal 呼叫與修正前相同。
- 剪貼簿管理工具重新提供本次輸入的文字時，照常放回原本的內容，不留下輸入過的文字。
- 清除失敗後每秒一次的重試，以及結束前的清除，同樣不再覆蓋新內容。重試期間要在記憶體保留該段文字作比對，清除後立即丟棄，不寫入 log。
- portal 沒有說明擁有者時照常還原，與修正前相同。
- `PORTAL_CALLS_PER_PASTE` 由 8 改為 9，結束程式時最多多等 2 秒（只在 portal 沒有回應時）。

### 自動驗證

在雲端 Linux 容器執行（於 `receiver/`），使用測試用的假 portal，沒有真正的 GNOME 桌面。

| 項目 | commit | 結果 |
|---|---|---|
| RED | 未提交的工作樹 | rk-inject 127 PASS、8 FAIL，原因如預期（新內容被覆蓋或清空） |
| GREEN | `787337e` | `cargo test --workspace` 862 PASS、失敗 0 |
| 審查修正 RED | 未提交的工作樹 | rk-inject 136 PASS、4 FAIL（管理工具持有的文字未清除、log 名稱） |
| 審查修正 GREEN（最終） | `3d28923` | `cargo test --workspace` 870 PASS、失敗 0、2 ignored（rk-inject 143） |
| clippy | `3d28923` | PASS，沒有警告 |

獨立審查：REQUEST CHANGES。主要發現是第一版在清除失敗後，會把剪貼簿管理工具持有的輸入文字當作新內容而留下；已修正並補測試。`ashpd_portal.rs` 的擁有者狀態亦改為可以獨立測試。

查核 mutter 46.0 原始碼（Ubuntu 24.04 套件，`src/backends/meta-remote-desktop-session.c`）：剪貼簿擁有者改變時會送出 `session-is-owner`，本 session 寫入時為 true。計劃的實機環境是 Ubuntu 26.04，版本較新，仍需實測。

已知限制：
- 新內容的通知在檢查之後才到，或在還原本身失敗的期間才複製，仍會被覆蓋。
- 其他程式接手後讀不到內容時不會改動剪貼簿；如果當時是剪貼簿管理工具持有輸入過的文字，文字會留下。
- 原本內容是圖片時，貼上後仍然只會清空，不會還原（與修正前相同）。

### 實機驗證

| 項目 | 平台 | 狀態 |
|---|---|---|
| 原本是純文字：輸入中文後，剪貼簿仍是原本文字 | iPhone＋Ubuntu 26.04 GNOME Wayland | TBD |
| 原本是圖片：輸入中文後，剪貼簿沒有輸入過的文字 | 同上 | TBD |
| 原本空白：輸入中文後，剪貼簿沒有輸入過的文字 | 同上 | TBD |
| 輸入長段中文途中另外複製文字：剪貼簿保留新複製的文字 | 同上 | TBD |
| portal 還原失敗：剪貼簿沒有輸入過的文字 | 同上 | TBD |
| 開啟剪貼簿管理工具重做第一項 | 同上 | TBD |

## Task 7：非 Mac 主機明示沒有密碼欄保護（R5 說明）

### 改了什麼

- 配對確認頁：對方是 Windows 或 Linux 時，平台名稱下方以橙色顯示「沒有密碼欄保護：文字會送到最前面的視窗」。
- 已配對電腦清單：Windows 與 Linux 的平台名稱後加「・沒有密碼欄保護」。
- 使用教學、README（中、英）、使用手冊第 1 與第 6 章（中、英）寫明密碼欄保護只在 Mac 有效。手冊第 1 章先前寫「一般密碼欄會被擋下」，對 Windows 與 Linux 不正確，已更正。
- `StatusLine.text` 在非 Mac 主機就緒時加「（無密碼欄保護）」。這行文字只在 DEBUG 版作為無障礙標籤；Release 版的鍵盤狀態格沒有改，仍顯示「已連接」。
- 傳送文字的行為不變。

### 自動驗證

在 Anson 的 Mac 上執行（Xcode 27.3）。

| 項目 | commit | 結果 |
|---|---|---|
| RED | `f3250b7` | StatusLineTests 50 個測試，新增的 3 個失敗，如預期 |
| GREEN（最終程式） | `6226981` | `--only core` 1286/0；`--only ios` BUILD SUCCEEDED |

模擬器畫面（iPhone 18 Pro，iOS 27.0）：模擬器沒有藍牙，所以用暫時 patch 提供假主機資料，沒有改被測的畫面，patch 沒有提交。以下是模擬器結果，不是實機 PASS。

| 畫面 | 結果 |
|---|---|
| 配對確認頁（`evidence/R5-pairing-notice.png`） | 提示完整 |
| 配對確認頁，最大字體（`evidence/R5-pairing-notice-large-text.png`） | 提示分 4 行，靠左，沒有截斷 |
| 配對確認頁，深色模式 | 橙字清楚可讀（只檢查，沒有保留截圖） |
| 電腦清單（`evidence/R5-host-list.png`） | Windows、Linux 有提示，Mac 沒有 |
| 電腦清單，最大字體與 32 byte 名稱（`evidence/R5-host-list-large-text.png`） | 名稱分 3 行、副標分 2 行，靠左，沒有截斷 |
| 使用教學「密碼保護」（`evidence/R5-tutorial-notice.png`） | 新增的一句完整 |

獨立審查：APPROVE。採納：把「沒有這項保護」改為「沒有密碼欄保護」，避免連鎖定畫面也包括在內；更正手冊第 1、6 章。

已知限制：
- 使用者打字時，鍵盤上看不到這項提示；提示只在 App 與文件。
- Windows 與 Linux 接收端的配對視窗沒有這項提示。
- 手冊第 5 章的配對步驟未提及新的橙色提示，下次發佈時一併更新。

### 實機驗證

| 項目 | 平台 | 狀態 |
|---|---|---|
| 配對 Windows 11：確認頁有橙色提示，配對後清單有「・沒有密碼欄保護」 | iPhone＋Windows 11 | TBD |
| 同上，配對 Ubuntu | iPhone＋Ubuntu 26.04 | TBD |
| 配對 Mac：沒有上述提示 | iPhone＋Mac | TBD |

## Task 8：配對儲存一致性（R9）

### 改了什麼

- iPhone：重新配對時直接更新鑰匙圈內的金鑰，不再先刪後加；更新失敗時舊金鑰仍在。
- Mac：新金鑰先寫到暫存檔，再寫手機資料，最後以改名一次換上。任何一步失敗，已配對的手機仍可用舊金鑰。先前是先換金鑰再寫資料，第二步失敗時舊金鑰已經不見。
- Mac 刪除手機時會檢查兩個檔案是否真的刪除；刪不掉時寫一行 log（不含金鑰、id 或名稱），清單顯示實際仍存在的手機。
- Mac 啟動時清除上次意外中斷留下的暫存檔，因為裡面可能有金鑰。只清除名稱完全符合的一般檔案。
- `privacy-note.md`：更正 Mac 的金鑰位置，並補上 Linux 沒有 Secret Service 時改用檔案存放。

### 自動驗證

在 Anson 的 Mac 上執行（macOS 27.3、Xcode 27.3）。測試只用暫存資料夾。

| 項目 | commit | 結果 |
|---|---|---|
| RED | `a696a31` | MacPairingStoreTests 與 ReceiverSecurityTests 共 102 個，4 個失敗，與預期相同 |
| GREEN | `0d8f848` | `--only mac` 425/0；`--only ios` BUILD SUCCEEDED |
| 審查修正（最終） | `8ca094d` | `--only mac` 428/0；iOS 程式與 `0d8f848` 相同，沒有重跑 |

iPhone 鑰匙圈檢查（iPhone 18 Pro 模擬器，iOS 27.0，Debug，暫時 patch，沒有提交）。這是模擬器結果，不是實機 PASS。

| 步驟 | 結果 |
|---|---|
| 沒有舊金鑰時儲存 | status 0，讀回相同 |
| 同一主機再儲存一次 | status 0，讀回新金鑰 |
| 以舊版方法存入的金鑰，再用新方法更新 | status 0，讀回新金鑰，只有一個項目 |
| 更新後的存取屬性 | 仍是 AfterFirstUnlockThisDeviceOnly |
| 兩部主機互不影響；刪除其中一部 | 如預期 |

`PairingUITests` 需要藍牙或已配對的主機，模擬器不能執行，沒有跑。

獨立審查：REQUEST CHANGES。主要發現是檔案暫時讀不到時，第一版會在新金鑰寫好前刪除舊金鑰；已改為先寫好新金鑰。這個次序沒有測試能分辨修正前後，只經讀碼核對。測試缺口已補。

已知限制：
- 兩邊各自確認。如果 iPhone 已確認而 Mac 儲存失敗（或相反），兩邊的金鑰不同，舊配對不能再連線，要重新配對。
- Mac 的金鑰檔刪不掉但手機資料已刪除時，手機會從清單消失，也不能再連線，但金鑰檔留在磁碟；同一部手機再配對時會先清除。
- iPhone 鑰匙圈的舊項目如果已損壞，更新可能失敗。這時在 App 刪除該電腦再重新配對；未能重現，沒有驗證。

### 實機驗證

| 項目 | 平台 | 狀態 |
|---|---|---|
| 對同一部 Mac 重新配對兩次，每次之後仍能連線和輸入 | iPhone＋Mac | TBD |
| 在 Mac 選單移除一部手機：清單即時更新，該手機不能再連線 | iPhone＋Mac | TBD |
| 從舊版 App 升級後，不重新配對仍能連線 | iPhone＋Mac | TBD |

## Task 9：中文引擎載入失敗時持續提示（R7）

### 改了什麼

- 中文引擎或字碼表載入失敗時，中文頁的候選列一直顯示原因，直到載入成功或改用其他輸入法。先前只有 2 秒短訊，之後看起來像正常的中文鍵盤，但打出來的是英文字母。
- 2 秒短訊保留，每次失敗只出現一次，不再每按一個鍵就蓋住連線狀態。
- 打字行為不變：引擎不能用時仍輸入普通字母。鍵盤高度和列數不變。

### 自動驗證

在 Anson 的 Mac 上執行（macOS 27.3、Xcode 27.3）。

| 項目 | commit | 結果 |
|---|---|---|
| RED | `ed73e7d` | ChineseEngineNoticeTests 4 個，2 個失敗，與預期相同 |
| GREEN | `fde5bd1` | `--only core` 1290/0；`--only ios` BUILD SUCCEEDED |
| 補文字測試 | `9720dbb` | ChineseEngineNoticeTests 5/0；產品程式與 `fde5bd1` 相同，沒有重跑全部 |

Extension 沒有單元測試 target，所以在模擬器檢查真的鍵盤（iPhone 18 Pro Max，iOS 27.1，本機模式）。用暫時 patch 令拼音載入失敗，patch 沒有提交。這是模擬器結果，不是實機 PASS。

| 步驟 | 結果 |
|---|---|
| 拼音載入失敗 | 提示出現；10 秒後和按 5 個鍵後仍在 |
| 短訊 | 出現 1 次，之後按鍵沒有再出現 |
| 打字 | 輸入普通字母 |
| 英文頁、符號頁 | 沒有提示；回到中文頁再出現 |
| 在 App 改用速成或手寫，再開鍵盤 | 沒有提示；速成有候選字，手寫有書寫區 |
| 令載入恢復正常，再開鍵盤 | 沒有提示，拼音有候選字 |
| 正常載入的拼音和速成 | 開鍵盤和打字期間沒有出現提示 |
| 375 pt 寬預覽 | 文字一行完整，鍵盤高度同為 276 pt |

引擎在第一次取樣（約 0.2 秒）前已載入完成，所以沒有量到「載入中」的畫面。程式只在載入失敗時設定提示，這點只經讀碼核對。

獨立審查：APPROVE。採納一項小建議，補上文字內容的測試。

已知限制：
- 拼音等方案的提示建議改用手寫，但手寫需要「完整取用」和已下載的模型。沒有「完整取用」時，選手寫會改用速成，仍可輸入中文。這段文字是原有的，本次沒有改。
- 載入失敗後，要關閉再開啟鍵盤才會重試。

### 實機驗證

| 項目 | 平台 | 狀態 |
|---|---|---|
| 正常使用拼音、速成等方案時，候選列不出現載入失敗的提示 | iPhone | TBD |
| 引擎真的載入失敗時的提示（正常版本不能刻意重現，遇到才記錄） | iPhone | TBD |

## Task 10：觸控板開啟前確認可完整送出封包（R8）

### 改了什麼

- 一個觸控封包加密後是 41 bytes，必須放得進一次藍牙通知，超過的部分會被系統截斷。現在 iPhone 開啟觸控板通道前先檢查這條連線的上限；放不下就不送 `pointerOpen`，也不啟動 Wi-Fi 監聽或改變連線間隔。
- 放不下時，觸控板頁顯示現有文字「無法連接觸控板，請按鍵盤再按觸控板重試」。先前會顯示可用，但所有手勢都沒有反應。
- 每條連線最多記一行 log，只含上限數字。
- `docs/protocol/v4.md` §8.5 補上這個條件。線上格式不變。

### 自動驗證

在 Anson 的 Mac 上執行（macOS 27.3、Xcode 27.3）。

| 項目 | commit | 結果 |
|---|---|---|
| RED | `1454b44` | PointerPayloadTests 與 TrackpadPageTests 共 15 個，3 個失敗，與預期相同 |
| GREEN | `f3d5e0c` | `--only core` 1294/0；`--only ios` BUILD SUCCEEDED |

之後只改了一行程式註解和文件，沒有重跑。

Extension 沒有單元測試 target，模擬器也沒有藍牙，所以 `openPointer()` 內的檢查、每條連線只記一次 log、沒有改動連線間隔和 Wi-Fi 監聽，都只經讀碼核對。

獨立審查：APPROVE，沒有阻擋問題。

已知限制：
- 目前唯一量度過的上限是 182 bytes（iPhone 17 Pro 連 Mac），遠大於 41，所以這是預防性的修正，未見過實際發生。
- 如果上限真的小於 41，重新進入觸控板頁不會改變結果，要重新連線並取得較大的上限才可用。畫面文字沿用現有的，沒有說明這一點。
- 檢查在開啟通道前做一次。假設連線期間上限不會變小；Apple 文件沒有說明這一點。

### 實機驗證

| 項目 | 平台 | 狀態 |
|---|---|---|
| 觸控板照常開啟，移動、點擊、捲動正常；記下 log 的 `subscribed maxUpdateValueLength` | iPhone＋Mac | TBD |
| 同上 | iPhone＋Windows | TBD |
| 同上 | iPhone＋Linux | TBD |
| 上限小於 41 時顯示「無法連接觸控板」（沒有已知方法在一般裝置重現，遇到才記錄） | iPhone＋任何主機 | TBD |

## Task 11：發佈檢查加入 DEBUG 專用字串（審查 §10）

### 改了什麼

- `scripts/validate-ipa.sh` 新增第 12 項：IPA 內任何 Mach-O 含有只在 `#if DEBUG` 使用的字串，就判為 FAIL。
- `scripts/validate-mac-app.sh` 第 13 項原本已有同類檢查，但從來不會失敗，現在改用同一個共用函式。原因有兩個：
  - `strings | grep -q` 在 `pipefail` 下，找到字串時整條 pipeline 反而當作失敗，結果判為「找不到」。
  - Mac Debug 版的程式碼在 `MacReceiver.debug.dylib`，舊檢查只看主執行檔。
- 檔案讀不到、資料夾列不完或沒有可掃描的檔案時判為 FAIL，不會當作合格。

所以，過往 Mac 第 13 項的 PASS 不能作為證據。已另外掃描已發佈的 v0.2.1-alpha.1（IPA 與 Mac zip，SHA-256 與發佈的相符），沒有找到任何 DEBUG 專用字串。

### 自動驗證

在 Anson 的 Mac 上執行（macOS 27.3、Xcode 27.3、`/bin/bash` 3.2），commit `63a6496`。Debug 檔只供本機測試。

| 對象 | 新腳本 | 舊腳本（`77881c7`） |
|---|---|---|
| Release IPA | PASS 12，結束碼 0 | 沒有這一項 |
| Debug IPA | FAIL 12，列出 app 與 appex，結束碼 1 | 沒有發現 |
| Debug IPA，appex 執行檔權限改為 0644 | FAIL 12，結束碼 1 | 未測 |
| 不存在的 IPA | BLOCKED 12，結束碼 1 | 沒有這一項 |
| Mac Release zip | PASS 13，結束碼 0 | 未測 |
| Mac Debug zip | FAIL 13，列出 `MacReceiver.debug.dylib`，結束碼 1 | PASS 13（錯誤） |
| `build-sidestore-ipa.sh`、`build-mac-receiver-release.sh` 正常建置 | 全部 PASS（12 項、14 項） | 不適用 |

選用的字串（`strings -a` 計數，Release 的 app 與 appex 全部為 0）：

| 字串 | Debug app | Debug appex |
|---|---|---|
| RKMEAS | 8 | 9 |
| MeasureLaunchConfig | 1 | 1 |
| AdvertProbeView | 3 | 0 |
| KeyboardPreviewView | 2 | 0 |
| ProbingRemoteSink | 0 | 2 |
| MeasurementRunner | 0 | 7 |

獨立審查：第一輪 REQUEST CHANGES，指出三個仍可能漏報的情況（沒有執行權限的檔案、列不出的資料夾、磁碟已滿），全部已修正；第二輪 APPROVE。後兩個情況只在 Linux 以模擬方式測試，沒有在 macOS 重現。

已知限制：
- 只找這幾個字串。日後新增的 DEBUG 程式碼如果不含它們，檢查不會發現。
- `prerelease-check.sh` 第 188 行仍用 `echo | grep -q`；清單很長時可能誤報 FAIL。不在本項範圍，沒有修改。
- `validate-ipa.sh` 的 IPA 檢查時間由約 0.7 秒增至約 2.1 秒。

### 實機驗證

不適用：只改發佈檢查腳本，App 內容不變。

## 最後驗證：全部 Task 合併後的自動測試與模擬器檢查

2026-12-24 在 Anson 的 Mac 上執行，commit `54ebc47`，檔案內容與 main `a71f19a` 相同。以下全部是自動測試或模擬器結果，不算實機 PASS；各 Task 的實機項目仍是 TBD。

### 自動測試

`scripts/test-all.sh`，結束碼 0，略過 video。

| Suite | 結果 |
|---|---|
| core | 1294 項，0 失敗 |
| rime | 69 項，0 失敗 |
| receiver（Rust） | 775 項，0 失敗，1 項按設計略過；clippy 沒有警告 |
| mac | 428 項，0 失敗 |
| e2e | 57 項通過 |
| iOS build | 成功 |

### 現有 UI 測試

iPhone 18 Pro Max 模擬器，iOS 27.0。執行 38 項：36 項通過，2 項失敗。兩項失敗都與測試環境有關，在審查基準 `bb03697` 上結果相同：

- `testSIM07_pagesAndLocalTyping` 需要關閉「完整取用」。關閉後在 Pro Max 重跑通過；在 iPhone SE 3 上，測試捲不到所需的連結，沒有結果。
- `testAccessibilityLabels` 需要備忘錄 App，模擬器沒有，未能驗證。

KeyboardT10UITests 其餘 11 項需要已配對的 Mac，沒有執行。

### 逐項檢查

iPhone 18 Pro Max 與 iPhone SE 3 模擬器。

| 項目 | 結果 |
|---|---|
| 沒有連線時送出草稿 | 傳送鍵不能按，草稿保留，狀態列有原因 |
| 沒有連線時即時輸入 | 沒有打出文字，沒有當機 |
| 沒有連線時的觸控板 | 觸控板鍵不能按，進不到該頁；「尚未連線 Mac」只能在實機檢查 |
| 速成、倉頡、注音、拼音、粵拼、英文 | 都能輸入，沒有載入失敗提示 |
| 手寫 | 頁面能開啟，但沒有辨識結果：模擬器版本不包含 ML Kit，用的是不會辨識的替代程式（2026-12-25 更正，原先推論是沒有下載模型）。要在實機檢查 |
| 鍵盤畫面預覽 | 60 張截圖沒有截斷或重疊，包括深色模式與最大字體 |
| 「沒有密碼欄保護」文字 | 教學頁與已配對清單顯示完整；配對時的橙色提示在模擬器到不了，要在實機檢查 |
| 由 `bb03697` 升級 | 輸入法、觸控板靈敏度、兩個配對與金鑰全部保留 |
| 收起再叫出鍵盤 | 兩部模擬器各 20 次，每次都出現，沒有當機 |

另外發現一個原有的小問題，不是這次修正造成，沒有修改：有配對但藍牙不能使用時，狀態列顯示英文「BLE: unavailable」（`KeyboardLinkStateMachine.swift:25`、`StatusLine.swift:28`）。

## 補充：2026-12-25 安裝到 iPhone 的版本缺少手寫辨識

### 現象和原因

使用者在 19:22（台北時間）回報手寫頁的候選字列不見了：能寫字，有刪除鍵，沒有候選字，也沒有提示。

當天 02:23 安裝的 Release 版本（commit `54ebc47`）沒有包含 ML Kit。製作前重新執行過 `xcodegen generate`，但之後沒有執行 `pod install`，專案因此失去全部 Pods 設定。`MLKitRecognizer.swift` 和 `HandwritingModelDownloader.swift` 在沒有 ML Kit 時會改用模擬器的替代程式，所以仍然製作成功，沒有任何警告。手寫頁的程式沒有改過；已發佈的 v0.2.1-alpha.1 IPA 包含 ML Kit，不受影響。

| | 出錯的版本 | 重新製作的版本 | v0.2.1-alpha.1 IPA |
|---|---|---|---|
| 鍵盤執行檔 | 6.1 MB | 40.5 MB | 26.6 MB |
| `MLKDigitalInkRecognizer` 出現次數（App／鍵盤） | 0／0 | 4／5 | 4／5 |
| `MLKitDigitalInkRecognition_resource.bundle` | 沒有 | 有 | 有 |

### 修正

- 由同一個 commit 重新製作，21:23 直接覆蓋安裝。
- 實機版本沒有 ML Kit 時，編譯會停止並顯示 `ML Kit is not linked`。模擬器不受影響。

| 檢查（Mac，未簽章，commit `6e8215d`） | 結果 |
|---|---|
| 出錯的專案狀態，修正前的程式 | 製作成功，不含 ML Kit（重現問題） |
| 出錯的專案狀態，修正後的程式 | 製作失敗，錯誤訊息正確。製作在鍵盤 target 已停止，所以 App 的檔案另以單檔型別檢查確認：實機 SDK 有同一錯誤，模擬器 SDK 沒有 |
| 執行 `pod install` 後 | 製作成功，App 和鍵盤都包含 ML Kit |
| 模擬器（Debug，arm64） | 製作成功 |

### 實機驗證

| 項目 | 結果 |
|---|---|
| 手寫頁寫字後出現候選字 | PASS：使用者 2026-12-25 21:32 回報「已經恢復」 |
