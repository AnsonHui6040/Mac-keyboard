#if DEBUG
import RemoteKeyboardCore
import SwiftUI
import UIKit

/// Debug only. Launch the app with `-rkPreview <state>` to see the keyboard views at their real height with fake
/// state, pinned to the bottom of the screen: `local`, `remoteInstant`, `remoteDraft`, `notReady` (connected, the Mac has no input field: one top row, no draft), `blocked` (a password field: 密碼不能輸入), `symbols`, `caps`,
/// `symbolsEnglish2`, `symbolsChinese1`, `symbolsChinese2`, `symbolsChinese3` (symbols layers; `symbols` is English layer 1),
/// `handwriting` (Remote mode, Chinese page with sample ink and nine candidates 禾 乐 木 夭 米 未 朱 末 林),
/// `handwritingLocal` (the same in Local mode, where the top area is two rows), `handwritingEmpty` (nothing written
/// yet), `handwritingNoModel` (the model is missing), `quick` (T12b: Chinese page with the Quick radical keys, nothing typed),
/// `quickComposing` (the code 日月 and its candidates), `engineNotice` (the Pinyin page with the engine unavailable: the
/// notice in the candidate row), `engineNoticeQuick` (the same for Quick, with its own text),
/// `dictationProbe` (T13 checklist panel over the English letter rows),
/// `trackpad` (the touchpad page, ready), `trackpadDenied` (the same with the Mac not allowing it), `remoteTrackpadKey`
/// (the English page with the 觸控板 key usable), `connected` (green 已連接, 觸控板 usable), `disconnected` (red 未連接,
/// 觸控板 grey), `unpaired` (尚未配對), `statusNote` (a two-line note in the status cell), `handwritingDisconnected` (the
/// handwriting page with a disconnected link), `oneHost` (one paired host: the status cell names it, Mac over 已連接, and a tap does nothing:
/// no fill), `twoHosts` (two paired hosts: the same two lines with the soft fill, and a tap switches the host, the host name
/// 書房的 Mac over 已連接), `twoHostsLongName` (the same with a host name of exactly 32 UTF-8 bytes, cut at its end).
/// `-rkPreviewWidth 375` squeezes the keyboard to that width (centred) to check the narrowest iPhone on a wider
/// simulator. Taps do nothing.
struct KeyboardPreviewView: View {
    let stateName: String
    /// 0 means the full screen width.
    let width: CGFloat

    var body: some View {
        KeyboardPreviewRepresentable(stateName: stateName, width: width)
            .ignoresSafeArea()
    }
}

private struct KeyboardPreviewRepresentable: UIViewRepresentable {
    let stateName: String
    let width: CGFloat

    func makeUIView(context: Context) -> UIView {
        let container = UIView()
        container.backgroundColor = .systemBackground

        let backdrop = UIView()
        backdrop.backgroundColor = .systemGray5
        let root = KeyboardRootView()
        let preview = Self.preview(named: stateName)
        root.apply(preview.state)
        root.setShift(preview.shift)
        switch stateName {
        case "symbolsEnglish2", "symbolsChinese2": root.showSymbolLayer(1)
        case "symbolsChinese3": root.showSymbolLayer(2)
        default: break
        }
        if stateName == "handwriting" || stateName == "handwritingLocal" { root.showSampleInk() }

        for view in [backdrop, root] {
            view.translatesAutoresizingMaskIntoConstraints = false
            container.addSubview(view)
        }
        var constraints = [
            root.bottomAnchor.constraint(equalTo: container.bottomAnchor),
            root.centerXAnchor.constraint(equalTo: container.centerXAnchor),
            root.heightAnchor.constraint(equalToConstant: root.preferredHeight),
            backdrop.leadingAnchor.constraint(equalTo: root.leadingAnchor),
            backdrop.trailingAnchor.constraint(equalTo: root.trailingAnchor),
            backdrop.topAnchor.constraint(equalTo: root.topAnchor),
            backdrop.bottomAnchor.constraint(equalTo: root.bottomAnchor)
        ]
        constraints.append(
            width > 0
                ? root.widthAnchor.constraint(equalToConstant: width)
                : root.widthAnchor.constraint(equalTo: container.widthAnchor))
        NSLayoutConstraint.activate(constraints)
        return container
    }

    func updateUIView(_ uiView: UIView, context: Context) {}

    /// Mixed Chinese and English, exactly `IdentityName.maxBytes` (32) UTF-8 bytes: the longest name a host can have.
    private static let longHostName = "我的辦公室電腦 Windows 11"

    private static let sampleCandidates = ["禾", "乐", "木", "夭", "米", "未", "朱", "末", "林"]

