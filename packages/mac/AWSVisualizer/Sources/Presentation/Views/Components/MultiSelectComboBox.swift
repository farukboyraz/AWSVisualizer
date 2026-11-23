import SwiftUI
import AppKit

/// One choice of a `MultiSelectComboBox`.
struct MultiSelectOption: Identifiable, Hashable {
    let id: String
    var title: String
    var icon: String?

    init(_ id: String, title: String? = nil, icon: String? = nil) {
        self.id = id
        self.title = title ?? id
        self.icon = icon
    }
}

/// A combo box that picks several values: the field shows what's chosen without opening it.
struct MultiSelectComboBox: View {
    enum Summary: Equatable {
        case tokens(abbreviateTo: Int)
        case count(maxTokens: Int)
    }

    let options: [MultiSelectOption]
    @Binding var selection: Set<String>
    var summary: Summary = .count(maxTokens: 0)
    var emptyTitle: String
    var allowsCustomValues = false
    var normalize: (String) -> String = { $0.trimmingCharacters(in: .whitespaces) }
    var width: CGFloat? = nil
    var help: String? = nil

    @Environment(AppState.self) private var appState
    @State private var isOpen = false

    private var language: AppLanguage { appState.language }

    /// The listed options, plus chosen values that were typed in.
    private var allOptions: [MultiSelectOption] {
        let known = Set(options.map(\.id))
        let custom = selection.subtracting(known).sorted().map { MultiSelectOption($0) }
        return custom + options
    }

    var body: some View {
        let chosen = allOptions.filter { selection.contains($0.id) }
        HStack(spacing: 4) {
            field(chosen)
                .frame(maxWidth: .infinity, alignment: .leading)
                .clipped()
            Image(systemName: "chevron.down")
                .font(.system(size: 9, weight: .bold))
                .foregroundStyle(.secondary)
        }
        .padding(.leading, 5)
        .padding(.trailing, 7)
        .frame(width: width, height: 24)
        .background(Color(nsColor: .controlBackgroundColor), in: RoundedRectangle(cornerRadius: 6, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 6, style: .continuous).strokeBorder(isOpen ? Color.accentColor : Color.primary.opacity(0.18)))
        .contentShape(Rectangle())
        .onTapGesture { isOpen.toggle() }
        .modifier(OptionalHelp(text: help))
        .instantPopover(isPresented: $isOpen) {
            MultiSelectList(
                options: allOptions,
                selection: $selection,
                allowsCustomValues: allowsCustomValues,
                normalize: normalize,
                language: language
            )
        }
    }

    // MARK: Field

    private enum FieldMode: Equatable {
        case tokens(cutTo: Int?)
        case count
    }

    private static let font = NSFont.systemFont(ofSize: 10)
    /// A token's padding, ✕ and the gap to the next one.
    private static let tokenChrome: CGFloat = 6 + 3 + 3 + 11 + 3

    private static func textWidth(_ text: String) -> CGFloat {
        ceil((text as NSString).size(withAttributes: [.font: font]).width) + 1
    }

    /// Full tokens, cut tokens or the count.
    private func mode(for chosen: [MultiSelectOption]) -> FieldMode {
        let available = (width ?? .infinity) - 5 - 7 - 4 - 9
        func fits(_ letters: Int?) -> Bool {
            var total: CGFloat = 0
            for option in chosen {
                let title = letters.map { String(option.title.prefix($0)) } ?? option.title
                total += Self.textWidth(title) + Self.tokenChrome
            }
            return total <= available
        }
        switch summary {
        case .tokens(let letters):
            if fits(nil) { return .tokens(cutTo: nil) }
            return fits(letters) ? .tokens(cutTo: letters) : .count
        case .count(let maxTokens):
            return chosen.count <= maxTokens && fits(nil) ? .tokens(cutTo: nil) : .count
        }
    }

    @ViewBuilder private func field(_ chosen: [MultiSelectOption]) -> some View {
        if chosen.isEmpty {
            Text(emptyTitle).font(.caption).foregroundStyle(.secondary).lineLimit(1)
        } else {
            switch mode(for: chosen) {
            case .tokens(let letters):
                HStack(spacing: 3) {
                    ForEach(chosen) { option in
                        token(letters.map { String(option.title.prefix($0)) } ?? option.title, help: option.title, remove: language.msRemove(option.title)) {
                            selection.remove(option.id)
                        }
                    }
                }
                .fixedSize()
            case .count:
                token(language.msSelected(chosen.count), weight: .medium, remove: language.msClear) { selection.removeAll() }
                    .fixedSize()
            }
        }
    }

