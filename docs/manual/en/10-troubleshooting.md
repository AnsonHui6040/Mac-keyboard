# 10 Troubleshooting

Find the situation that matches yours, then follow the steps in the last column. The problems are in five groups: install and refresh, keyboard and app installation, Mac Receiver, Windows and Linux receivers, and keyboard connection and typing.

Remote Keyboard and Mac Receiver show Chinese on your screen, so this chapter writes every message, button and setting name in English first, with the Chinese exactly as it appears on screen in parentheses after it. Match the Chinese text to what you see.

When you report a problem, include the full error code and your iOS version. Do not send passwords, Apple Account details, two-factor codes, pairing files or certificates.

## Install and refresh

| Problem | How to check | What to do |
|---|---|---|
| You cannot sign in to your Apple Account, or the screen freezes | SideStore freezes during sign-in or shows an error code | Check that the capitalization of your account name is correct. If you see -80045, follow the Anisette setup in [02 Install SideStore](02-install-sidestore.md). In SideStore settings, switch to a different Anisette server. If it still fails, use a separate Apple Account just for this |
| You do not receive the two-factor code | SideStore asks for a code but none arrives | iOS 18.1 or later: turn off Wi-Fi and cellular data first, go to Settings > your name > Sign-In & Security > Get Verification Code, then enter the code in SideStore |
| LocalDevVPN will not connect, or you see (1414) or (27) | Check that both Wi-Fi and LocalDevVPN show as connected | Turn off DNS-blocking tools and any other VPN. Reopen SideStore and LocalDevVPN. If it still fails, replace the pairing file |
| The pairing file is no longer valid, and you see (1006) or (1414) | Both connections are fine but it still fails | On the Mac, use iloader: choose Delete Stored Pairing, pick your device, tap Trust on the iPhone, then go to Manage Pairing File and click Place next to SideStore. It is done only when you see a success message |
| The IPA is the wrong format, and you see (1007) | Compare the SHA-256 using `shasum -a 256` | Download the IPA again. If the value is still different, report it to the developer |
| Signing fails, and you see ldid, (3007), (3008) or (3017) | Write down the full error code | Refresh again in SideStore and retry. If it still fails, report the error code to the developer. Do not send certificates |
| The app will not open after installing | The app icon closes as soon as you tap it | First check that you trusted the developer and turned on Developer Mode (see [02 Install SideStore](02-install-sidestore.md)). Then check that the app has not expired, and refresh. Report your iOS version to the developer |
| You are over the App ID limit, and you see (1009) or (3013) | Check the remaining App IDs in My Apps | App IDs cannot be deleted by hand. You have to wait until the oldest one reaches 7 days. Do not delete and reinstall repeatedly |
| More than 3 apps | The install says the limit is reached, or iOS says "This app cannot be installed because its integrity could not be verified." | A free account allows at most 3 sideloaded apps at a time, and SideStore uses 1 of them. Turn off or remove other apps signed with the same Apple Account, including apps you installed yourself with Xcode |
| The app has expired | Tapping the icon does nothing | Connect to Wi-Fi and LocalDevVPN, then refresh. Do not delete the app |
| Data is gone after an update | Pairing or settings have disappeared | Check whether you changed accounts or deleted the old version. Pair again, and report what happened |
| iOS 26.4 or later, and Refresh shows (27) | The Stable version cannot refresh | Report your iOS version to the developer. SideStore's official documentation says you may need to switch to the nightly version |

