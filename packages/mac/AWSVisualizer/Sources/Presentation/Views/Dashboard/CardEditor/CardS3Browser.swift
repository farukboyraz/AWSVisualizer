import SwiftUI

/// A small S3 browser under a card's folder / file field (`s3.paths`, `s3.folders`): the path as clickable crumbs.
struct CardS3Browser: View {
    let bucket: String
    let options: [CardOption]
    let isLoading: Bool
    @Binding var value: String
    let language: AppLanguage
    /// Off only for snapshots (ImageRenderer doesn't draw scroll views).
    var scrolls = true

    @State private var hovered: String?

    /// The folder on screen: the value when it is a folder, else the folder of the chosen file.
    private var folder: String {
        if value.isEmpty || value.hasSuffix("/") { return value }
        guard let slash = value.lastIndex(of: "/") else { return "" }
        return String(value[...slash])
    }

    /// The current folder's entries (while the next folder loads, the old list isn't shown under the new path).
    private var entries: [CardOption] {
        options.filter { $0.label != ".." && $0.value.hasPrefix(folder) && $0.value != folder }
    }

    private func name(_ option: CardOption) -> String {
        var rest = option.value.hasPrefix(folder) ? String(option.value.dropFirst(folder.count)) : option.value
        if rest.hasSuffix("/") { rest.removeLast() }
        return rest.isEmpty ? option.value : rest
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            crumbs
            Divider()
            list
                .frame(height: 210)
        }
        .background(Color(nsColor: .textBackgroundColor), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 8, style: .continuous).strokeBorder(Color.primary.opacity(0.14)))
        Text(language.cardBrowserHint).font(.caption).foregroundStyle(.secondary)
    }

    // MARK: Path

    private var crumbs: some View {
        let parts = folder.split(separator: "/").map(String.init)
        let path = HStack(spacing: 3) {
                crumb(bucket, icon: "archivebox", path: "")
                ForEach(Array(parts.enumerated()), id: \.offset) { index, part in
                    Image(systemName: "chevron.right").font(.system(size: 8, weight: .bold)).foregroundStyle(.tertiary)
                    crumb(part, icon: nil, path: parts[...index].joined(separator: "/") + "/")
                }
            if isLoading { ProgressView().controlSize(.mini).padding(.leading, 4) }
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 6)
        return Group {
            if scrolls { ScrollView(.horizontal, showsIndicators: false) { path } } else { path.frame(maxWidth: .infinity, alignment: .leading) }
        }
    }

    private func crumb(_ title: String, icon: String?, path: String) -> some View {
        Button { value = path } label: {
            HStack(spacing: 4) {
                if let icon { Image(systemName: icon).foregroundStyle(.secondary) } else { FileIcon(name: title, isFolder: true) }
                Text(title).lineLimit(1)
            }
            .font(.caption.weight(path == folder ? .semibold : .regular))
            .padding(.horizontal, 5)
            .padding(.vertical, 2)
            .background(path == folder ? Color.accentColor.opacity(0.12) : Color.clear, in: RoundedRectangle(cornerRadius: 5))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    // MARK: Folder contents

    @ViewBuilder private var list: some View {
        if entries.isEmpty && !folder.isEmpty && !isLoading {
            VStack(spacing: 0) {
                upRow
                Text(language.cardFolderEmpty).font(.callout).foregroundStyle(.secondary).frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        } else if entries.isEmpty && isLoading {
            ProgressView().frame(maxWidth: .infinity, maxHeight: .infinity)
        } else if scrolls {
            ScrollView { rows }
        } else {
            rows.frame(maxHeight: .infinity, alignment: .top)
        }
    }

    private var rows: some View {
        LazyVStack(alignment: .leading, spacing: 0) {
            if !folder.isEmpty { upRow }
            ForEach(entries) { option in
                row(option)
            }
        }
        .padding(4)
    }

    private var upRow: some View {
        let parent: String = {
            var trimmed = folder
            if trimmed.hasSuffix("/") { trimmed.removeLast() }
            guard let slash = trimmed.lastIndex(of: "/") else { return "" }
            return String(trimmed[...slash])
        }()
        return rowShell(id: "..", isSelected: false, action: { value = parent }) {
            Image(systemName: "arrow.turn.left.up").foregroundStyle(.secondary).frame(width: 16)
            Text("..").font(.callout)
            Spacer()
        }
    }

    private func row(_ option: CardOption) -> some View {
        let isFolder = option.value.hasSuffix("/")
        return rowShell(id: option.value, isSelected: !isFolder && option.value == value, action: { value = option.value }) {
            FileIcon(name: name(option), isFolder: isFolder)
            Text(name(option)).font(.callout).lineLimit(1).truncationMode(.middle)
            Spacer(minLength: 8)
            if isFolder {
                Image(systemName: "chevron.right").font(.system(size: 9, weight: .bold)).foregroundStyle(.tertiary)
            } else if let detail = option.detail {
                Text(detail).font(.caption.monospacedDigit()).foregroundStyle(.secondary)
            }
        }
    }

    private func rowShell<Content: View>(id: String, isSelected: Bool, action: @escaping () -> Void, @ViewBuilder content: () -> Content) -> some View {
        Button(action: action) {
            HStack(spacing: 7) { content() }
                .padding(.horizontal, 6)
                .frame(height: 24)
                .background(
                    isSelected ? Color.accentColor.opacity(0.2) : Color.accentColor.opacity(hovered == id ? 0.1 : 0),
                    in: RoundedRectangle(cornerRadius: 5, style: .continuous)
                )
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { inside in
            if inside { hovered = id } else if hovered == id { hovered = nil }
        }
    }
}