    private func token(_ title: String, weight: Font.Weight = .regular, help: String? = nil, remove: String, action: @escaping () -> Void) -> some View {
        HStack(spacing: 3) {
            Text(title).font(.caption.weight(weight)).lineLimit(1)
            Button(action: action) {
                Image(systemName: "xmark")
                    .font(.system(size: 7, weight: .bold))
                    .foregroundStyle(Color.red.opacity(0.6))
                    .frame(width: 11, height: 11)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .help(remove)
        }
        .padding(.leading, 6)
        .padding(.trailing, 3)
        .frame(height: 18)
        .background(Color.secondary.opacity(0.16), in: Capsule())
        .modifier(OptionalHelp(text: help))
    }
}

/// `.help` only when there is a text (an empty one still adds a tooltip area).
private struct OptionalHelp: ViewModifier {
    let text: String?

    func body(content: Content) -> some View {
        if let text, !text.isEmpty { content.help(text) } else { content }
    }
}

/// The popover's list: search / add field, Select all / Clear, and a row per option.
private struct MultiSelectList: View {
    let options: [MultiSelectOption]
    @Binding var selection: Set<String>
    let allowsCustomValues: Bool
    let normalize: (String) -> String
    let language: AppLanguage

    @State private var search = ""
    @State private var hovered: String?
    @FocusState private var isSearchFocused: Bool

    private static let rowHeight: CGFloat = 24
    private static let maxListHeight: CGFloat = 288

    private var shown: [MultiSelectOption] {
        let text = search.trimmingCharacters(in: .whitespaces)
        guard !text.isEmpty else { return options }
        return options.filter { $0.title.localizedCaseInsensitiveContains(text) }
    }

    /// What Return would add: typed, not empty, not chosen already.
    private var customValue: String? {
        guard allowsCustomValues else { return nil }
        let value = normalize(search)
        return value.isEmpty || selection.contains(value) ? nil : value
    }

    var body: some View {
        let shown = shown
        VStack(alignment: .leading, spacing: 8) {
            if allowsCustomValues || options.count > 7 {
                TextField(allowsCustomValues ? language.msSearchOrAdd : language.msSearch, text: $search)
                    .textFieldStyle(.roundedBorder)
                    .focused($isSearchFocused)
                    .onSubmit {
                        if let customValue {
                            selection.insert(customValue)
                            search = ""
                        }
                    }
                if let customValue {
                    Text(language.msAddHint(customValue)).font(.caption).foregroundStyle(.secondary)
                }
            }
            HStack {
                Button(language.msSelectAll) { selection.formUnion(shown.map(\.id)) }
                Button(language.msClear) { selection.subtract(shown.map(\.id)) }
                Spacer()
                Text(language.msSelected(options.filter { selection.contains($0.id) }.count)).foregroundStyle(.secondary)
            }
            .buttonStyle(.link)
            .font(.caption)
            Divider()
            if shown.isEmpty {
                Text(language.msNoMatch).font(.caption).foregroundStyle(.secondary).padding(.vertical, 6)
            } else {
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 0) {
                        ForEach(shown) { option in
                            row(option, isOn: selection.contains(option.id))
                        }
                    }
                }
                .frame(height: min(CGFloat(shown.count) * Self.rowHeight, Self.maxListHeight))
            }
        }
        .padding(12)
        .frame(width: 260)
        .onAppear { isSearchFocused = allowsCustomValues }
    }

    private func row(_ option: MultiSelectOption, isOn: Bool) -> some View {
        Button {
            if isOn { selection.remove(option.id) } else { selection.insert(option.id) }
        } label: {
            HStack(spacing: 7) {
                Image(systemName: isOn ? "checkmark.square.fill" : "square")
                    .font(.system(size: 13))
                    .foregroundStyle(isOn ? Color.accentColor : Color.secondary)
                if let icon = option.icon {
                    Image(systemName: icon).foregroundStyle(.secondary).frame(width: 16)
                }
                Text(option.title).lineLimit(1)
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 6)
            .frame(height: Self.rowHeight)
            .background(hovered == option.id ? Color.accentColor.opacity(0.14) : Color.clear, in: RoundedRectangle(cornerRadius: 5, style: .continuous))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { inside in
            if inside { hovered = option.id } else if hovered == option.id { hovered = nil }
        }
    }
}
