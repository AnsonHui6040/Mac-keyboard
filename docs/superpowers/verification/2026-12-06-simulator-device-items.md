# 模擬器可查的實機項目檢查（2026-12-06）

這份報告把實機驗收清單裡所有待測項目分成兩類：在 iOS 模擬器上可以查的，與只能在實機查的。模擬器欄只記錄本次實際跑過的結果；實機欄全部是 TBD，使用者親手測完才算 PASS。

## 環境

| 項目 | 內容 |
|---|---|
| Xcode | 27.2（27B52） |
| 模擬器 | iPhone 18 Pro，iOS 27.0（24A434），UDID 6FEDC972-9217-4562-B739-83B9AE15CE75 |
| 分支與 commit | `test/simulator-device-items`，基底 main 5b19d38（含 PR 168） |
| 按鍵聲音 | 全程 `rk.keySound` 為 false，每次執行前核對，沒有開過聲音 |
| 鍵盤狀態 | 本機模式、沒有完整取用（模擬器鍵盤的預設） |
| 證據資料夾 | `evidence/2026-12-06-simulator/`（截圖與 `test-summary.txt`） |

## 執行結果

| 測試類別 | 結果 | 備註 |
|---|---|---|
| ChineseSchemesUITests | Executed 5 tests, with 0 failures | PR 168 合併後的 build |
| QuickRimeUITests | Executed 2 tests, with 0 failures | PR 168 合併後的 build |
| HitAreaUITests | Executed 1 test, with 0 failures（RKHIT 項目 0 至 12 全 PASS） | PR 168 合併後的 build |
| ChineseSchemesDeviceUITests | Executed 17 tests, with 0 failures（約 56 分鐘） | 壓力測試，build 早於 PR 168 合併；該類別不涉及部分選字後的 Return |
| SimulatorDeviceItemsUITests | Executed 23 tests, with 0 failures | SIM-01 至 SIM-09，本次新增（沒有 SIM-10；SIM-11、SIM-12 是之後補寫的） |
| SimulatorDeviceItemsUITests 補跑 | 4 次單獨執行，共 5 項，0 失敗 | SIM-04 注音完整碼 1 項、SIM-11 兩項、SIM-12 兩項（符號層與換頁、速成刪除與無候選碼） |
| 審查後補斷言重跑 | Executed 2 tests, with 0 failures | SIM-07（遠端被拒時顯示完整取用提示）、SIM-12 速成刪除與無候選碼（zz 沒有候選、按空白後欄位為空） |

沒有執行 KeyboardT10UITests、TrackpadUITests、WifiPointerUITests：前者需要備忘錄 App，後兩者需要配對好的 Mac，模擬器都沒有。

## 聯想字不是功能

規格把「選字後自動推薦下一個字」列為非目標（`docs/superpowers/specs/2026-11-20-librime-input-engine-design.md` 第 21 行），所以沒有聯想字不是缺陷。SIM-06 在拼音打 `tai` 並選「台」之後等待 0.8 秒：輸入碼為空，候選字列也是空的，欄位只有「台」。畫面見 `evidence/2026-12-06-simulator/sim06-after-pick.png`。

## 發現

| # | 內容 | 處理 |
|---|---|---|
| 1 | 產品沒有發現缺陷 | 無 |
| 2 | 按住刪除且有兩碼輸入碼時，只退一碼；E2E-T16-RC D6 的預期寫「只清掉輸入碼」，字面可讀成清空整段碼。行為符合「不連刪已送出的字」這個目的 | 實機判斷時以此為準，必要時修改 D6 的預期字句 |
| 3 | 發佈說明「已知限制」仍寫「部分選字後按 Return，已選的字也會被清除」，但 SIM-05 顯示 PR 168 之後已保留 | 發佈說明未改，留給使用者決定 |
| 4 | 模擬器鍵盤沒有完整取用，所以遠端模式無法進入；SIM-07 確認按遠端會被拒絕並顯示提示，符合設計 | 遠端相關項目全部列為只限實機 |

## 分類表

類別欄的意思：模擬器可查是指這個項目的行為能在模擬器上驗證，只限實機是指需要藍牙、Mac、聲音、震動、手感、手寫（ML Kit 沒有 arm64 模擬器版本）、聽寫、記憶體與延遲、安裝與簽署。模擬器結果的「部分 PASS」表示列出的部分有證據，其餘部分仍待實機。

