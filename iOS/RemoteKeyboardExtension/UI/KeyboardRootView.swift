import RemoteKeyboardCore
import UIKit

/// Everything the keyboard view needs to draw itself. The controller builds one from its state; the host app's
/// debug preview builds one from fake values. The views never see the peripheral or the text proxy.
struct KeyboardViewState: Equatable {
    var mode: KeyboardMode
    var transmit: TransmitMode
    var page: KeyboardPage
    var top: TopAreaState
    var draft: DraftBuffer
    /// What the status label shows and its tone; nil shows nothing (Local mode without a note).
    var status: StatusLine.Display?
    /// The old long status line (app name, latency, note). Debug builds expose it as the accessibility label of
    /// `rk.status`, so the UI tests keep reading it; Release shows `status` only.
    var statusDetail: String
    /// The BLE link state name, exposed as the accessibility value of `rk.status`.
    var linkName: String
    var showsGlobe: Bool
    var chineseAvailable: Bool
    /// Handwriting candidates for the candidate row; empty outside the Chinese page.
    var candidates: [String] = []
    /// The Chinese method behind the Chinese page (handwriting draws the writing area, the keyed methods their keys).
    var chineseMethod: ChineseInputMethodID = .handwriting
    /// The key layout of a keyed method's Chinese page; nil until it is loaded (or for handwriting).
    var chineseLayout: KeyboardLayout?
    /// Keyed methods: the input code as the method shows it, drawn before the candidates.
    var composing: String = ""
    /// Keyed methods: a one-shot Shift is waiting; the input method's state, so the key follows it.
    var quickShift: Bool = false
    /// Shown over the writing area instead of letting the user write (the model is missing or still importing).
    var handwritingMessage: String?
    /// Keyed methods: shown in the candidate row instead of candidates while the engine is unavailable.
    var chineseNotice: String?
    /// Light haptic on every key at touch down. True only when the keyboard has Full Access; the preview passes false.
    var hapticsEnabled: Bool
    /// System key click on every key at touch down. Follows the user's switch only; Full Access is not needed.
    var soundEnabled: Bool
    /// Click level 0…2 (`KeyFeedbackSettings.soundVolume`) and whether the keyboard plays the click itself (Full Access).
    var soundVolume: Double = KeyFeedbackSettings.defaultSoundVolume
    var customSound = false
    /// Tap strength 0…1.
    var hapticIntensity: Double = KeyFeedbackSettings.defaultHapticIntensity
    /// Remote mode with a connected link: the 觸控板 key is usable. The key itself is always shown.
    var trackpadAvailable = false
    /// The touchpad page; nil shows the keyboard.
    var trackpad: TrackpadPageState?
    #if DEBUG
    /// T13 dictation probe checklist (five lines, one item each), drawn over the English page's letter rows; nil when
    /// the probe is off.
    var dictationProbeLines: [String]?
    /// TP1: the measurement page of the probe panel; nil shows the checklist.
    var measurePanel: MeasurePanelState?
    #endif
}

extension UIColor {
    /// The fill of the root view, the pages and the bottom row, which is not drawn. A keyboard extension is shown in a
    /// remote view, and a pixel that is fully transparent may not receive a touch at all: the touch passes through and
    /// `hitTest` never runs, so the gaps between keys stayed dead although `KeyboardRootView.hitTest` redirects them
    /// (D20 on device, 2026-10-31). A fill of almost no opacity (about 2.5/255) counts as a surface and is not visible.
    static let keyboardTouchSurface = UIColor(white: 0, alpha: 0.01)
}

