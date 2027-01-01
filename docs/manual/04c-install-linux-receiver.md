# 04c 安裝 Linux 接收端

Linux 接收端是安裝在 Ubuntu 或 Debian 電腦上的接收程式。iPhone 傳來的文字與觸控板動作，由它輸入到電腦目前在最前面的視窗。它沒有主視窗，只在頂端列的右側（Xfce 是面板的系統匣）顯示一個圖示。

這一章適用於 Ubuntu 26.04（GNOME）與 Debian 13（Xfce）。兩者的輸入方式不同，不同的地方會分開說明。Mac 請看 [04 安裝 Mac Receiver](04-install-mac-receiver.md)，Windows 請看 [04b 安裝 Windows 接收端](04b-install-windows-receiver.md)。

**Debian 13（Xfce）需要 v0.3.0 Alpha 或之後的版本。** 舊版在 Xfce 可以配對，但不能打字，也不能移動游標。

## 需求

| 項目 | 需求 |
|---|---|
| 作業系統（二選一） | Ubuntu 26.04，x86_64，桌面為 GNOME，工作階段為 Wayland |
| | Debian 13，x86_64，桌面為 Xfce，工作階段為 X11 |
| 藍牙 | 電腦有藍牙（支援 Bluetooth LE），而且已開啟 |
| 權限 | 安裝時需要 `sudo`，執行接收端不需要 |
| 網路 | 沒有網路也能使用，文字只經藍牙傳送。按「配對新裝置」後的配對時段內，接收端會在區域網路尋找 Mac，見[隱私說明](../distribution/privacy-note.md) |

安裝套件會一併安裝下列相依套件：`zenity`、`gnome-keyring`、`bluez`。

輸入文字在 Ubuntu 還需要 `xdg-desktop-portal` 與 `xdg-desktop-portal-gnome`。從 v0.3.0 開始，這兩個是建議套件；Ubuntu 的 GNOME 桌面通常已經有，沒有時執行 `sudo apt install xdg-desktop-portal-gnome`。Xfce 用不到這兩個套件。

## 一、下載、驗證並安裝

1. 從 GitHub Release 取得 `remote-keyboard_0.3.0.alpha.1_amd64.deb`，以及同一頁的 `SHA256SUMS.txt`。
2. 打開「終端機」，執行下面的指令，把檔案路徑換成你的 `.deb` 位置。

```bash
sha256sum remote-keyboard_0.3.0.alpha.1_amd64.deb
```

3. 比對輸出的值與 `SHA256SUMS.txt` 裡該檔案的值，兩者必須完全相同。值不同時請重新下載，不要安裝。
4. 在 `.deb` 所在的資料夾執行：

```bash
sudo apt install ./remote-keyboard_0.3.0.alpha.1_amd64.deb
```

安裝後，`/usr/bin/rk-receiver` 是接收端，`/usr/bin/rk-diag` 是診斷工具，應用程式選單多了一個「Remote Keyboard」項目。

## 二、第一次執行

1. 打開應用程式選單，執行「Remote Keyboard」。
2. 只有 Ubuntu：第一次執行時，系統跳出視窗，詢問是否允許 Remote Keyboard 使用「遠端桌面」（Remote Desktop）。按「允許」。
3. 頂端列的右側（Xfce 是面板的系統匣）出現 Remote Keyboard 的圖示。

在 Xfce（X11）不會跳出授權視窗，也沒有「重新授權」這個項目，因為 X11 本來就讓同一位使用者執行的任何程式送出按鍵與移動游標。

在 Ubuntu，遠端桌面的授權讓接收端可以把按鍵與游標移動送進桌面。沒有授權就不能輸入，系統匣的狀態會顯示「電腦未授權，請選「重新授權」」，這時選系統匣選單的「重新授權」，再按一次「允許」。授權記錄在接收端，之後不會再問。

成功時，系統匣選單的第一行顯示「接收中，等待手機連線」。

## 三、系統匣選單

點頂端列或面板上的 Remote Keyboard 圖示，打開選單。選單的文字依系統語言決定，語言是中文時顯示下表的中文，其他語言顯示英文。

