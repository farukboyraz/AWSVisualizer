import SwiftUI

/// The tab bar's close button: grey, and on hover red with a white ✕ (also on multi-select tokens).
struct TabCloseButton: View {
    var size: CGFloat = 14
    var cornerRadius: CGFloat = 7
    var iconSize: CGFloat = 7
    let help: String
    let action: () -> Void

    @State private var isHovering = false

    private var shape: RoundedRectangle {
        RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
    }

    var body: some View {
        Button(action: action) {
            Image(systemName: "xmark")
                .font(.system(size: iconSize, weight: .bold))
                .foregroundStyle(isHovering ? Color.white : Color.secondary)
                .frame(width: size, height: size)
                .background(shape.fill(isHovering ? Color.red : Color.secondary.opacity(0.2)))
                .contentShape(shape)
        }
        .buttonStyle(.plain)
        .help(help)
        .onHover { isHovering = $0 }
        .animation(.easeOut(duration: 0.12), value: isHovering)
    }
}
