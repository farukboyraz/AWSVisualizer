import SwiftUI

/// A diff popup's file list and diff: the list beside the diff, or (like the left menu's "Opens on hover") a strip that opens over it.
struct DiffFileListContainer<FileList: View, Diff: View>: View {
    let mode: SidebarMode
    let fileListHidden: Bool
    let fileCount: Int?
    let initialWidth: CGFloat
    let minWidth: CGFloat
    let maxWidth: CGFloat
    private let fileList: FileList
    private let diff: Diff

    @State private var isOpen = false
    @State private var hoverTask: Task<Void, Never>?

    private let stripWidth: CGFloat = 34

    init(mode: SidebarMode, fileListHidden: Bool, fileCount: Int?, initialWidth: CGFloat, minWidth: CGFloat, maxWidth: CGFloat,
         @ViewBuilder fileList: () -> FileList, @ViewBuilder diff: () -> Diff) {
        self.mode = mode
        self.fileListHidden = fileListHidden
        self.fileCount = fileCount
        self.initialWidth = initialWidth
        self.minWidth = minWidth
        self.maxWidth = maxWidth
        self.fileList = fileList()
        self.diff = diff()
    }

    var body: some View {
        if mode == .hover {
            ZStack(alignment: .topLeading) {
                diff
                    .padding(.leading, stripWidth)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                hoverPanel
            }
            .onChange(of: mode) { isOpen = false }
        } else {
            ResizableSplitView(initialWidth: initialWidth, minWidth: minWidth, maxWidth: maxWidth, leftHidden: fileListHidden) {
                fileList
            } right: {
                diff
            }
        }
    }

    /// Collapsed to the strip until the mouse is on it, then open over the diff (with a shadow), like the left menu.
    private var hoverPanel: some View {
        ZStack(alignment: .topLeading) {
            fileList
                .frame(width: initialWidth)
                .frame(maxHeight: .infinity)
                .opacity(isOpen ? 1 : 0)
                .allowsHitTesting(isOpen)
            strip
                .opacity(isOpen ? 0 : 1)
                .allowsHitTesting(!isOpen)
        }
        .frame(width: isOpen ? initialWidth : stripWidth, alignment: .leading)
        .frame(maxHeight: .infinity)
        .clipped()
        .background(Color(nsColor: .windowBackgroundColor))
        .overlay(alignment: .trailing) { Divider() }
        .shadow(color: .black.opacity(isOpen ? 0.22 : 0), radius: 12, x: 4)
        .contentShape(Rectangle())
        .onHover { inside in
            hoverTask?.cancel()
            hoverTask = Task { @MainActor in
                if inside { try? await Task.sleep(nanoseconds: 120_000_000) }
                guard !Task.isCancelled, isOpen != inside else { return }
                withAnimation(.easeInOut(duration: 0.18)) { isOpen = inside }
            }
        }
    }

    private var strip: some View {
        VStack(spacing: 6) {
            Image(systemName: "sidebar.left")
                .foregroundStyle(.secondary)
            if let fileCount {
                Text("\(fileCount)")
                    .font(.caption2.monospacedDigit())
                    .foregroundStyle(.secondary)
            }
            Spacer()
        }
        .padding(.top, 12)
        .frame(width: stripWidth)
        .frame(maxHeight: .infinity)
        .help("Files")
    }
}
