import SwiftUI

/// A circular, dark-red "X" button meant for the top corner of a sheet or popover.
struct ConfirmingCloseButton: View {
    var requiresConfirmation: Bool = true
    var confirmationTitle: String = ""
    var confirmationMessage: String = ""
    var confirmButtonTitle: String = ""
    var cancelButtonTitle: String = ""
    var action: () -> Void

    @State private var showConfirmation = false

    var body: some View {
        Button {
            if requiresConfirmation {
                showConfirmation = true
            } else {
                action()
            }
        } label: {
            Image(systemName: "xmark")
                .font(.system(size: 11, weight: .bold))
                .foregroundStyle(.white)
                .frame(width: 24, height: 24)
                .background(Color(red: 0.72, green: 0.09, blue: 0.09), in: Circle())
        }
        .buttonStyle(.plain)
        .confirmationDialog(confirmationTitle, isPresented: $showConfirmation, titleVisibility: .visible) {
            Button(confirmButtonTitle, role: .destructive) { action() }
            Button(cancelButtonTitle, role: .cancel) {}
        } message: {
            Text(confirmationMessage)
        }
    }
}