| 項目（中文） | 項目（英文） | 說明 |
|---|---|---|
| 第一行（狀態）：接收中，等待手機連線、已連線：手機名稱、配對中，請在手機或 Mac 上開啟配對畫面、已停止接收、電腦未授權，請選「重新授權」 | Receiving, waiting for a phone; Connected: phone name; Pairing: open the pairing screen on the phone or Mac; Receiving stopped; Not authorized to type: choose Authorize again | 目前的狀態。這一行不能按 |
| 停止接收、開始接收 | Stop receiving、Start receiving | 「停止接收」會中斷目前連線並停止掃描，直到按「開始接收」或重新啟動接收端才恢復。「已停止」不會存入設定，重新啟動後一律接收中 |
| 電腦名稱　改名… | Computer name　Rename… | 這一行以目前的電腦名稱開頭，預設是「Linux」。按下去會出現輸入框，用來改這台電腦在手機上顯示的名稱，最多 32 個位元組。改名後，已配對的 iPhone 要重新配對才會顯示新名稱 |
| 配對新裝置 | Pair a new device | 開始配對，見 [05 配對](05-pairing.md)。已停止接收時不能按 |
| 已配對的裝置 | Paired devices | 列出已配對的手機。選一支手機，再按「刪除」，就解除這支手機的配對。沒有任何手機時顯示「尚未配對任何裝置」。最多可以配對 8 部 |
| 允許觸控板控制 | Allow trackpad control | 勾選時，iPhone 可以控制游標，見 [07 觸控板](07-trackpad.md) |
| 非 ASCII 文字改用貼上 | Paste non-ASCII text | 只在 Ubuntu 出現，預設勾選。見本章第六節 |
| 開機自動啟動 | Start at sign-in | 勾選時，登入桌面後自動執行接收端 |
| 重新授權 | Authorize again | 只在 Ubuntu 出現。重新要求「遠端桌面」的授權 |
| 藍牙控制器 | Bluetooth adapter | 電腦有一張以上的藍牙卡時才會出現。選另一張卡，接收端會重新啟動並改用它 |
| 匯出診斷資料 | Export diagnostics | 產生診斷用的 zip 檔並開啟所在資料夾，內容見 [接收端排錯](../troubleshooting-receiver.md) |
| 結束 | Quit | 結束接收端，iPhone 就無法連到這台電腦 |

接收端有訊息要你處理時，會用下列其中一種方式顯示。「選單第一行」是系統匣選單最上方的狀態；「提示文字」是游標停在系統匣圖示上時出現的文字；「視窗」是跳出的對話框，按「確定」關閉。

| 訊息 | 顯示方式 | 處理 |
|---|---|---|
| 無法輸入，請重新啟動接收端 | 選單第一行 | 只在 Xfce 出現，手機已連線時不會顯示。結束接收端，再從應用程式選單執行一次 |
| 這個桌面環境不支援打字 | 選單第一行 | 改用本章「需求」列出的桌面環境 |
| 這支手機需要重新配對 | 提示文字 | 在手機與電腦兩邊重新配對 |
| 請更新 iPhone App | 提示文字 | 把 iPhone App 更新到同一版 |
| 配對失敗，請再試一次 | 視窗 | 重新按「配對新裝置」 |
| 已配對 8 部裝置，請先刪除一部 | 視窗 | 到「已配對的裝置」刪除不用的手機 |
| 無法儲存配對資料 | 視窗 | 重新配對；仍失敗就匯出診斷資料 |
| 藍牙未開啟，無法掃描 | 提示文字 | 開啟電腦的藍牙 |
| 讀不到已配對裝置的金鑰，鑰匙圈可能還沒解鎖 | 提示文字 | 解鎖 GNOME 鑰匙圈，接收端稍後會再讀一次 |
| 設定檔無法讀取，也無法備份；這次的設定不會儲存，原檔保持不動 | 視窗 | 匯出診斷資料，見 [接收端排錯](../troubleshooting-receiver.md) |

## 四、開機自動啟動與從舊的手動安裝升級

在系統匣選單勾選「開機自動啟動」，接收端會在 `~/.config/autostart/remote-keyboard.desktop` 寫入自動啟動項目，指向 `/usr/bin/rk-receiver`。

以前把接收端手動複製到 `~/.local/bin` 的人，升級時：

1. 結束執行中的接收端。
2. 刪除 `~/.local/bin/rk-receiver` 與 `~/.local/bin/rk-diag`，避免終端機執行到舊的那一份。
3. 安裝 `.deb`，從應用程式選單啟動「Remote Keyboard」。

接收端啟動時，如果自動啟動已經開啟，而項目指向的不是自己，會把項目改寫成 `/usr/bin/rk-receiver`，所以不必重新勾選。

