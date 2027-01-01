# 05 配對

配對讓 iPhone 與電腦互相認得對方。只有配對過的 iPhone 才能把文字送進這部電腦，所以配對時要核對兩邊畫面上的六位數配對碼。配對只需要做一次。

這一章先講 Mac 的步驟，再講 [Windows 與 Linux 的配對步驟](#windows-與-linux-的配對步驟)。每台電腦各配對一次，iPhone 最多記住 8 台電腦，每台電腦最多記住 8 支手機。

開始前請確認：

| 項目 | 狀態 |
|---|---|
| Mac | Remote Keyboard Receiver 已開啟，藍牙與輔助使用都已允許（見 [04 安裝 Mac Receiver](04-install-mac-receiver.md)） |
| iPhone | Remote Keyboard 已安裝，藍牙已允許（見 [03 安裝 iPhone App](03-install-iphone-app.md)） |
| 距離 | iPhone 放在 Mac 旁邊 |

v0.2 的 iPhone App 把「已配對 Mac」改稱「已配對電腦」，把「配對 Mac」改稱「新增電腦」。下面 Mac 步驟的截圖與文字仍用舊名稱，操作位置相同。

配對有時間限制，畫面上會顯示「剩餘 mm:ss」的倒數。超時沒有完成，會顯示「配對逾時，未儲存」，重新開始即可。

## 配對步驟

1. 在 Mac 點選單列的鍵盤圖示，打開 Receiver 面板。
2. 按「配對新 iPhone」。面板顯示「請在 iPhone 的 Remote Keyboard 開啟「配對 Mac」」，並開始倒數。

<img src="images/mac-receiver-pairing-wait.png" width="280" alt="Mac Receiver 面板的配對區，顯示請在 iPhone 的 Remote Keyboard 開啟配對 Mac，並有剩餘時間與取消按鈕">

3. 在 iPhone 打開 **Remote Keyboard**。
4. 在最上方的「設定進度」按「已配對 Mac」（尚未配對時，這一列旁邊顯示「尚未配對」）。三項都完成、只剩一行「設定完成」時，先按「設定完成」展開。
5. 進入「已配對 Mac」頁，按「配對 Mac」。畫面顯示「在 Mac 的選單列 App 按「配對新 iPhone」，這個畫面會自動連上。」，幾秒內會自動連上 Mac。

連上之後，兩邊都會顯示同一組六位數配對碼。

6. 在 iPhone 與 Mac 上，核對兩邊的六位數字是否完全相同。

<img src="images/iphone-rk-pairing-code.png" width="320" alt="iPhone 的配對 Mac 畫面，顯示六位數配對碼，下方有確認與取消">

<img src="images/mac-receiver-pairing-code.png" width="280" alt="Mac Receiver 面板顯示請核對 iPhone 上的配對碼，下方有同一組六位數字與確認、取消按鈕">

7. 兩邊的數字相同時，在 Mac 按「確認」。
8. 在 iPhone 按「確認」。

數字不同時，不要按確認，在兩邊都按「取消」，再從步驟 1 重新開始。

9. 兩邊各自顯示「已儲存」。Mac 顯示「已儲存。iPhone 也按確認之後，再按完成。」，iPhone 顯示「已儲存。Mac 也按確認之後，再按完成。」

<img src="images/mac-receiver-pairing-saved.png" width="280" alt="Mac Receiver 面板顯示已儲存，iPhone 也按確認之後再按完成，右側有完成按鈕">

<img src="images/iphone-rk-pairing-saved.png" width="320" alt="iPhone 的配對 Mac 畫面顯示已儲存，Mac 也按確認之後再按完成，下方有完成">

10. 在 Mac 按「完成」。
11. 在 iPhone 按「完成」。

兩邊都按過「確認」之後，才能按「完成」。

<img src="images/iphone-rk-after-pair.png" width="320" alt="iPhone 的已配對 Mac 頁面，列出已配對 Mac、配對 Mac 與紅色的解除配對，下方說明在 Mac 按配對新 iPhone 再回到這裡按配對 Mac">

<img src="images/mac-receiver-paired.png" width="280" alt="Mac Receiver 面板的配對區顯示已配對 iPhone，下方有配對新 iPhone 與解除配對按鈕，並提示配對完成">

成功時，iPhone 的「已配對 Mac」頁顯示「已配對 Mac」，Mac 面板顯示「配對：已配對 iPhone」與「配對完成」。

## Windows 與 Linux 的配對步驟

開始前，確認接收端已安裝並在執行（見 [04b 安裝 Windows 接收端](04b-install-windows-receiver.md) 或 [04c 安裝 Linux 接收端](04c-install-linux-receiver.md)），電腦的藍牙已開啟，iPhone 放在電腦旁邊。配對時段是 120 秒。

1. 在電腦的系統匣選單按「配對新裝置」。選單的第一行變成「配對中，請在手機或 Mac 上開啟配對畫面」。已停止接收時這一項不能按，先按「開始接收」。
2. 在 iPhone 打開 **Remote Keyboard**，到最上方的「設定進度」，按「已配對電腦」，再按「新增電腦」。畫面顯示「在電腦的接收端選單按「配對新 iPhone」（Windows、Linux 為「配對新裝置」），這個畫面會自動連上。」，幾秒內會自動連上電腦。
3. 連上之後，iPhone 顯示「要配對的電腦」（電腦名稱與平台）和六位數的「配對碼」，電腦同時跳出一個對話框，顯示手機名稱與同一組配對碼。電腦名稱下面的橙色文字「沒有密碼欄保護：文字會送到最前面的視窗」是提醒，不是錯誤，可以繼續配對：

| 系統 | 對話框 | 按鈕 |
|---|---|---|
| Windows | 標題「Remote Keyboard」，內容「手機「手機名稱」要求配對。配對碼：六位數字。手機上顯示的配對碼相同嗎？」 | 「是」「否」，文字依 Windows 的顯示語言 |
| Linux | 標題「配對新裝置」，內容同上 | 「相符」「不相符」 |

4. 核對 iPhone 與電腦對話框上的六位數字是否完全相同。相同時，在電腦按「是」（Windows）或「相符」（Linux），在 iPhone 按「確認」。數字不同時，在電腦按「否」或「不相符」，在 iPhone 按「取消」，再從步驟 1 重新開始。

   如果對話框寫的是「電腦「…」要求配對」，而不是手機，請按「否」或「不相符」。這一版還沒有從 Mac 控制這台電腦的功能，你的 Mac 不會提出這個要求。拒絕後配對時段會結束，要配對手機請再從步驟 1 開始。

5. iPhone 顯示「已儲存。電腦也按確認之後，再按完成。」，按「完成」。電腦沒有「完成」按鈕，按過「是」或「相符」就結束。

電腦端的對話框在連線中斷或配對時段結束時會自己關閉。

成功時，iPhone 的「已配對電腦」頁列出這台電腦（平台名稱後面有「沒有密碼欄保護」），電腦的系統匣選單的「已配對的裝置」列出這支手機。電腦端的失敗訊息見 04b 或 04c 的系統匣提示表。

## 配對失敗時的訊息

| 位置 | 訊息 | 處理 |
|---|---|---|
| iPhone | 藍牙未開啟，請開啟後再試 | 開啟 iPhone 的藍牙後重試 |
| iPhone | 尚未允許藍牙，請到設定開啟 | 按「到設定開啟藍牙」，開啟藍牙後回來重試 |
| iPhone | 配對逾時，未儲存 | 重新從步驟 1 開始 |
| iPhone | Mac 已取消或連線中斷，未儲存 | 確認 Mac 沒有按取消，重新開始 |
| iPhone | 配對失敗，未儲存 | 重新開始 |
| iPhone | 無法儲存配對，請再試一次 | 按「重試」，或重新開始 |
| Mac | 無法儲存配對，請再試一次 | 重新按「配對新 iPhone」 |
| iPhone | 無法開始配對，請再試一次 | 按「重試」，仍不行就關閉 App 後重開 |
| Mac | 配對失敗，未儲存 | 重新開始 |
| Mac | 配對已取消 | 重新開始 |

藍牙相關的失敗，請先確認 Mac 面板最上方沒有紅字說明。

## 重新配對與解除配對

| 情況 | 做法 |
|---|---|
| 鍵盤顯示「配對驗證失敗」，或想換一部 iPhone | 兩邊重新配對：Mac 按「配對新 iPhone」，iPhone 按「配對 Mac」，核對配對碼後兩邊都按「確認」，最後按「完成」 |
| 想取消這一組配對 | 在 Mac 面板按「解除配對」，在 iPhone 的「設定進度 > 已配對 Mac」頁按「解除配對」。Windows 與 Linux 在系統匣的「已配對的裝置」選那支手機，按「刪除」 |

解除配對之後，iPhone 鍵盤在遠端模式會顯示「尚未配對」，需要重新配對才能傳送文字。

## 更新之後

| 更新對象 | 配對 | 需要做的事 |
|---|---|---|
| Mac Receiver（v0.2 之後的更新） | 保留，不用重新配對 | 重新允許輔助使用，見 [04 安裝 Mac Receiver](04-install-mac-receiver.md) |
| iPhone App（v0.2 之後的更新） | 同一個 Apple 帳號簽署時保留 | 打開 App，確認「設定進度」的「已配對 Mac」顯示「已配對」 |
| Windows 接收端、Linux 接收端（v0.2 之後的更新） | 保留，不用重新配對 | 不用做任何事 |
| 從 v0.1 更新到 v0.2 | 不保留 | 通訊協定升到 v4，與 v0.1 不相容。iPhone App 與 Mac Receiver 都要更新，所有電腦都要重新配對 |

詳細的更新方式見 [09 續簽與更新](09-refresh-and-update.md)。

下一章：[06 使用鍵盤](06-using-the-keyboard.md)
