import SwiftUI

/// The guided tour over the window: dims everything but the highlighted parts and shows the step's bubble.
struct TourOverlay: View {
    let run: TourRun
    let anchors: [String: Anchor<CGRect>]
    let proxy: GeometryProxy
    let language: AppLanguage
    var onNext: () -> Void
    var onBack: () -> Void
    var onSkip: () -> Void

    @State private var bubbleSize = CGSize(width: 340, height: 170)

    private static let margin: CGFloat = 16
    private static let gap: CGFloat = 14

    private var bounds: CGRect { CGRect(origin: .zero, size: proxy.size) }

    /// The highlighted area: every anchor of the step that is on screen, together.
    private var target: CGRect? {
        guard let step = run.step, step.placement == .anchored else { return nil }
        let rects = step.anchors.compactMap { anchors[$0].map { proxy[$0] } }
            .map { $0.intersection(bounds) }
            .filter { !$0.isNull && $0.width > 4 && $0.height > 4 }
        guard let first = rects.first else { return nil }
        return rects.dropFirst().reduce(first) { $0.union($1) }.insetBy(dx: -6, dy: -6)
    }

    var body: some View {
        if let tour = run.tour, let step = run.step {
            let target = target
            ZStack(alignment: .topLeading) {
                dimming(cutout: target)
                if let target {
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .strokeBorder(Color.accentColor, lineWidth: 2)
                        .frame(width: target.width, height: target.height)
                        .offset(x: target.minX, y: target.minY)
                        .allowsHitTesting(false)
                }
                if step.placement == .center || (step.placement == .anchored && target == nil) {
                    TourCard(tour: tour, run: run, language: language, isLarge: step.placement == .center, onNext: onNext, onBack: onBack, onSkip: onSkip)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                } else {
                    let origin = bubbleOrigin(for: target, toolbar: step.placement == .toolbar)
                    VStack(alignment: .trailing, spacing: 6) {
                        if step.placement == .toolbar { toolbarHint }
                        TourCard(tour: tour, run: run, language: language, isLarge: false, onNext: onNext, onBack: onBack, onSkip: onSkip)
                            .onGeometryChange(for: CGSize.self, of: { $0.size }) { bubbleSize = $0 }
                    }
                    .offset(x: origin.x, y: origin.y)
                }
            }
            .frame(width: proxy.size.width, height: proxy.size.height, alignment: .topLeading)
            .animation(.easeInOut(duration: 0.25), value: run)
            .transition(.opacity)
        }
    }

    /// The dark layer, with a hole over the highlighted area.
    private func dimming(cutout: CGRect?) -> some View {
        Path { path in
            path.addRect(bounds)
            if let cutout {
                path.addRoundedRect(in: cutout, cornerSize: CGSize(width: 10, height: 10), style: .continuous)
            }
        }
        .fill(Color.black.opacity(cutout == nil ? 0.38 : 0.45), style: FillStyle(eoFill: true))
        .contentShape(Rectangle())
        .onTapGesture {}
    }

    private var toolbarHint: some View {
        Label(language.tourToolbarHint, systemImage: "arrow.up.right")
            .font(.caption.weight(.semibold))
            .foregroundStyle(.white)
            .padding(.horizontal, 10)
            .padding(.vertical, 4)
            .background(Color.accentColor, in: Capsule())
    }

