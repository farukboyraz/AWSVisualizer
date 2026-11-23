import SwiftUI
import AppKit

extension View {
    /// Like `.popover(isPresented:)` below the view, but it appears at once (no fade-in).
    func instantPopover<Content: View>(isPresented: Binding<Bool>, @ViewBuilder content: @escaping () -> Content) -> some View {
        background(InstantPopoverAnchor(isPresented: isPresented, content: content))
    }
}

private struct InstantPopoverAnchor<Content: View>: NSViewRepresentable {
    @Binding var isPresented: Bool
    let content: () -> Content

    func makeCoordinator() -> Coordinator { Coordinator() }

    func makeNSView(context: Context) -> NSView { NSView() }

    func updateNSView(_ view: NSView, context: Context) {
        let coordinator = context.coordinator
        coordinator.anchor = view
        coordinator.onClose = { [$isPresented] in
            if $isPresented.wrappedValue { $isPresented.wrappedValue = false }
        }
        if isPresented {
            coordinator.show(AnyView(content()), below: view)
        } else {
            coordinator.close()
        }
    }

    static func dismantleNSView(_ view: NSView, coordinator: Coordinator) {
        coordinator.close()
    }

    @MainActor
    final class Coordinator: NSObject, NSPopoverDelegate {
        weak var anchor: NSView?
        var onClose: () -> Void = {}
        private var popover: NSPopover?
        private var host: NSHostingController<AnyView>?

        func show(_ root: AnyView, below view: NSView) {
            if let host, popover?.isShown == true {
                host.rootView = root
                return
            }
            guard view.window != nil else { return }
            let host = NSHostingController(rootView: root)
            host.sizingOptions = .preferredContentSize
            let popover = NSPopover()
            popover.contentViewController = host
            popover.behavior = .transient
            popover.animates = false
            popover.delegate = self
            self.host = host
            self.popover = popover
            popover.show(relativeTo: view.bounds, of: view, preferredEdge: .minY)
        }

        func close() {
            guard let popover, popover.isShown else { return }
            popover.close()
        }

        /// A click on the anchor itself doesn't close it here: the anchor's own tap toggles it.
        func popoverShouldClose(_ popover: NSPopover) -> Bool {
            guard let anchor, let event = NSApp.currentEvent, event.type == .leftMouseDown, event.window === anchor.window else { return true }
            return !anchor.bounds.contains(anchor.convert(event.locationInWindow, from: nil))
        }

        func popoverDidClose(_ notification: Notification) {
            popover = nil
            host = nil
            onClose()
        }
    }
}