Official resources: [Prerequisites](https://docs.sidestore.io/docs/installation/prerequisites), [Install steps](https://docs.sidestore.io/docs/installation/install), [FAQ](https://docs.sidestore.io/docs/faq), [Troubleshooting](https://docs.sidestore.io/docs/troubleshooting).

## Keyboard and app installation

| Problem | How to check | What to do |
|---|---|---|
| Remote Keyboard is not in the keyboard list | Go to Settings > General > Keyboard > Keyboards > Add New Keyboard and look | The extension may have been removed during installation. Install the IPA again, and for the extension choose "Keep App Extensions (Register App ID for Each Extension)" |
| Pairing does not work, or settings are not shared | The app shows not paired, or the keyboard cannot read the settings | Check that Allow Full Access is turned on. Report it to the developer, because this is one of the things being tested |
| The handwriting page cannot recognize writing | The handwriting page shows no candidate characters, or the Chinese page turns into Quick (速成) | In the app, open Chinese input and handwriting (中文輸入與手寫) and check that the handwriting model status is Downloaded (已下載). Also check that Allow Full Access is turned on |

## Mac Receiver

| Problem | How to check | What to do |
|---|---|---|
| It is blocked when you open it | A message says Apple cannot verify the app | Click Done, go to System Settings > Privacy & Security, and in the Security section click Open Anyway. For the steps, see [04 Install the Mac Receiver](04-install-mac-receiver.md) |
| The panel shows Accessibility is not authorized, cannot type text (尚未授權輔助使用，無法輸入文字) | Red text at the top of the panel | Go to System Settings > Privacy & Security > Accessibility and turn on Remote Keyboard Receiver. If it is not in the list, click "+" to add it. If the switch is already on and the message still shows, remove it and add it again |
| The panel shows red text about Bluetooth | Red text about Bluetooth at the top of the panel | Turn on Bluetooth on the Mac. Or click Open Bluetooth Settings (打開藍牙設定) and turn on the switch for Remote Keyboard Receiver |
| Accessibility is asked for again after an update | The panel shows Accessibility is not authorized, cannot type text (尚未授權輔助使用，無法輸入文字) | This is normal. You have to allow it once more after an update. Your pairing is kept |

## Windows and Linux receivers

Log locations, exporting diagnostics, connection-time statistics, trackpad-timing statistics and the meaning of each failure kind are in [Receiver troubleshooting](../../troubleshooting-receiver.md) (in Chinese). The table below covers only the most common cases.

| Problem | How to check | What to do |
|---|---|---|
| Windows blocks it the first time | "Windows protected your PC" appears | Click More info (其他資訊), then Run anyway (仍要執行). See [04b Install the Windows receiver](04b-install-windows-receiver.md) |
| The tray menu status is Receiving stopped (已停止接收) | The first line of the menu | Choose Start receiving (開始接收). While stopped, the phone cannot connect |
| The tooltip says Bluetooth is off, scanning is not running (藍牙未開啟，無法掃描) | The tray icon's tooltip | Turn on Bluetooth on the computer. The receiver starts scanning again by itself |
| The tooltip says This phone needs to be paired again (這支手機需要重新配對) | The tray icon's tooltip | Pair again on both devices, see [05 Pairing](05-pairing.md). You always have to pair again after updating from v0.1 |
| Ubuntu status is Not authorized to type: choose Authorize again (電腦未授權，請選「重新授權」) | The first line of the tray menu | Choose Authorize again (重新授權) and click Allow in the window that opens. See [04c Install the Linux receiver](04c-install-linux-receiver.md) |
| Debian 13 (Xfce) does not type, and the menu says Cannot type: restart the receiver (無法輸入，請重新啟動接收端) or the iPhone shows 電腦未授權 | The first line of the tray menu, or the iPhone keyboard | Choose Quit (結束) in the tray menu, then run Remote Keyboard from the application menu |
| Debian 13 (Xfce) is connected but no text appears | While the tray menu or another menu is open | Press Esc to close the menu, then type |
| On Ubuntu, the clipboard changes after typing Chinese | After entering non-ASCII text | By default such text is pasted. Afterwards the receiver puts the previous text back, but other content, such as an image, is cleared. Clear Paste non-ASCII text (非 ASCII 文字改用貼上) to stop that, but then only Latin-1 characters can be typed directly |
| The trackpad feels laggy on Linux | The pointer trails your finger | You can run the optional commands that shorten the connection interval. See section 7 of [04c Install the Linux receiver](04c-install-linux-receiver.md) |
| One Windows window ignores input | Other windows work, only this one does not respond | That window runs as administrator and does not receive input. Open it with normal permissions |
| Text lands in the wrong window | After typing, the text appears somewhere else | Windows and Linux have no focus safety gate, so text goes to the window that is in front. Put the cursor in the field you want before you type |
| You need to give diagnostics to the developer | The problem keeps coming back | Choose Export diagnostics (匯出診斷資料) in the tray menu. It holds event kinds, lengths, times and results only, with no typed text |

## Keyboard connection and typing

| Problem | How to check | What to do |
|---|---|---|
| The keyboard stays at Not connected (未連接) | The status line is red and says not connected, and the Trackpad (觸控板) key is gray | First check that the receive status in the menu bar panel is Receiving (接收中). If it says Stopped (已停止), click Start receiving (開始接收). If it still does not work, close any browser tab or other app that is stuck on a password field, because it may have secure input turned on. If that does not help, hide the keyboard and bring it up again, or quit the Receiver and reopen it |
| The keyboard shows Handwriting model import failed (手寫模型匯入失敗) | In the app, under Chinese input and handwriting (中文輸入與手寫) | Under Handwriting model (手寫模型) in Chinese input and handwriting (中文輸入與手寫), tap Delete handwriting model (刪除手寫模型), then tap Download handwriting model (下載手寫模型) to download it again, then go back to the keyboard |
| The app's main screen shows Connection problem (連線有問題) | The first line under Setup progress (設定進度) once it is expanded | Tap that line and follow the screen. It disappears by itself the next time the keyboard connects |
| The keyboard shows Pairing verification failed (配對驗證失敗) | The pairing status in the Mac Receiver menu bar panel | Pair again on both devices: click Pair new iPhone (配對新 iPhone) on the Mac, tap Pair Mac (配對 Mac) on the iPhone, check the pairing code, click or tap Confirm (確認) on both, then finish with Done (完成). See [05 Pairing](05-pairing.md) |
| The keyboard shows Not paired (尚未配對) | The status line is red and says not paired | Pair by following [05 Pairing](05-pairing.md) |
| Password entry blocked (密碼不能輸入) shows in an ordinary text field | The Mac cursor is clearly in an ordinary text field | Another app has secure input turned on. Turn off Secure Keyboard Entry in Terminal, close any browser tab or other app that is stuck on a password field, then click a text field on the Mac |
| It shows Mac has no input field, not entered (Mac 沒有輸入欄位，未輸入) | A red message appears after you type | Click the text field you want to type in on the Mac, then type again |
| It shows Mac not authorized for Accessibility (Mac 未授權輔助使用) | The status line is red | Allow Accessibility on the Mac, see [04 Install the Mac Receiver](04-install-mac-receiver.md) |
| It shows The draft may already be typed, check first (草稿可能已輸入，請先核對) or Check the draft (請核對草稿) | It appears after the connection drops while a draft is being sent | Look at the text on the computer first, delete the part of the draft that is already there, then tap Send (傳送). See "The draft bar" in [06 Using the keyboard](06-using-the-keyboard.md) |
| The candidate bar keeps showing Chinese input is unavailable for now. Switch to handwriting in the app (中文輸入暫時無法使用，請到 App 改用手寫) or The Quick code table could not be loaded (速成字碼表無法載入) | The Chinese page offers no candidates | Hide the keyboard and bring it up again. If it still appears, choose Handwriting (手寫) in Chinese input and handwriting (中文輸入與手寫) in the app, and report it to the developer |
| It shows N keys not confirmed as delivered (N 個按鍵未確認是否送達), where N is a number | It appears after the connection drops | Check the text on the Mac. Add anything that is missing and delete anything that was typed twice |
| The trackpad shows Mac has not allowed trackpad control (Mac 未允許觸控板控制) | Gray text in the middle of the trackpad page | Select Allow trackpad control (允許觸控板控制) in the menu bar panel |
| The Trackpad (觸控板) key is gray | The Trackpad (觸控板) key at the top cannot be tapped | The keyboard is not connected to the Mac yet, or is not paired. Fix the problem shown in the status line first |
| The corner of the trackpad keeps showing Bluetooth (藍牙) | The top right corner is not Wi-Fi. The cursor still moves, it just is not going over Wi-Fi | Check in this order: 1. The iPhone and the computer must be on the same Wi-Fi network. A guest network, or a router with client isolation turned on, does not work; 2. In the app, open Settings (設定) > Trackpad (觸控板) and check that Send cursor over Wi-Fi (經 Wi-Fi 傳送游標) is on; 3. The iPhone must allow Local Network. Go to Settings > Privacy & Security > Local Network and turn on Remote Keyboard; 4. The Mac must allow Local Network. Go to System Settings > Privacy & Security > Local Network and turn on Remote Keyboard Receiver; 5. Turn off any VPN on the iPhone or the computer, then open the trackpad again |
| On Linux the trackpad shows Wi-Fi but the cursor stutters | Bluetooth feels smoother | Wi-Fi power saving on the Linux computer makes the network card pick up packets only about every 0.1 s. Run `iw dev` in a terminal to find the wireless interface name (for example `wlp4s0`), then run `sudo iw dev wlp4s0 set power_save off`. This setting is reset after a restart or after Wi-Fi reconnects. To turn it off for good, run `printf '[connection]\nwifi.powersave = 2\n' \| sudo tee /etc/NetworkManager/conf.d/rk-wifi-powersave-off.conf`, then `sudo systemctl restart NetworkManager` |

Back to the manual: [Manual home](README.md)
