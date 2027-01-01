# 關於 KeyKey iOS 版本的權利來源、已知問題及免責說明

發文者：KeyKey iOS 非官方分支及 Remote Keyboard 維護者（GitHub：AnsonHui6040）

日期：2027 年 1 月 1 日

致：使用者、再發佈者及相關權利人

**主旨：** 公布 KeyKey iOS 非官方分支及 Remote Keyboard「KeyKey 智慧粵語」所用程式和資料的來源、維護者所作的改動及原因、可能涉及侵權的事項、已知的技術問題，以及維護者的處理方法，供各方查核。

## 一、背景及適用範圍

1. KeyKey 是 Keith Li 開發的中文輸入法，以 MIT 授權公開。維護者以其 macOS 版 [KeyKeyMac v1.1.3](https://github.com/keithligh/KeyKeyMac/tree/v1.1.3) 為基礎，修改少量程式，使引擎可在 iPhone 執行。
2. 本文件適用於兩項發佈：（甲）[KeyKey iOS 非官方分支](https://github.com/AnsonHui6040/KeyKey-iOS-unofficial/tree/ios)（下稱「分支」）；（乙）Remote Keyboard v0.3.0 起提供的「KeyKey 智慧粵語」（下稱「App」）。
3. 本文件所列是維護者比對公開資料的結果，不是對任何人侵權的指控，也不是法律結論。

## 二、維護者所作的改動及原因

KeyKeyMac 原版只供 macOS 使用，不能直接在 iPhone 執行。維護者以獨立分支發佈改動，不代表原作者，亦沒有把改動提交到原專案。除下列各項外，引擎的打字規則、候選字排序和學習方法均沿用原版。

**適用範圍：** 本部分所列的改動只為 Remote Keyboard 而設，亦只在 Remote Keyboard 使用和測試，不適用於 KeyKey 原版或其他產品。維護者沒有測試其他用途，亦不提供支援；其他人如自行採用，須自行驗證並承擔風險。本段只說明改動的用途，不限制原授權條款（包括 MIT 及 LGPL-3.0）已給予任何人的權利。

### 分支與原版的分別

| 編號 | 改動 | 原因 |
|---|---|---|
| 1 | `EngineRust/src/lib.rs` 改兩行，使原本只供 macOS 的系統接口同時用於 iOS | 引擎所需的系統功能在 iOS 同樣提供，改動後才可為 iPhone 編譯 |
| 2 | `EngineRust/src/bin/cooker.rs` 改一行，把一個無固定次序的資料表改為有次序 | 原版每次重建詞庫，都有少量漢語拼音的分數或次序不同，令結果難以核對 |
| 3 | 新增 iOS 說明、本文件、補充授權聲明，以及 LGPL-3.0 和 GPL-3.0 條文；在 README 頂部加上「非官方分支」提示 | 說明來源和改動，避免被誤認為原版，並補足授權所需的聲明 |

分支的詞庫檔 `Databases/KeyKeyLexicon.klm`、其餘程式及原有授權文件均沒有改動。

### App 的額外改動

App 使用上表第 1 及第 2 項的程式改動，並另作以下處理：

| 編號 | 改動 | 原因 |
|---|---|---|
| 1 | 詞庫由鎖定版本的原始資料重新建立，並與原版逐項比對 | 確認詞庫可由公開資料重現。結果有 17 個漢語拼音索引的分數或次序與原版不同；除第 2 項外，其他內容相同 |
| 2 | 詞庫不收錄五筆畫字碼 | 授權標示與推斷來源不符，見第三部分事項 1 |
| 3 | 暫時只開放「智慧粵語」，其餘 11 種輸入法不提供 | 其餘輸入法未完成驗收；五筆畫亦須先以授權清楚的資料重建 |
| 4 | 為引擎的 C 接口加入 35 項自動測試 | 原有測試沒有執行 App 所依賴的接口 |
| 5 | 學習紀錄只存放在 iPhone 內，不納入裝置備份，並可在設定清除 | 紀錄會反映使用者的用字習慣，須減少外流並由使用者控制 |
| 6 | 在 App 的授權頁加入 KeyKey、各資料來源及 Yahoo 的聲明 | 履行署名要求，並標明 App 並非 KeyKey 官方版本 |

## 三、可能涉及侵權的事項

香港的版權無須註冊，世界各地作者的作品均可受保護。《版權條例》（第 528 章）第 4 條保護因選擇或編排而構成智力創作的資料彙編，包括表格；第 17 條訂明文學作品的版權一般維持至作者死亡後 50 年。因此，資料可在網上下載、來源年代較早或未見註冊紀錄，都不足以證明可以自由使用。個別字的讀音、筆順等事實，以及輸入方法本身，一般不是版權保護的對象；整理成檔案的字表和詞表則可能受保護。

| 編號 | 事項 | 關注程度 | 處理 |
|---|---|---|---|
| 1 | 五筆畫字碼的授權標示與推斷來源不符 | 高 | App 的詞庫不收錄；分支另附原授權及署名 |
| 2 | 粵語詞表的授權標示未能反映全部來源 | 中 | 保留，並按 CC BY 4.0 補上署名 |
| 3 | 程式註解引用 Yahoo! KeyKey 原始碼 | 中 | 補附 Yahoo 的 BSD 授權聲明 |
| 4 | 「KeyKey」名稱可能涉及商標或來源混淆 | 未能評定 | 標明非官方；未查商標註冊紀錄 |
| 5 | 倉頡、速成及注音碼表的個別授權未有寫明 | 中 | 保留，附上 OpenVanilla 的聲明並公開說明 |
| 6 | 其他須署名的資料在再發佈時遺漏聲明 | 低 | 隨發佈附上完整的第三方聲明 |
| 7 | 輸入方法可能涉及專利 | 未能評定 | 只作網上初步搜尋，未發現有效的香港專利 |

### 事項 1：五筆畫字碼（stroke.txt）

- **現行標示：** KeyKeyMac 取自 [yuetyam/jyutping](https://github.com/yuetyam/jyutping)，標示為 CC0（放棄權利）。
- **比對結果：** 檔案共 74,513 個字，字碼全部見於 [rime-stroke](https://github.com/rime/rime-stroke) 2023 年 6 月 9 日起的版本，與 2023 年 6 月 9 日的版本比較，74,459 個字的整組字碼完全相同；2023 年 1 月 30 日的版本則只包含 71,334 個字的字碼。據此推斷，資料很可能取自 rime-stroke，而該專案採用 LGPL-3.0，並非 CC0。
- **須一併指出：** KeyKeyMac 的聲明已把 rime-stroke 列為不採用的來源。維護者沒有證據顯示 KeyKeyMac 作者知悉上述情況。
- **處理：** App 所附詞庫不收錄這份字碼。分支保留原版詞庫檔和提交歷史，當中仍含這份字碼，所以分支須附上 LGPL-3.0 條文及 rime-stroke 的作者署名。日後如重新提供五筆畫，會考慮直接採用 [CNS11643 全字庫開放資料](https://data.gov.tw/dataset/5961)重建。

### 事項 2：粵語詞表（jyutping.txt）

- **現行標示：** 同樣取自 yuetyam/jyutping，標示為 CC0。
- **比對結果：** 與 [rime-cantonese](https://github.com/rime/rime-cantonese) 比較，33,523 項單字讀音有 99.0% 相同。152,181 項多字詞之中，與 KeyKeyMac 鎖定的版本（2026 年 8 月 13 日）相同的有 51.3%，與 2026 年 12 月 27 日的版本相同的有 71.8%。yuetyam/jyutping 的說明亦鳴謝 Rime Cantonese。rime-cantonese 採用 CC BY 4.0，容許使用、改作和商業用途，但必須署名。
- **未能確定：** 其餘多字詞的來源，以及相同部分是否全部取自 rime-cantonese。單憑內容相同，不能證明誰取用誰的資料。
- **處理：** 保留詞表，註明 Rime Cantonese（CanCLID 及貢獻者）、授權條款及曾作修改。

### 事項 3：參照 Yahoo! KeyKey 原始碼

- **現行標示：** KeyKeyMac 說明自己是「clean-room」（不參照原有程式碼的獨立重寫），並在聲明中寫明不含 BSD-3-Clause 程式碼。
- **比對結果：** 引擎的程式註解有 30 處引用 Yahoo! KeyKey 1.1.2528 的檔名和行號；抽查其中 5 處，均與 [Yahoo 公開的原始碼](https://github.com/YahooArchive/KeyKey)吻合。這顯示編寫時曾參照該原始碼，但不等於複製了程式碼；維護者沒有逐行比對兩套程式。
- **處理：** 為審慎起見，補附 Yahoo 的版權聲明及 BSD 授權條文。

### 事項 4：名稱及商標

MIT 授權沒有提及使用「KeyKey」名稱的權利，而 Yahoo 亦曾以相同名稱發佈輸入法。維護者未查核香港或其他地區的商標註冊紀錄。分支及 App 會標明「非官方」，名稱只用來說明引擎來源。

### 事項 5：倉頡、速成及注音碼表

- **現行標示：** KeyKeyMac 取自 [OpenVanilla](https://github.com/openvanilla/OpenVanilla) 的六份碼表，一律標示為 MIT。
- **比對結果：** OpenVanilla 的授權文件說明，碼表的授權須參閱各個檔案。六份之中只有 bpmf-ext.cin 寫明屬公有領域，其餘五份（cj、cj-ext、simplex-ext、bpmf、punctuations）沒有寫明授權。部分檔頭註明由 b6s、yylin 整理，並參考 opendesktop.org.tw 及 CNS11643 的資料。
- **與 Yahoo 版本的關係：** 速成三代 705 個字碼的首選字與 Yahoo 版本全部相同；倉頡三代 57,942 個共有字碼中，55,803 個（96%）相同。這可能由於兩者沿用相近的公開碼表，屬推論，未經證實。
- **處理：** 暫時保留，附上 OpenVanilla 的版權聲明，並公開上述疑點。

### 事項 6：其他第三方資料

詞庫合併了多份公開資料，部分授權要求再發佈者保留署名和條款。如只複製詞庫而不附聲明，便可能違反授權條款。完整清單見第六部分及隨附的 THIRD_PARTY_NOTICES.md。

### 事項 7：專利

香港標準專利的有效期最長為 20 年，與版權年期不同。網上初步搜尋找到兩項較接近的專利：香港的 [HK1039427B](https://patents.google.com/patent/HK1039427B/en)（以九鍵輸入筆畫，2012 年失效），以及中國內地的 [CN102445996B](https://patents.google.com/patent/CN102445996B/en)（廣東話拼音輸入法，2026 年終止，不是香港專利）。維護者沒有查閱香港專利註冊處的完整紀錄，不能排除其他專利。

## 四、已知的技術及品質問題

以下以 KeyKeyMac v1.1.3 為準。除另有說明外，數字由維護者量度。KeyKeyMac 已於 2026 年 12 月 31 日發佈 v1.1.4，該版本未經維護者測試。

| 編號 | 問題 | 查證結果 | 處理或現況 |
|---|---|---|---|
| 1 | 公開紀錄時間短 | 首次公開為 2026 年 12 月 15 日；至 12 月 31 日有 94 次提交，標題含「fix」的有 22 次。作者受訪時表示開發借助 AI，並以用戶回饋作測試。 | 鎖定單一版本，不自動更新 |
| 2 | 原有測試未涵蓋全部程式 | 114 項原有測試全部通過，執行到約 80.5% 的非測試程式；供其他程式呼叫的 C 接口共 848 行，未有測試執行。 | App 為所用接口另加測試 |
| 3 | 重建詞庫的結果不固定 | 每次重建有 17 至 23 個漢語拼音索引的分數或次序不同。 | 已修正；修正後重建結果一致 |
| 4 | 重複的程式段落 | 八個主要檔案約有 6% 屬重複段落（連續 8 行或以上相同），另有 9 個未被呼叫的函式。 | 不影響已測試的功能；沒有改動 |
| 5 | 重複的碼表資料 | 速成五代的 119,574 組對應，全部可由倉頡五代推算；速成三代為 94.6%。 | 候選字次序不同，故保留 |
| 6 | 詞庫殘留 | 841,145 筆字詞中沒有同音重複；注音資料有 3 筆空白或無法顯示的字。 | 影響極小；沒有改動 |
| 7 | 詞庫未經全面校對 | 167,026 個粵語多字詞中，49,942 個（30%）可在另一份獨立詞庫找到；其餘未逐一核對，不代表有錯。 | 使用時請自行留意讀音和用字 |
| 8 | iPhone 測試範圍有限 | 「智慧粵語」的打字和學習已在一部 iPhone 試用；未量度記憶體用量和反應時間。其餘 11 種輸入法未完成驗收。 | App 暫時只提供「智慧粵語」 |

## 五、維護者採取的措施

1. 標明分支及 App 均非 KeyKey 官方版本，並鎖定所用的 KeyKeyMac 版本。
2. 隨附 KeyKeyMac 的 MIT 授權、第三方聲明、Yahoo 的 BSD 聲明及 Rime Cantonese 的署名。
3. App 的詞庫不收錄五筆畫字碼；分支因保留原版檔案，另附相應的 LGPL-3.0 條文及署名。
4. 收到權利人的具體通知後，會核實有關內容，並視乎結果更正、補充聲明或移除。

## 六、版權持有人、作者及授權

下表按各專案自行公布的資料整理；如有出入，以原專案的授權文件為準。

| 作品或資料 | 作者或版權持有人 | 授權 |
|---|---|---|
| [KeyKeyMac](https://github.com/keithligh/KeyKeyMac)、[KeyKeyWin](https://github.com/keithligh/KeyKeyWin)，包括新耶魯及鬆馳耶魯碼表 | Keith Li 及 KeyKeyWin Contributors | MIT；新耶魯碼表含 CC BY 4.0 資料 |
| [Yahoo! KeyKey](https://github.com/YahooArchive/KeyKey)（程式註解參照） | Yahoo! Inc. | BSD 3-Clause |
| [Rime Cantonese](https://github.com/rime/rime-cantonese) | CanCLID 及 Rime Cantonese 貢獻者 | CC BY 4.0 |
| [yuetyam/jyutping](https://github.com/yuetyam/jyutping) | yuetyam 及所用資料的原作者 | 標示為 CC0；見事項 1 及 2 |
| [rime-stroke](https://github.com/rime/rime-stroke)（推斷來源，只限分支） | 四季的風、雪齋、Kunki Chou、宋天；附碼表由孫海峰、徐孟羅、唐捺之、謝振斌整理；主碼表源自 CNS11643 全字庫 | LGPL-3.0 |
| [OpenVanilla](https://github.com/openvanilla/OpenVanilla) 碼表 | The OpenVanilla Project；b6s、yylin 及 opendesktop.org.tw 等整理者 | 標示為 MIT；見事項 5 |
| [Cangjie5](https://github.com/Jackchows/Cangjie5) | 朱邦復（發明）、倉頡之友·馬來西亞（修訂）、倉頡五代補完計劃（修訂） | MIT |
| [McBopomofo](https://github.com/openvanilla/McBopomofo) | Mengjuei Hsieh 等 | MIT |
| [ChiaKey-Lexicon](https://github.com/chiakich/ChiaKey-Lexicon)（OpenFormosa Common Voice 25） | chiakich；OpenFormosa Common Voice 貢獻者 | CC BY 4.0；資料集為 CC0 |
| [OpenCC](https://github.com/BYVoid/OpenCC) | Carbo Kuo（BYVoid）及貢獻者 | Apache-2.0 |
| [HKCanCor](https://github.com/fcbond/hkcancor) | Kang Kwong Luke、Wong May Lai-yin、Francis Bond 及貢獻者 | CC BY 4.0 |
| [粵語及繁體中文平行語料（CTCPC）](https://github.com/raptorkwok/cantonese-traditional-chinese-parallel-corpus) | raptorkwok | 標示為 CC0；查閱時原專案頁面無法開啟，未能核實 |
| [CanCLID/expressions](https://github.com/CanCLID/expressions) | CanCLID | CC0 |
| [WHATWG Big5／HKSCS 索引](https://encoding.spec.whatwg.org/index-big5.txt) | WHATWG | CC0 |
| [Unihan 16.0.0](https://www.unicode.org/Public/16.0.0/ucd/) | Unicode, Inc. | Unicode License v3 |

## 七、免責聲明

1. **非官方版本。** 分支及 App 由維護者獨立製作。KeyKeyMac 作者、Yahoo 及上表所列的任何人士或機構均沒有參與、認可或保證。所有名稱及商標屬其各自的持有人。
2. **不構成法律意見。** 本文件以維護者查閱的公開資料為限，未經律師審核。再發佈者應自行查核授權，並在需要時徵詢法律意見。
3. **不改變任何授權。** 本文件不授予、不擴大亦不取代任何授權。各項程式和資料以原授權條款為準；本聲明亦不能代替該等條款所要求的署名、條文或其他責任。
4. **按現狀提供。** 在適用法律容許的範圍內，程式和資料按「現狀」提供，不就準確性、完整性、適用性或不侵權作任何明示或默示的保證。
5. **不影響法定權利。** 本聲明不排除或限制法律不容許排除或限制的責任。

## 八、查證方法及限制

1. 授權及來源資料於 2026 年 12 月 31 日至 2027 年 1 月 1 日查閱。字表及詞表以程式逐項比對；整理過程使用了 AI 輔助。
2. 維護者沒有就本文件聯絡上述作者或權利人，沒有審閱 KeyKeyMac 的全部程式，亦沒有查閱香港的商標及專利註冊紀錄。
3. 主要參考資料：
   - 香港知識產權署：[甚麼是版權](https://www.ipd.gov.hk/tc/copyright/what-is-copyright/index.html)
   - 《版權條例》（第 528 章）：[WIPO Lex 英文文本](https://www.wipo.int/wipolex/en/text/500786)（2007 年版本；現行條文以香港政府公布為準）
   - 社區法網：[專利](https://www.clic.org.hk/en/topics/intellectualProperty/patents)
   - KeyKeyMac 作者訪談：[unwire.hk，2026 年 12 月 30 日](https://unwire.hk/2026/12/30/ai-revive-keykey-rust-new-yale-cantonese-input-method/ai)

## 九、更正及權利通知

如發現資料有誤，或認為內容涉及你的權利，請在 [GitHub Issues](https://github.com/AnsonHui6040/Mac-keyboard/issues) 提出，並列明作品、權利依據、涉及的檔案，以及希望的處理方法。Issues 屬公開頁面，請勿填寫私人資料。

## English summary

This notice covers the unofficial iOS fork of KeyKeyMac and the "KeyKey Smart Cantonese" input method in Remote Keyboard. Neither is an official KeyKey release, and no author or rights holder listed above has endorsed them.

**Changes and reasons.** These changes were made for Remote Keyboard only, and have been used and tested only there. Other uses are untested and unsupported. This describes their scope and does not limit any right granted by the original licences. The fork changes three lines: two let the engine build for iOS, and one makes lexicon rebuilds give the same result every time. It also adds notices and licence texts. Remote Keyboard uses the same code changes, rebuilds the lexicon from the pinned sources, leaves out the five-stroke table because of its unclear licence, offers only Smart Cantonese until the other methods are checked, tests the C interface, and keeps learning records on the iPhone, out of backups, with an option to clear them.

Our comparison of public files suggests that the five-stroke table, labelled CC0 upstream, was most likely derived from rime-stroke (LGPL-3.0). Remote Keyboard leaves that table out. The fork keeps the original lexicon and history, so it must carry the LGPL-3.0 text and the rime-stroke credits. More than half of the multi-character entries in the Cantonese word list, and 99% of its single-character readings, match Rime Cantonese (CC BY 4.0), which is credited. Five of the six OpenVanilla tables state no licence of their own, although they are labelled MIT. Code comments cite Yahoo! KeyKey source lines, so Yahoo's BSD notice is included as a precaution. Trademark and patent registers were not searched.

These are findings from comparison, not claims that anyone has infringed. This notice is not legal advice, grants no rights and does not replace any licence. To report an error or a rights concern, please open a [GitHub issue](https://github.com/AnsonHui6040/Mac-keyboard/issues).