    /// Beside the highlighted area where the bubble fits (right / left for tall parts, below / above for wide ones).
    private func bubbleOrigin(for target: CGRect?, toolbar: Bool) -> CGPoint {
        let size = bubbleSize
        let m = Self.margin
        if toolbar || target == nil {
            return CGPoint(x: bounds.maxX - size.width - m, y: m)
        }
        guard let t = target else { return .zero }
        let clampX = { (x: CGFloat) in min(max(x, m), bounds.maxX - size.width - m) }
        let clampY = { (y: CGFloat) in min(max(y, m), bounds.maxY - size.height - m) }
        let right = CGPoint(x: t.maxX + Self.gap, y: clampY(t.midY - size.height / 2))
        let left = CGPoint(x: t.minX - Self.gap - size.width, y: clampY(t.midY - size.height / 2))
        let below = CGPoint(x: clampX(t.midX - size.width / 2), y: t.maxY + Self.gap)
        let above = CGPoint(x: clampX(t.midX - size.width / 2), y: t.minY - Self.gap - size.height)
        let order = t.width > t.height * 1.5 ? [below, above, right, left] : [right, left, below, above]
        let fits = { (p: CGPoint) in
            p.x >= m && p.y >= m && p.x + size.width <= bounds.maxX - m && p.y + size.height <= bounds.maxY - m
        }
        if let spot = order.first(where: fits) { return spot }
        return CGPoint(x: clampX(t.maxX - size.width - m), y: clampY(t.maxY - size.height - m))
    }
}

/// The step's text with its controls: a large card for the welcome / finish steps, a bubble otherwise.
private struct TourCard: View {
    let tour: Tour
    let run: TourRun
    let language: AppLanguage
    let isLarge: Bool
    var onNext: () -> Void
    var onBack: () -> Void
    var onSkip: () -> Void

    private var step: TourStep { tour.steps[run.index] }
    private var isFirst: Bool { run.index == 0 }
    private var isLast: Bool { run.index == tour.steps.count - 1 }

    var body: some View {
        VStack(alignment: isLarge ? .center : .leading, spacing: isLarge ? 14 : 10) {
            if isLarge { largeHeader } else { header }
            Text(language.tourStepText(tour, step))
                .font(isLarge ? .body : .callout)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(isLarge ? .center : .leading)
                .fixedSize(horizontal: false, vertical: true)
            if isLarge { dots }
            controls
        }
        .padding(isLarge ? 26 : 16)
        .frame(width: isLarge ? 440 : 340)
        .background(Color(nsColor: .windowBackgroundColor), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(Color.primary.opacity(0.12)))
        .shadow(color: .black.opacity(0.3), radius: 20, y: 8)
    }

    private var header: some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            if let symbol = step.symbol { Image(systemName: symbol).foregroundStyle(Color.accentColor) }
            Text(language.tourStepTitle(tour, step)).font(.headline)
            Spacer(minLength: 8)
            Text(language.tourStep(run.index + 1, of: tour.steps.count))
                .font(.caption.monospacedDigit())
                .foregroundStyle(.secondary)
        }
    }

    private var largeHeader: some View {
        VStack(spacing: 10) {
            Image(systemName: step.symbol ?? "sparkles")
                .font(.system(size: 30, weight: .semibold))
                .foregroundStyle(.white)
                .frame(width: 62, height: 62)
                .background(Color.accentColor.gradient, in: Circle())
            Text(language.tourStepTitle(tour, step)).font(.title2.bold()).multilineTextAlignment(.center)
        }
    }

    /// The tour's progress as dots.
    private var dots: some View {
        HStack(spacing: 5) {
            ForEach(tour.steps.indices, id: \.self) { index in
                Circle()
                    .fill(index == run.index ? Color.accentColor : Color.secondary.opacity(0.3))
                    .frame(width: 6, height: 6)
            }
        }
    }

    private var controls: some View {
        HStack(spacing: 8) {
            if !isLast {
                Button(language.tourSkip, action: onSkip)
                    .buttonStyle(.link)
                    .font(.callout)
                    .keyboardShortcut(.cancelAction)
            }
            Spacer(minLength: 8)
            if !isFirst {
                SecondaryButton(language.tourBack, action: onBack)
            }
            ConfirmButton(
                isLast ? language.tourDone : isFirst && isLarge ? language.tourStart : language.tourNext,
                systemImage: isLast ? "checkmark" : "arrow.right",
                action: onNext
            )
                .keyboardShortcut(.defaultAction)
        }
    }
}