/// The whole keyboard: top area, key rows and bottom row. It reports every key as a `KeyAction`.
final class KeyboardRootView: UIView {
    /// Returns whether the key was taken; a refused key (full draft) does not use up a one-shot Shift.
    var onAction: ((KeyAction) -> Bool)?
    /// Handwriting: a stroke started, a stroke ended (all strokes and the canvas size), a candidate was tapped,
    /// 重寫 was tapped.
    var onStrokeBegan: (() -> Void)?
    var onStrokesEnded: (([[InkPoint]], CGSize) -> Void)?
    var onSelectCandidate: ((Int) -> Void)?
    var onClearInk: (() -> Void)?
    /// Keyed methods: a code key or Shift was pressed.
    var onIMEInput: ((IMEInput) -> Void)?
    /// The 觸控板 or 鍵盤 key of the status row was tapped.
    var onTrackpadToggle: (() -> Void)? {
        get { topArea.onTrackpadToggle }
        set { topArea.onTrackpadToggle = newValue }
    }
    /// The touchpad page; the controller connects its touches and tick.
    let trackpadPage = TrackpadPageView()
    #if DEBUG
    var onDebugLongReturn: (() -> Void)? {
        get { bottomRow.onDebugLongReturn }
        set { bottomRow.onDebugLongReturn = newValue }
    }
    var onDebugBurst: (() -> Void)? {
        get { bottomRow.onDebugBurst }
        set { bottomRow.onDebugBurst = newValue }
    }
    var onDebugLongSpace: (() -> Void)? {
        get { bottomRow.onDebugLongSpace }
        set { bottomRow.onDebugLongSpace = newValue }
    }
    /// T13: a 2-second press on the status label turns the dictation probe on or off.
    var onDebugLongStatus: (() -> Void)? {
        get { topArea.onDebugLongStatus }
        set { topArea.onDebugLongStatus = newValue }
    }
    /// TP1: a button of the measurement page.
    var onMeasureCommand: ((MeasureCommand) -> Void)? {
        get { dictationPanel.onMeasureCommand }
        set { dictationPanel.onMeasureCommand = newValue }
    }
    #endif

    /// The controller adds the system input-mode-list target to this button.
    var globeButton: UIButton { bottomRow.globeKey }
    /// The height the controller should give the keyboard for the state last applied.
    private(set) var preferredHeight = CGFloat(KeyboardMetrics.height(visibleTopRows: 1))

    private let topArea = TopAreaView()
    private let english = EnglishPageView()
    private let symbols = SymbolPageView()
    private var symbolsOrigin: SymbolOrigin?
    private let handwriting = HandwritingPageView()
    private let ime = LayoutPageView()
    /// The input code last drawn; a press that clears it must not turn into a held delete of the text behind it.
    private var imeComposing = ""
    private let bottomRow = BottomRowView()
    #if DEBUG
    private let dictationPanel = DictationProbePanel()
    #endif
    private var shift = ShiftState()
    private var topRows = 1
    private var showsHandwriting = false
    private var showsTrackpad = false
    /// Key rows of the shown layout beyond the usual three (a four-row Zhuyin page makes the keyboard taller).
    private var extraKeyRows = 0

    override init(frame: CGRect) {
        super.init(frame: frame)
        backgroundColor = .keyboardTouchSurface
        for view in [topArea, english, symbols, handwriting, ime, bottomRow, trackpadPage] { addSubview(view) }
        trackpadPage.isHidden = true
        #if DEBUG
        dictationPanel.isHidden = true
        addSubview(dictationPanel)
        #endif

        topArea.onAction = { [weak self] in _ = self?.onAction?($0) }
        bottomRow.onAction = { [weak self] in _ = self?.onAction?($0) }
        english.onLetter = { [weak self] text in self?.typeLetter(text) }
        english.onShift = { [weak self] in self?.tapShift() }
        english.onBackspace = { [weak self] in _ = self?.onAction?(.backspace) }
        symbols.onSymbol = { [weak self] text in _ = self?.onAction?(.character(text)) }
        symbols.onBackspace = { [weak self] in _ = self?.onAction?(.backspace) }
        topArea.onSelectCandidate = { [weak self] in self?.onSelectCandidate?($0) }
        handwriting.onStrokeBegan = { [weak self] in self?.onStrokeBegan?() }
        handwriting.onStrokesEnded = { [weak self] strokes, size in self?.onStrokesEnded?(strokes, size) }
        handwriting.onSelectCandidate = { [weak self] in self?.onSelectCandidate?($0) }
        handwriting.onBackspace = { [weak self] in _ = self?.onAction?(.backspace) }
        bottomRow.onClear = { [weak self] in self?.onClearInk?() }
        ime.onCode = { [weak self] code in self?.onIMEInput?(.key(code)) }
        ime.onShift = { [weak self] in self?.onIMEInput?(.shift) }
        ime.onBackspace = { [weak self] in _ = self?.onAction?(.backspace) }
        ime.backspaceAllowsRepeat = { [weak self] in self?.imeComposing.isEmpty ?? true }
        handwriting.isHidden = true
        ime.isHidden = true
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }

