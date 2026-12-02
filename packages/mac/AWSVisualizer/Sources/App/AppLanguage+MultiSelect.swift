import Foundation

/// Text of `MultiSelectComboBox`.
extension AppLanguage {
    private func m(_ en: String, _ tr: String) -> String { self == .tr ? tr : en }

    func msSelected(_ n: Int) -> String { m("Selected (\(n))", "Seçili (\(n))") }
    func msRemove(_ title: String) -> String { m("Remove \(title)", "\(title) kaldır") }
    var msClear: String { m("Clear", "Temizle") }
    var msSelectAll: String { m("Select all", "Tümünü seç") }
    var msSearch: String { m("Search", "Ara") }
    var msSearchOrAdd: String { m("Search, or type and press Return to add", "Ara ya da yazıp Return ile ekle") }
    func msAddHint(_ value: String) -> String { m("Return adds \"\(value)\"", "Return \"\(value)\" ekler") }
    var msNoMatch: String { m("No match", "Eşleşen yok") }
    var msMiddleClickHint: String { m("Middle-click to remove", "Kaldırmak için orta tuşla tıklayın") }
}