開機時如果使用「自動登入」，不必輸入密碼，GNOME 鑰匙圈就不會解鎖。這時接收端讀不到已配對裝置的金鑰，系統匣提示「讀不到已配對裝置的金鑰，鑰匙圈可能還沒解鎖」，iPhone 也連不上。解決方式擇一：

- 在「設定」的使用者頁面（Ubuntu；Xfce 則在登入管理員的設定）關閉「自動登入」，開機時輸入密碼。
- 用「密碼與金鑰」（seahorse）把「登入」鑰匙圈的密碼改成空白。這樣開機就不必解鎖，但能操作這台電腦的人都能讀取鑰匙圈裡的內容。

## 五、升級與解除安裝

| 情況 | 做法 |
|---|---|
| 升級 | 對新的 `.deb` 再執行一次 `sudo apt install ./檔名.deb`。設定與配對都保留 |
| 從 v0.1 升級 | 這個版本的通訊協定是 v4，與 v0.1 不相容。iPhone App 與 Mac Receiver 都要更新，所有電腦都要重新配對 |
| 解除安裝 | `sudo apt remove remote-keyboard` |

設定檔在 `~/.config/remote-keyboard/config.json`，log 在 `~/.local/state/remote-keyboard/logs/`。解除安裝不會刪除這兩個位置。要完全清除，自行刪除。

## 六、使用時要知道的事

| 項目 | 說明 |
|---|---|
| 沒有焦點安全閘 | Linux 接收端不判斷目前的欄位是什麼。文字會送到目前最前面的視窗，包括密碼欄。要打字前，先確認游標在你要輸入的欄位，不要用這個鍵盤輸入密碼 |
| 非 ASCII 文字用貼上（Ubuntu） | 中文、表情符號等非 ASCII 文字，預設經剪貼簿貼上。貼完後，接收端會放回剪貼簿原本的文字；原本是圖片等其他內容時，剪貼簿會被清空。取消勾選「非 ASCII 文字改用貼上」就不會動剪貼簿，但接收端只能直接打出 Latin-1 範圍內的字元 |
| 逐字輸入（Xfce） | 所有文字都逐字打出，不會動剪貼簿，每 100 個字約需 2.5 至 3.5 秒。文字還在輸入時，不要用電腦本身的鍵盤打字，否則兩邊的字會混在一起 |
| 選單開著時不能輸入（Xfce） | 系統匣選單或其他選單開著時會佔用鍵盤，手機傳來的文字會送到選單，不會進入視窗。先按 Esc 關閉選單再打字 |
| 捲動（Xfce） | 捲動以滑鼠滾輪的一格為單位，不是連續捲動 |
| 藍牙卡 | 電腦有多張藍牙卡時，在「藍牙控制器」選擇要用哪一張 |
| 連不上時 | iPhone 的 Remote Keyboard 鍵盤要在畫面上，接收端才會連線。先看系統匣的第一行狀態是不是「已停止接收」；在 Ubuntu 也要看是不是「電腦未授權」 |
| iPhone 顯示「電腦未授權」（Xfce） | Xfce 不需要授權。這表示接收端無法輸入，重新啟動接收端即可 |

成功時，iPhone 鍵盤的狀態格顯示這台電腦的名稱與「已連接」。

## 七、選用：縮短連線間隔，讓觸控板更順

Linux 的預設藍牙連線間隔較長，觸控板可能有延遲感。下面兩個指令把指定藍牙卡的連線間隔縮到 7.5 至 15 毫秒。這是選用的，需要 root 權限，接收端不會替你執行，由你自己決定要不要做。

先找出接收端使用的藍牙卡名稱，例如 `hci0`、`hci1`（執行 `ls /sys/class/bluetooth` 可以列出），把下面的 `hciN` 換成它：

```bash
echo 6 | sudo tee /sys/kernel/debug/bluetooth/hciN/conn_min_interval
echo 12 | sudo tee /sys/kernel/debug/bluetooth/hciN/conn_max_interval
```

| 項目 | 說明 |
|---|---|
| 影響範圍 | 只影響指定的那張藍牙卡，不改 `/etc/bluetooth/main.conf`，也不需要重啟 `bluetoothd` |
| 重新開機 | 重新開機後會還原，要再做一次 |
| 數值 | 以 1.25 毫秒為單位，6 與 12 就是 7.5 與 15 毫秒 |

完成之後，接收端已經可以和 iPhone 配對。

下一章：[05 配對](05-pairing.md)
