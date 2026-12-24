/// What the candidate row says while the engine of a keyed Chinese method is unavailable. The keys still type, like
/// those of the English page, so without this the page looks like it works.
public enum ChineseEngineNotice {
    public static let keyedUnavailableText = "中文輸入暫時無法使用，請到 App 改用手寫"
    public static let quickUnavailableText = "速成字碼表無法載入"

    /// The notice for the page shown, or nil when there is nothing to say: only on the Chinese page, and only while the
    /// method in use is the keyed one that failed to load.
    public static func text(page: KeyboardPage, method: ChineseInputMethodID?, failed: ChineseInputMethodID?) -> String? {
        guard page == .chinese, let method, method.isKeyed, method == failed else { return nil }
        return method == .quick ? quickUnavailableText : keyedUnavailableText
    }
}