來源欄縮寫：C1 為 `2026-11-20-librime-c1.md`，C2 為 `2026-11-20-librime-c2.md`，發佈說明為 `release-notes/v0.2.1-alpha.1.md` 的「尚未在實機驗證」，E2E-T16-RC 後的英文字母是組別，驗收報告為 `2026-10-29-remote-keyboard-acceptance-report.md`。

| 項目 | 來源 | 類別 | 模擬器結果 | 證據 | 實機 |
|---|---|---|---|---|---|
| D1 鍵盤 footprint 峰值（載入 librime、連續打字、切到手寫） | C1 | 只限實機 | 不適用：模擬器不是實機記憶體數字（C1 已載明，量測測試在模擬器自動略過） | 無 | TBD |
| D2 按鍵到候選字更新的延遲 P95，與 Swift 速成比較 | C1 | 只限實機 | 不適用：模擬器計時不是實機數字 | 無 | TBD |
| D3 IPA 增加的大小可接受，SideStore 能安裝 | C1 | 只限實機 | 不適用：安裝與簽署只能在實機 | 無 | TBD |
| D4 沒有完整取用時，鍵盤能否讀 App Group 的檔案（R3） | C1、C2 | 只限實機 | 不適用：這是 iOS 實機對鍵盤延伸的限制，模擬器行為不能代表 | 無 | TBD |
| 五個方案的候選字、詞組、簡拼、口語詞排序（在 iPhone 上實際打字的可查部分） | C2 | 模擬器可查 | PASS（五方案各 1 碼首選、拼音／注音／粵拼詞組、簡拼、口語詞首選皆符合） | SIM-01 至 SIM-04：evidence/2026-12-06-simulator/sim01-*.png、sim02-*.png、sim03-*.png、sim04-*.png；evidence/2026-12-06-simulator/test-summary.txt | TBD |
| 五個方案的手感、注音頁命中率與高度觀感 | C2 | 只限實機 | 不適用：手感與觀感由人判斷 | 無 | TBD |
| 主 App 換方案後鍵盤立即使用新方案 | C2 | 模擬器可查 | PASS（testSchemeCycle 五方案輪流；每個 SIM 測試都先在主 App 選方案再開鍵盤，候選字符合該方案） | ChineseSchemesDeviceUITests testSchemeCycle；evidence/2026-12-06-simulator/test-summary.txt | TBD |
| 版面 JSON 讀不到時英文頁退回 | C2 | 只限實機 | 不適用：只在建置缺資源時發生，正常建置在模擬器與實機都不會出現 | 無 | TBD |
| D5 注音的 footprint 與延遲（R4） | C2 | 只限實機 | 不適用：同 D1、D2 | 無 | TBD |
| D6 拼音的 footprint 與延遲（R5） | C2 | 只限實機 | 不適用：同 D1、D2 | 無 | TBD |
| D7 各方案實際打字的感受 | C2 | 只限實機 | 不適用：由人判斷 | 無 | TBD |
| C1 的 D1、D2 數據判斷（R1 footprint 22.4／177.0 MB，速成延遲） | C2 | 只限實機 | 不適用：同 D1、D2 | 無 | TBD |
| H1 注音、拼音、倉頡打字時鍵盤不再卡死或消失 | C2 | 模擬器可查 | PASS（壓力測試 17 項 0 失敗：隨機 200 鍵、選第 1 至 10 個候選、邊界、noHang；五方案） | evidence/2026-12-06-simulator/test-summary.txt（ChineseSchemesDeviceUITests 一節） | TBD |
| H2 部分選字後剩餘亂碼按空白，已選字有上屏 | C2 | 模擬器可查 | PASS（拼音 zhongguo 選「中」後按空白，欄位以「中」開頭且共 2 字；尾碼沒有候選時只留「中」） | SIM-05：evidence/2026-12-06-simulator/sim05-partial-pick.png；evidence/2026-12-06-simulator/test-summary.txt | TBD |
| 候選按鈕按下時標題改為次要文字色的手感，以及按住候選時候選列更新 | C2 | 只限實機 | 不適用：觸控手感 | 無 | TBD |
| 聲母簡拼（拼音、粵拼、注音只打聲母）的實機驗證 | C2 | 模擬器可查 | PASS（拼音 s、zh、nh；粵拼 n、ngd、gw；注音 x、5 皆有候選；倉頡、速成單鍵有候選） | SIM-03：evidence/2026-12-06-simulator/sim03-*.png；evidence/2026-12-06-simulator/test-summary.txt | TBD |
| 常用口語詞權重：注音連打組句 zaijianmian、yinggaishi 有沒有變差 | C2 | 模擬器可查 | PASS（再見面、應該是仍是首選；組句好壞屬主觀判斷，實機仍由使用者看） | SIM-04 補跑：evidence/2026-12-06-simulator/sim04-zhuyin-full.png；evidence/2026-12-06-simulator/test-summary.txt | TBD |
| 部分選字後按 Return，已選字保留 | C2 | 模擬器可查 | PASS（拼音 zhongguo 選「中」後按 Return：欄位只有「中」，輸入碼清空，沒有換行；沒選字時按 Return 只清碼，欄位沒有字） | SIM-05：evidence/2026-12-06-simulator/sim05-partial-pick-return.png；evidence/2026-12-06-simulator/test-summary.txt | TBD |
| 五種輸入法的實際手感 | 發佈說明 | 只限實機 | 不適用：由人判斷 | 無 | TBD |
| 五種輸入法的連打組句 | 發佈說明 | 模擬器可查 | PASS（同上，注音再見面、應該是；詞組見 SIM-02） | SIM-04、SIM-02：evidence/2026-12-06-simulator/test-summary.txt | TBD |
| 「修正」一：中文鍵盤在某些輸入下卡住（例如注音的部分組合） | 發佈說明 | 模擬器可查 | PASS（注音 noHang 與五方案隨機鍵、選字壓力測試） | ChineseSchemesDeviceUITests；evidence/2026-12-06-simulator/test-summary.txt | TBD |
| 「修正」二：部分選字後按空白鍵會清掉已選的字 | 發佈說明 | 模擬器可查 | PASS（見 H2） | SIM-05；evidence/2026-12-06-simulator/test-summary.txt | TBD |
| 注音與拼音在 iPhone 上的記憶體用量 | 發佈說明 | 只限實機 | 不適用：同 D1 | 無 | TBD |
| 新的 Windows、Linux、Mac 安裝檔 | 發佈說明 | 只限實機 | 不適用：只能在各自的電腦上安裝 | 無 | TBD |
| D20 空隙送出最近的鍵（英文頁、速成頁、符號頁） | 驗收報告 D20 | 模擬器可查 | PASS（英文頁 13 項；速成頁 q 與 w 間隙、a 左側縮進處；符號頁 1 與 2 間隙、左緣） | HitAreaUITests；SIM-11：evidence/2026-12-06-simulator/sim11-*.png；evidence/2026-12-06-simulator/test-summary.txt | TBD |
| D20 不搶候選字列、頂部區與手寫區；手寫提示時點擊不送字 | 驗收報告 D20 | 只限實機 | 不適用：手寫需要 ML Kit，arm64 模擬器沒有；候選字列與頂部區邊界本次未另測 | 無 | TBD |
| D21 按鍵聲音與震動開關（預設開、各自生效、靜音無聲、無完整取用無震動） | 驗收報告 D21 | 只限實機 | 不適用：聲音與震動；本次全程保持 rk.keySound 為 false，沒有開聲音 | 無 | TBD |
| D22 收起鍵：按下收起且文字保留（本機、英文頁） | 驗收報告 D22 | 模擬器可查 | PASS（按收起鍵後鍵盤消失，欄位文字 hello1@ 保留） | SIM-07：evidence/2026-12-06-simulator/sim07-dismissed.png | TBD |
| D22 收起鍵位置在即時／草稿左邊（遠端）、按鍵有聲 | 驗收報告 D22 | 只限實機 | 不適用：遠端模式需要完整取用與 Mac；聲音 | 無 | TBD |
| D23 按鍵音量與震動強度 | 驗收報告 D23 | 只限實機 | 不適用：聲音與震動 | 無 | TBD |
| D24 觸及範圍 v2：整塊分區與觸點校正 | 驗收報告 D24 | 模擬器可查 | PASS（同 D20 空隙項目） | HitAreaUITests；SIM-11；evidence/2026-12-06-simulator/test-summary.txt | TBD |
| D24 快速雙手連按 20 字無漏字、無錯序 | 驗收報告 D24 | 只限實機 | 不適用：需要雙手同時觸控 | 無 | TBD |
| D25 觸控板決策關卡（TP1：觸控到游標可見 E2E P95 小於 60 ms，M5 沒有積壓） | 驗收報告 D25 | 只限實機 | 不適用：需要實機、Mac 與藍牙 | 無 | TBD |
| D26 鍵盤版面優化：見下方 LAYOUT 各列 | 驗收報告 D26 | — | 見 LAYOUT 各列 | e2e/E2E-LAYOUT.md | TBD |
| LAYOUT 1 遠端已連線，狀態綠色「已連接」 | E2E-LAYOUT | 只限實機 | 不適用：遠端與 Mac | 無 | TBD |
| LAYOUT 2 Mac Receiver 關閉或離開範圍，紅色「未連接」，觸控板鍵變灰 | E2E-LAYOUT | 只限實機 | 不適用：遠端與 Mac | 無 | TBD |
| LAYOUT 3 尚未配對時紅色「尚未配對」 | E2E-LAYOUT | 只限實機 | 不適用：遠端模式需要完整取用，模擬器鍵盤沒有（按遠端被拒，見 G7） | 無 | TBD |
| LAYOUT 4 警告紅字最多兩行不截字 | E2E-LAYOUT | 只限實機 | 不適用：警告來自 Mac 狀態，需要遠端與 Mac | 無 | TBD |
| LAYOUT 5 本機模式：觸控板鍵隱藏，沒有提示時不顯示狀態 | E2E-LAYOUT | 模擬器可查 | 部分 PASS（本機觸控板鍵不存在，沒有提示時狀態列為空；與遠端位置比對的部分需實機） | SIM-07：evidence/2026-12-06-simulator/sim07-english.png | TBD |
| LAYOUT 6 切換遠端、本機、進入觸控板頁時五格位置不動 | E2E-LAYOUT | 只限實機 | 不適用：需要可進入的遠端模式 | 無 | TBD |
| LAYOUT 7 iPhone SE 寬度（375）頂部列不截字 | E2E-LAYOUT | 只限實機 | 不適用：只准使用 iPhone 18 Pro 模擬器，沒有 SE 寬度 | 無 | TBD |
| LAYOUT 8 英文頁、符號頁、手寫頁沒有版本行與空白候選列，各矮 36 pt | E2E-LAYOUT | 模擬器可查 | 截圖待人工目視（英文頁、符號頁截圖已存，測試沒有斷言版本行或候選列；手寫頁與矮 36 pt 的比對需實機） | SIM-07：evidence/2026-12-06-simulator/sim07-english.png、evidence/2026-12-06-simulator/sim07-symbols.png | TBD |
| LAYOUT 9 中文頁選速成，候選字列仍在頂部 | E2E-LAYOUT | 模擬器可查 | 截圖待人工目視（速成候選字非空，截圖已存；測試沒有斷言候選列位置） | SIM-01：evidence/2026-12-06-simulator/sim01-quick.png | TBD |
| LAYOUT 10 至 12 手寫頁候選字浮在書寫區、從候選字列空白處起筆、點候選字與刪除 | E2E-LAYOUT | 只限實機 | 不適用：手寫需要 ML Kit，arm64 模擬器沒有 | 無 | TBD |
| LAYOUT 13 重開鍵盤背板高度差（系統端已知問題） | E2E-LAYOUT | 只限實機 | 不適用：系統端現象 | 無 | TBD |
| A1 至 A10 準備：安裝版本比對、Mac 權限、配對狀態、設定入口、錄影 | E2E-T16-RC A | 只限實機 | 不適用：需要 iPhone 設定頁、Mac 與藍牙 | 無 | TBD |
| B1 至 B7 遠端打字、Mac 測試插入、長按空白填滿草稿 | E2E-T16-RC B | 只限實機 | 不適用：遠端與 Mac | 無 | TBD |
| B8、B9 Email 欄位與數字鍵盤欄位叫出鍵盤 | E2E-T16-RC B | 模擬器可查 | 未檢查：App 的測試輸入欄是一般文字欄，沒有 Email 與數字欄可用 | 無 | TBD |
| B10 按鍵高度、行距與震動的手感 | E2E-T16-RC B | 只限實機 | 不適用：手感 | 無 | TBD |
| B11 VoiceOver 逐鍵朗讀 | E2E-T16-RC B | 只限實機 | 不適用：VoiceOver 在實機檢查 | 無 | TBD |
| B12 iPhone SE 或 mini 的遠端草稿三行 | E2E-T16-RC B | 只限實機 | 不適用：遠端與機型 | 無 | TBD |
| B13 至 B20 遠端模式的符號頁（英文、中文各層） | E2E-T16-RC B | 只限實機 | 不適用：遠端與 Mac；相同換層邏輯的本機部分見 B21、B22 | 無 | TBD |
| B21 本機模式符號頁每層按數個鍵 | E2E-T16-RC B | 模擬器可查 | 部分 PASS（英文符號第 1 層的 1、@；第 2 層 [ ] { } # % ^ * + = 全數送出；中文符號頁未做） | SIM-07、SIM-12：evidence/2026-12-06-simulator/sim07-symbols.png、evidence/2026-12-06-simulator/sim12-layer2.png | TBD |
| B22 換層與換頁各來回 10 次 | E2E-T16-RC B | 模擬器可查 | 部分 PASS（英文符號頁 10 次來回：沒有多送字元，進頁面回到第 1 層；中文符號頁未做） | SIM-12：evidence/2026-12-06-simulator/sim12-after-round-trips.png | TBD |
| B23 英文頁空隙觸及 | E2E-T16-RC B | 模擬器可查 | PASS（13 項，本機模式；實機規格為遠端即時，鍵位判斷是同一段程式） | HitAreaUITests；evidence/2026-12-06-simulator/test-summary.txt | TBD |
| B24 符號頁空隙觸及（英文第 1、2 層與中文第 1 層） | E2E-T16-RC B | 模擬器可查 | 部分 PASS（英文符號第 1 層：間隙兩側與左緣各送最近的鍵；第 2 層與中文符號頁未做） | SIM-11：evidence/2026-12-06-simulator/sim11-symbols-gaps.png | TBD |
| B25 速成頁空隙觸及 | E2E-T16-RC B | 模擬器可查 | PASS（q 與 w 間隙兩側、第 2 行左側縮進處送最近的鍵） | SIM-11：evidence/2026-12-06-simulator/sim11-quick-gaps.png | TBD |
| B26 手寫頁空隙觸及 | E2E-T16-RC B | 只限實機 | 不適用：手寫需要 ML Kit | 無 | TBD |
| B27 長按空白鍵與刪除鍵從縫隙起按 | E2E-T16-RC B | 模擬器可查 | 未檢查：本次沒有寫從縫隙起按並長按的測試 | 無 | TBD |
| B28 手寫模型未就緒時點提示文字與手寫區邊緣 | E2E-T16-RC B | 只限實機 | 不適用：手寫 | 無 | TBD |
| B29 至 B34 按鍵聲音與震動開關的各種組合 | E2E-T16-RC B | 只限實機 | 不適用：聲音與震動 | 無 | TBD |
| B35 收起鍵位置（各頁、本機與遠端、草稿狀態） | E2E-T16-RC B | 模擬器可查 | 部分 PASS（本機英文頁收起鍵存在且有效；其他頁面與遠端未做） | SIM-07：evidence/2026-12-06-simulator/sim07-english.png | TBD |
| B36 至 B42 按鍵音量、震動強度、靜音鍵、音樂不被打斷、來電與 Siri | E2E-T16-RC B | 只限實機 | 不適用：聲音與震動 | 無 | TBD |
| B43 雙手快速連按 20 個字母 | E2E-T16-RC B | 只限實機 | 不適用：需要雙手同時觸控 | 無 | TBD |
| C1 至 C19 手寫（下載模型、書寫、候選、刪除、重寫、100 字命中率、底列位置） | E2E-T16-RC C | 只限實機 | 不適用：ML Kit 沒有 arm64 模擬器版本 | 無 | TBD |
| D1 本機模式用速成打 50 個常用字 | E2E-T16-RC D | 模擬器可查 | 部分 PASS（速成壓力測試：隨機 200 鍵、30 次選字欄位字數吻合；指定的 50 字沒有逐字列舉） | ChineseSchemesDeviceUITests（quick）；evidence/2026-12-06-simulator/test-summary.txt | TBD |
| D2、D3 遠端即時與遠端草稿的速成輸入 | E2E-T16-RC D | 只限實機 | 不適用：遠端與 Mac | 無 | TBD |
| D4 主 App 在手寫與速成之間切換，重開鍵盤 | E2E-T16-RC D | 只限實機 | 不適用：手寫需要 ML Kit（方案之間的切換見 C2 項目） | 無 | TBD |
| D5 速成輸入中按刪除與換行 | E2E-T16-RC D | 模擬器可查 | PASS（刪除先退一碼、沒有碼才刪字；換行有碼時只清碼） | ChineseSchemesDeviceUITests（quick，邊界項目）；SIM-05；evidence/2026-12-06-simulator/test-summary.txt | TBD |
| D6 有兩碼輸入碼時按住刪除 | E2E-T16-RC D | 模擬器可查 | PASS（按住只退一碼，不連刪，已送出的字保留；再按住退掉最後一碼；沒有碼時按住才刪字） | SIM-12：evidence/2026-12-06-simulator/test-summary.txt | TBD |
| D7 Shift 後按字母、空白、候選字、換行，收起再打開 | E2E-T16-RC D | 模擬器可查 | 部分 PASS（Shift 後按 a 送出大寫 A，之後回到輸入碼；Shift 後按空白、候選字、換行與重開未做） | SIM-08：evidence/2026-12-06-simulator/sim08-after-shift.png | TBD |
| D8 輸入沒有字的碼（zz）再按空白 | E2E-T16-RC D | 模擬器可查 | PASS（zz 沒有候選，按空白後輸入碼清除，欄位沒有字） | SIM-12：evidence/2026-12-06-simulator/sim12-zz-space.png | TBD |
| D9 符號頁、中英鍵、地球鍵來回切換 | E2E-T16-RC D | 模擬器可查 | 部分 PASS（符號頁、中英鍵來回正常；回到中文頁時輸入碼已清除沒有單獨驗證） | SIM-07：evidence/2026-12-06-simulator/sim07-chinese.png | TBD |
| D10 主 App「關於與授權」列出授權 | E2E-T16-RC D | 模擬器可查 | PASS（ML Kit、速成、librime 摘要三項都在授權頁） | SIM-09：evidence/2026-12-06-simulator/sim09-licenses.png | TBD |
| E1 至 E29 聽寫同步與聽寫探測 | E2E-T16-RC E | 只限實機 | 不適用：系統聽寫與麥克風 | 無 | TBD |
| F1 至 F20 Mac 輸入法、焦點與跨 App 矩陣 | E2E-T16-RC F | 只限實機 | 不適用：Mac 與藍牙 | 無 | TBD |
| G1 至 G6 burst、藍牙關閉、Mac 撤銷輔助使用 | E2E-T16-RC G | 只限實機 | 不適用：Mac 與藍牙 | 無 | TBD |
| G7 關閉完整取用後叫出鍵盤、打字、再按遠端 | E2E-T16-RC G | 模擬器可查 | 部分 PASS（模擬器鍵盤沒有完整取用：打字正常；按遠端被拒，模式維持本機並顯示「遠端需要開啟『允許完整取用』」；在設定頁關閉並重複 3 次需實機） | SIM-07：evidence/2026-12-06-simulator/sim07-remote-refused.png | TBD |
| G8 寫入 probe 後關閉完整取用，看 App Group 能否讀 | E2E-T16-RC G | 只限實機 | 不適用：同 C1 D4 | 無 | TBD |
| G9 選速成後關閉完整取用開啟鍵盤 | E2E-T16-RC G | 模擬器可查 | 部分 PASS（模擬器鍵盤沒有完整取用，速成照常使用；在設定頁切換完整取用需實機） | SIM-01：evidence/2026-12-06-simulator/sim01-quick.png | TBD |
| G10 關閉完整取用時按幾個鍵 | E2E-T16-RC G | 模擬器可查 | 部分 PASS（沒有完整取用時打字正常；震動與聲音退回需實機） | SIM-07：evidence/2026-12-06-simulator/sim07-english.png | TBD |
| G11 至 G23 藍牙開關、睡眠喚醒、鎖屏、Console、Mac 面板與系統設定入口 | E2E-T16-RC G | 只限實機 | 不適用：藍牙、Mac 與系統設定 | 無 | TBD |
| H1 至 H19 重連、配對、登入項目 | E2E-T16-RC H | 只限實機 | 不適用：藍牙與 Mac | 無 | TBD |
| Z1 至 Z3 收尾 | E2E-T16-RC Z | 只限實機 | 不適用：Mac 與回報 | 無 | TBD |

## 小計

| 類別 | 列數 |
|---|---|
| 模擬器可查 | 34 |
| 只限實機 | 49 |
| 轉列（D26 指向 LAYOUT 各列） | 1 |
| 合計 | 84 |

| 模擬器可查的結果 | 列數 |
|---|---|
| PASS | 19 |
| 部分 PASS | 11 |
| 截圖待人工目視 | 2 |
| 未檢查 | 2 |

實機欄全部是 TBD。模擬器 PASS 不取代實機驗證。
