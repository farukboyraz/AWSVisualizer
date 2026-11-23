import SwiftUI

/// "123 matches ⓘ" for the Items bottom bars: just the count on the bar, with the details.
struct ResultCountLabel: View {
    let count: Int
    var singular = "match"
    var plural = "matches"
    let detail: String

    var body: some View {
        HStack(spacing: 4) {
            Text("\(count) \(count == 1 ? singular : plural)")
                .foregroundStyle(.secondary)
            Image(systemName: "info.circle")
                .foregroundStyle(.tertiary)
        }
        .font(.caption)
        .monospacedDigit()
        .fixedSize()
        .contentShape(Rectangle())
        .help(detail)
    }
}