    func apply(_ state: KeyboardViewState) {
        KeyFeedback.isEnabled = state.hapticsEnabled
        KeyFeedback.soundEnabled = state.soundEnabled
        KeyFeedback.customSound = state.customSound
        KeyFeedback.soundVolume = state.soundVolume
        KeyFeedback.hapticIntensity = state.hapticIntensity
        KeyFeedback.prepare()
        topArea.apply(state)
        bottomRow.setGlobeVisible(state.showsGlobe)
        bottomRow.setChineseAvailable(state.chineseAvailable)
        bottomRow.setPage(state.page)
        let isSymbols: Bool, isChinese: Bool
        switch state.page {
        case .symbols: (isSymbols, isChinese) = (true, false)
        case .chinese: (isSymbols, isChinese) = (false, true)
        case .english: (isSymbols, isChinese) = (false, false)
        }
        if case .symbols(let origin) = state.page {
            // Every entry to the symbols page, and a change of origin, starts from the first layer.
            if symbolsOrigin != origin { symbols.enter(origin: origin) }
            symbolsOrigin = origin
        } else {
            symbolsOrigin = nil
        }
        // The touchpad page takes the whole key area; the pages and the bottom row are hidden under it.
        let onPad = state.trackpad != nil
        let isHandwriting = isChinese && state.chineseMethod == .handwriting && !onPad
        let isKeyed = isChinese && state.chineseMethod.isKeyed
        // A keyed method's page needs its layout; without one (not loaded) the page is not shown.
        let layout = isKeyed ? state.chineseLayout : nil
        if let layout { ime.apply(layout) }
        let showsIME = layout != nil && !onPad
        // A keyed method whose layout is missing shows the English keys instead of an empty page.
        let englishFallback = isKeyed && layout == nil
        english.isHidden = isSymbols || (isChinese && !englishFallback) || onPad
        symbols.isHidden = !isSymbols || onPad
        handwriting.isHidden = !isHandwriting
        ime.isHidden = !showsIME
        bottomRow.isHidden = onPad
        trackpadPage.isHidden = !onPad
        if let pad = state.trackpad { trackpadPage.apply(pad) }
        imeComposing = state.composing
        ime.setShift(isKeyed && state.quickShift)
        bottomRow.setClearVisible(isHandwriting)
        handwriting.setMessage(state.handwritingMessage)
        handwriting.setCandidates(isHandwriting ? state.candidates : [])
        #if DEBUG
        // The panel covers the three English letter rows only in Remote mode; Local mode and the Chinese and symbols
        // pages are left as they are, so the letter keys stay usable there.
        if let lines = state.dictationProbeLines, state.page == .english, state.mode == .remote, !onPad {
            dictationPanel.setLines(lines)
            dictationPanel.setMeasure(state.measurePanel)
            dictationPanel.isHidden = false
        } else {
            dictationPanel.isHidden = true
        }
        #endif
        // On the touchpad page the top area is the top row alone, and the keyboard is as tall as with two top rows.
        let rows = onPad ? 1 : state.top.visibleRowCount
        let extraRows = showsIME ? max(0, (layout?.rows.count ?? 0) - 3) : 0
        if rows != topRows || isHandwriting != showsHandwriting || onPad != showsTrackpad || extraRows != extraKeyRows {
            topRows = rows
            showsHandwriting = isHandwriting
            showsTrackpad = onPad
            extraKeyRows = extraRows
            preferredHeight = CGFloat(
                KeyboardMetrics.height(
                    visibleTopRows: onPad ? 2 : rows, handwriting: isHandwriting, extraKeyRows: extraRows))
            invalidateIntrinsicContentSize()
            setNeedsLayout()
        }
    }

    func setGlobeVisible(_ visible: Bool) {
        bottomRow.setGlobeVisible(visible)
    }

    /// Drops the handwriting ink (after a commit, 重寫, or leaving the Chinese page).
    func clearInk() {
        handwriting.clearInk()
    }

    #if DEBUG
    /// Debug preview only: draws a sample character on the writing area.
    func showSampleInk() {
        handwriting.showSampleInk()
    }
    #endif

    /// Debug preview only: shows a symbols layer without any taps.
    func showSymbolLayer(_ index: Int) {
        symbols.showLayer(index)
    }

    /// Debug preview only: shows a Shift state without any taps.
    func setShift(_ mode: ShiftState.Mode) {
        shift = ShiftState()
        switch mode {
        case .off: break
        case .once: shift.tap(at: 0)
        case .capsLock: shift.tap(at: 0); shift.tap(at: 0.1)
        }
        english.setShift(shift.mode)
    }

    override var intrinsicContentSize: CGSize {
        CGSize(width: UIView.noIntrinsicMetric, height: preferredHeight)
    }

    // MARK: Shift

    private func tapShift() {
        shift.tap(at: ProcessInfo.processInfo.systemUptime)
        english.setShift(shift.mode)
    }

    private func typeLetter(_ text: String) {
        guard onAction?(.character(text)) ?? false else { return }
        shift.characterTyped()
        english.setShift(shift.mode)
    }

    // MARK: Hit area

