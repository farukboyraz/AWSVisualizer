import SwiftUI

/// Where each named screen part is, for the guided tour's spotlight.
struct TourAnchorKey: PreferenceKey {
    static let defaultValue: [String: Anchor<CGRect>] = [:]

    static func reduce(value: inout [String: Anchor<CGRect>], nextValue: () -> [String: Anchor<CGRect>]) {
        value.merge(nextValue()) { _, new in new }
    }
}

extension View {
    /// Names this view for the guided tour (keeps the names of the parts inside it).
    func tourAnchor(_ id: String) -> some View {
        transformAnchorPreference(key: TourAnchorKey.self, value: .bounds) { anchors, bounds in
            anchors[id] = bounds
        }
    }
}
