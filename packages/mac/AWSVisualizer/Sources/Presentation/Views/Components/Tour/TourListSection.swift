import SwiftUI

/// The account menu's "Tours" part: every tour, to play again.
struct TourListSection: View {
    let language: AppLanguage
    var onStart: (String) -> Void

    @State private var hovered: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 6) {
                Image(systemName: "questionmark.circle.fill").foregroundStyle(Color.accentColor)
                Text(language.tourTours).font(.headline)
            }
            Text(language.tourToursHint).font(.caption).foregroundStyle(.secondary)
            VStack(spacing: 2) {
                ForEach(TourCatalog.all) { tour in
                    Button { onStart(tour.id) } label: {
                        HStack(spacing: 8) {
                            Image(systemName: tour.service == nil ? "map" : "play.circle")
                                .foregroundStyle(.secondary)
                                .frame(width: 18)
                            Text(language.tourTitle(tour))
                            Spacer()
                            Image(systemName: "chevron.right").font(.caption2.weight(.bold)).foregroundStyle(.tertiary)
                        }
                        .padding(.horizontal, 6)
                        .frame(height: 26)
                        .background(Color.accentColor.opacity(hovered == tour.id ? 0.12 : 0), in: RoundedRectangle(cornerRadius: 6, style: .continuous))
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .onHover { inside in
                        if inside { hovered = tour.id } else if hovered == tour.id { hovered = nil }
                    }
                }
            }
        }
    }
}