    /// A touch in the empty space goes to the nearest key, like the system keyboard: the whole block under the top area
    /// is split between the keys, from the bottom of the top area (so the 4 pt above row 1 belongs to row 1) to the
    /// bottom of the keyboard, and across the full width including the side inset. Only a touch that lands on the root
    /// or on a page container is redirected; a control that already took the touch (a key, the candidate row, the
    /// writing canvas, the debug panel) is left alone. Reach is one key row height (42 pt), so the edges beside the
    /// half-key-inset second row still hit its end keys. A touch in a gap is read 3 pt higher (`KeyHitResolver`).
    override func hitTest(_ point: CGPoint, with event: UIEvent?) -> UIView? {
        let hit = super.hitTest(point, with: event)
        guard let hit, isRedirectable(hit), point.y >= topAreaHeight else { return hit }
        let keys = visibleKeys()
        let rects = keys.map { key -> HitRect in
            let frame = convert(key.bounds, from: key)
            return HitRect(x: frame.minX, y: frame.minY, width: frame.width, height: frame.height)
        }
        guard let index = KeyHitResolver.nearest(
            to: HitPoint(x: point.x, y: point.y), in: rects, maxDistance: KeyHitResolver.defaultMaxDistance)
        else { return hit }
        return keys[index]
    }

    private var topAreaHeight: CGFloat {
        CGFloat(Double(topRows) * KeyboardMetrics.topRowHeight)
    }

    private func isRedirectable(_ view: UIView) -> Bool {
        view === self || view === english || view === symbols || view === ime || view === bottomRow
            // Writable: any gap on the container outside the canvas may be redirected. With a message over the area,
            // the whole area is not redirected, so tapping the message sends nothing.
            || (view === handwriting && handwriting.acceptsInk)
    }

    /// The keys a touch may be redirected to: those of the shown page and the bottom row that are visible, enabled
    /// and accept touches.
    private func visibleKeys() -> [KeyButton] {
        var result: [KeyButton] = []
        func collect(_ view: UIView) {
            for sub in view.subviews {
                if let key = sub as? KeyButton {
                    if isTouchable(key) { result.append(key) }
                } else {
                    collect(sub)
                }
            }
        }
        // The handwriting page holds no letter keys: its candidates and delete key sit over the writing area.
        for page in [english, symbols, ime, bottomRow] where isShown(page) { collect(page) }
        return result
    }

    private func isShown(_ view: UIView) -> Bool {
        var current: UIView? = view
        while let v = current {
            if v.isHidden || v.alpha <= 0 { return false }
            current = v.superview
        }
        return true
    }

    /// Only the key itself is checked; `visibleKeys` has already checked that its page is shown.
    private func isTouchable(_ key: KeyButton) -> Bool {
        !key.isHidden && key.alpha > 0 && key.isEnabled && key.isUserInteractionEnabled
    }

    // MARK: Layout

    override func layoutSubviews() {
        super.layoutSubviews()
        let side = KeyboardMetrics.keyAreaSideInset
        let width = bounds.width
        let topHeight = Double(topRows) * KeyboardMetrics.topRowHeight
        topArea.frame = CGRect(x: 0, y: 0, width: width, height: topHeight)
        let keysTop = topHeight + KeyboardMetrics.keyAreaVerticalInset
        let letterHeight = EnglishPageView.height
        let pageFrame = CGRect(x: side, y: keysTop, width: width - 2 * side, height: letterHeight)
        english.frame = pageFrame
        symbols.frame = pageFrame
        let imeExtra = Double(extraKeyRows) * (KeyboardMetrics.keyRowHeight + KeyboardMetrics.rowGap)
        ime.frame = CGRect(
            x: side, y: keysTop, width: width - 2 * side, height: letterHeight + imeExtra)
        #if DEBUG
        // A few points taller than the keys, so their shadows do not show under the panel.
        dictationPanel.frame = pageFrame.insetBy(dx: 0, dy: -3).offsetBy(dx: 0, dy: 3)
        #endif
        trackpadPage.frame = CGRect(x: 0, y: topHeight, width: width, height: max(0, bounds.height - topHeight))
        let extra = (showsHandwriting ? KeyboardMetrics.handwritingExtraHeight : 0) + imeExtra
        handwriting.frame = CGRect(
            x: side, y: keysTop, width: width - 2 * side, height: letterHeight + KeyboardMetrics.handwritingExtraHeight)
        bottomRow.frame = CGRect(
            x: side, y: keysTop + letterHeight + extra + KeyboardMetrics.rowGap,
            width: width - 2 * side, height: KeyboardMetrics.keyRowHeight)
    }
}