    private static func preview(named name: String) -> (state: KeyboardViewState, shift: ShiftState.Mode) {
        func make(
            mode: KeyboardMode = .remote, transmit: TransmitMode = .instant, page: KeyboardPage = .english,
            ready: Bool = true, draft: DraftBuffer = DraftBuffer(),
            status: StatusLine.Display? = StatusLine.Display(text: StatusLine.connectedText, tone: .connected),
            detail: String = "Mac → TextEdit", link: String = "connected", trackpad: Bool = true, candidates: [String] = [], message: String? = nil,
            method: ChineseInputMethodID = .handwriting, composing: String = "", notice: String? = nil
        ) -> KeyboardViewState {
            let layout = method.layoutID.flatMap { BundledLayouts.load($0, bundle: .main) }
            return KeyboardViewState(
                mode: mode, transmit: transmit, page: page,
                top: TopAreaState(mode: mode, transmit: transmit, ready: ready, draftEmpty: draft.isEmpty, hasNote: false,
                    showsCandidates: page == .chinese && method.isKeyed),
                draft: draft, status: status, statusDetail: detail, linkName: link,
                showsGlobe: true, chineseAvailable: true, candidates: candidates, chineseMethod: method, chineseLayout: layout,
                composing: composing, handwritingMessage: message, chineseNotice: notice, hapticsEnabled: false,
                soundEnabled: false, trackpadAvailable: trackpad)
        }
        func draft(_ text: String, cursorBack: Int = 0) -> DraftBuffer {
            var buffer = DraftBuffer()
            _ = buffer.insert(text)
            for _ in 0..<cursorBack { buffer.moveLeft() }
            return buffer
        }
        switch name {
        case "local":
            return (make(mode: .local, status: nil, detail: "BLE: idle", link: "idle", trackpad: false), .off)
        case "remoteDraft":
            return (make(transmit: .draft, draft: draft("香港你好", cursorBack: 2)), .off)
        case "notReady":
            return (make(ready: false, detail: "Mac → Finder（無輸入欄位）"), .off)
        case "blocked":
            return (make(
                ready: false, status: StatusLine.Display(text: StatusLine.inputBlockedText, tone: .problem),
                detail: "Mac → Safari（密碼欄，不能輸入）"), .off)
        case "symbols", "symbolsEnglish2":
            return (make(page: .symbols(origin: .english)), .off)
        case "symbolsChinese1", "symbolsChinese2", "symbolsChinese3":
            return (make(page: .symbols(origin: .chinese)), .off)
        case "handwriting":
            return (make(page: .chinese, candidates: Self.sampleCandidates), .off)
        case "handwritingLocal":
            return (
                make(
                    mode: .local, page: .chinese, status: nil, detail: "BLE: idle", link: "idle", trackpad: false,
                    candidates: Self.sampleCandidates),
                .off)
        case "handwritingDisconnected":
            return (
                make(
                    page: .chinese, status: StatusLine.Display(text: StatusLine.disconnectedText, tone: .problem),
                    link: "advertising", trackpad: false, candidates: Self.sampleCandidates),
                .off)
        case "handwritingEmpty":
            return (make(page: .chinese), .off)
        case "handwritingNoModel":
            return (make(page: .chinese, message: "請先在 App 下載手寫模型"), .off)
        case "quick":
            return (make(page: .chinese, method: .quick), .off)
        case "quickComposing":
            return (
                make(
                    page: .chinese, candidates: ["明", "盟", "萌", "盼", "朋", "胡", "朗", "有", "肌"], method: .quick,
                    composing: "日月"),
                .off)
        case "engineNotice", "engineNoticeQuick":
            let method: ChineseInputMethodID = name == "engineNotice" ? .pinyin : .quick
            return (
                make(
                    page: .chinese, method: method,
                    notice: ChineseEngineNotice.text(page: .chinese, method: method, failed: method)),
                .off)
        case "dictationProbe":
            var state = make()
            state.dictationProbeLines = [
                "① 麥克風  請目視確認下方有麥克風",
                "② 寫入欄位  是 12",
                "③ 鍵盤收到變化  did 12  will 12  隱 0  基準 1",
                "④ 差分  退 2 字 13  過大 1  截斷 1  換檔 1  略過 1",
                "⑤ Mac  送 12 回 12 稿 3"
            ]
            return (state, .off)
        case "trackpad":
            var state = make()
            state.trackpad = TrackpadPageState(message: nil)
            return (state, .off)
        case "trackpadDenied":
            var state = make()
            state.trackpad = TrackpadPageState(message: StatusLine.pointerDeniedText)
            return (state, .off)
        case "remoteTrackpadKey", "connected":
            return (make(), .off)
        case "disconnected":
            return (
                make(
                    status: StatusLine.Display(text: StatusLine.disconnectedText, tone: .problem), link: "advertising",
                    trackpad: false),
                .off)
        case "unpaired":
            return (
                make(
                    status: StatusLine.Display(text: StatusLine.notPairedShortText, tone: .problem), link: "advertising",
                    trackpad: false),
                .off)
        case "statusNote":
            return (make(status: StatusLine.Display(text: StatusLine.unconfirmedText(2), tone: .problem)), .off)
        case "oneHost":
            return (
                make(
                    status: StatusLine.Display(
                        text: StatusLine.connectedText, tone: .connected, title: "Mac", switchesHost: false)),
                .off)
        case "twoHosts":
            return (
                make(
                    status: StatusLine.Display(
                        text: StatusLine.connectedText, tone: .connected, title: "書房的 Mac", switchesHost: true)),
                .off)
        case "twoHostsLongName":
            return (
                make(
                    status: StatusLine.Display(text: StatusLine.connectedText, tone: .connected, title: longHostName, switchesHost: true),
                    detail: "電腦（無密碼欄保護）"),
                .off)
        case "caps":
            return (make(), .capsLock)
        default:
            return (make(), .off)
        }
    }
}
#endif
