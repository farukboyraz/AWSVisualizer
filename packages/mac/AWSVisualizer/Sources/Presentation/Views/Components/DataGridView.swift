import SwiftUI
import AppKit

/// A single column in a `DataGridView`.
struct DataGridColumn: Identifiable {
    let id: String
    let title: String
    var minWidth: CGFloat = 120
    var maxWidth: CGFloat = 280
    var alignment: HorizontalAlignment = .leading
}

/// Reusable, per-column-resizable data grid: pinned header row.
struct DataGridView<RowValue: Identifiable, Cell: View>: View {
    let columns: [DataGridColumn]
    let rows: [RowValue]
    var actionsColumnWidth: CGFloat = 0
    var headerHeight: CGFloat = 32
    var rowIsEven: (Int) -> Bool = { $0 % 2 == 0 }
    /// When true, a column with no manual width override sizes itself to fit its longest value/header.
    var autoFitColumns: Bool = false
    @ViewBuilder var cell: (RowValue, DataGridColumn) -> Cell
    /// Trailing per-row controls (e.g. edit/clone icons).
    var rowActions: ((RowValue) -> AnyView)?
    var onDoubleTapRow: ((RowValue) -> Void)?
    var contextMenu: ((RowValue) -> AnyView)?
    /// Raw filterable text for a cell.
    var filterValue: ((RowValue, DataGridColumn) -> String?)?
    /// When set, the grid stops filtering `rows` itself and hands each applied condition list.
    var onFilterApplied: (([FilterCondition]) -> Void)?
    /// Conditions to show as already applied when the grid appears.
    var initialFilterConditions: [FilterCondition] = []
    /// Called when one of the last few rows scrolls into view.
    var onReachEnd: (() -> Void)?
    /// Adds "Search with PartiQL" to the Filter Builder.
    var onSearchWithPartiQL: (([FilterCondition]) -> Void)?
    /// More names the Filter Builder offers besides the grid's columns.
    var extraFilterColumnIDs: [String] = []

    /// The grid's columns plus the extra names, A → Z (case-insensitive).
    private var filterColumns: [DataGridColumn] {
        let known = Set(columns.map(\.id))
        let extra = extraFilterColumnIDs.filter { !known.contains($0) }.map { DataGridColumn(id: $0, title: $0) }
        return (columns + extra).sorted { $0.title.localizedStandardCompare($1.title) == .orderedAscending }
    }

    @State private var columnWidths: [String: CGFloat] = [:]
    @State private var autoFitWidths: [String: CGFloat] = [:]
    @State private var appliedFilterConditions: [FilterCondition] = []
    @State private var activeFilterColumnID: String?
    @State private var draftConditions: [FilterCondition] = []
    /// Clicked row - highlighted until another row is clicked.
    @State private var selectedRowID: RowValue.ID?

    /// The ceiling `autoFitColumns` mode is allowed to reach *per column*.
    private let autoFitMaxWidth: CGFloat = 480
    /// The ceiling double-clicking one column's edge is allowed to reach.
    private let manualFitMaxWidth: CGFloat = 900

    private var filteredRows: [RowValue] {
        guard onFilterApplied == nil, let filterValue, !appliedFilterConditions.isEmpty else { return rows }
        return rows.filter { row in
            evaluateFilterConditions(appliedFilterConditions, row: row) { row, columnID in
                let column = columns.first(where: { $0.id == columnID }) ?? DataGridColumn(id: columnID, title: columnID)
                return filterValue(row, column)
            }
        }
    }

    var body: some View {
        GeometryReader { geometry in
            ScrollView(.horizontal) {
                VStack(alignment: .leading, spacing: 0) {
                    headerRow(availableWidth: geometry.size.width)
                        .frame(height: headerHeight)
                    Divider()
                    ScrollView(.vertical) {
                        LazyVStack(alignment: .leading, spacing: 0) {
                            let visibleRows = filteredRows
                            ForEach(Array(visibleRows.enumerated()), id: \.element.id) { idx, row in
                                rowView(row, isEven: rowIsEven(idx), isSelected: row.id == selectedRowID, availableWidth: geometry.size.width)
                                    .onAppear {
                                        if idx >= visibleRows.count - 5 { onReachEnd?() }
                                    }
                            }
                        }
                    }
                    .frame(height: max(0, geometry.size.height - headerHeight - 1))
                }
            }
            .frame(width: geometry.size.width, height: geometry.size.height)
        }
        .onAppear {
            if appliedFilterConditions.isEmpty, !initialFilterConditions.isEmpty {
                appliedFilterConditions = initialFilterConditions
            }
            recomputeAutoFitWidths()
        }
        .onChange(of: autoFitColumns) { _, _ in recomputeAutoFitWidths() }
        .onChange(of: rows.map(\.id)) { _, _ in recomputeAutoFitWidths() }
    }

    /// A user-driven width (manual drag, or double-click-to-fit) is capped at `manualFitMaxWidth`.
    private func effectiveManualMaxWidth(for column: DataGridColumn) -> CGFloat {
        max(column.maxWidth, manualFitMaxWidth)
    }

    private func width(for column: DataGridColumn, availableWidth: CGFloat) -> CGFloat {
        if let stored = columnWidths[column.id] {
            return min(effectiveManualMaxWidth(for: column), max(column.minWidth, stored))
        }
        if autoFitColumns, let fitted = autoFitWidths[column.id] {
            return fitted
        }
        let usable = max(0, availableWidth - actionsColumnWidth)
        let count = max(1, columns.count)
        return min(column.maxWidth, max(column.minWidth, usable / CGFloat(count)))
    }

    /// Measures each column's longest value (plus its header title) with the exact font the cells/header actually render in.
    private func recomputeAutoFitWidths() {
        guard autoFitColumns, filterValue != nil else {
            if !autoFitWidths.isEmpty { autoFitWidths = [:] }
            return
        }
        var result: [String: CGFloat] = [:]
        for column in columns {
            result[column.id] = measuredFitWidth(for: column, ceiling: autoFitMaxWidth)
        }
        autoFitWidths = result
    }

    /// The width `column` needs to show its longest value/header in full.
    private func measuredFitWidth(for column: DataGridColumn, ceiling: CGFloat) -> CGFloat {
        guard let filterValue else { return column.minWidth }
        let headerFont = NSFont.boldSystemFont(ofSize: 12.5)
        let cellFont = NSFont.systemFont(ofSize: 12.5)
        var maxTextWidth = ceil((column.title as NSString).size(withAttributes: [.font: headerFont]).width)
        for row in rows {
            guard let text = filterValue(row, column), !text.isEmpty else { continue }
            let textWidth = ceil((text as NSString).size(withAttributes: [.font: cellFont]).width)
            maxTextWidth = max(maxTextWidth, textWidth)
        }
        let horizontalPadding: CGFloat = 16
        let headerChromeAllowance: CGFloat = 28
        let effectiveMax = max(column.maxWidth, ceiling)
        return min(effectiveMax, max(column.minWidth, maxTextWidth + horizontalPadding + headerChromeAllowance))
    }

    /// Double-clicking a column's edge fits *that* column to (essentially) its full content right now, as a manual override.
    private func autoFitSingleColumn(_ column: DataGridColumn) {
        columnWidths[column.id] = measuredFitWidth(for: column, ceiling: manualFitMaxWidth)
    }

    private func headerRow(availableWidth: CGFloat) -> some View {
        HStack(spacing: 0) {
            ForEach(columns) { column in
                headerCell(column, availableWidth: availableWidth)
            }
            if actionsColumnWidth > 0 {
                Color.clear.frame(width: actionsColumnWidth)
            }
        }
        .background(Color.secondary.opacity(0.18))
    }

    private func headerCell(_ column: DataGridColumn, availableWidth: CGFloat) -> some View {
        let w = width(for: column, availableWidth: availableWidth)
        return HStack(spacing: 0) {
            HStack(spacing: 4) {
                Text(column.title)
                    .font(.system(size: 12.5, weight: .bold))
                    .lineLimit(1)
                    .frame(maxWidth: .infinity, alignment: Alignment(horizontal: column.alignment, vertical: .center))
                if filterValue != nil {
                    filterButton(for: column)
                }
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 7)
            DataGridColumnResizeHandle(
                minWidth: column.minWidth,
                maxWidth: effectiveManualMaxWidth(for: column),
                currentWidth: w,
                onChange: { newWidth in columnWidths[column.id] = newWidth },
                onDoubleClick: { autoFitSingleColumn(column) }
            )
        }
        .frame(width: w, alignment: .leading)
        .overlay(alignment: .trailing) { columnBorder }
    }

    /// A persistent, visible line at each column's right edge.
    private var columnBorder: some View {
        Rectangle()
            .fill(Color.secondary.opacity(0.35))
            .frame(width: 1)
    }

    /// Search icon that opens the shared `ColumnFilterBuilderView` popover.
    private func filterButton(for column: DataGridColumn) -> some View {
        let isActive = appliedFilterConditions.contains { $0.columnID == column.id }
        return Button {
            openFilterPopover(for: column)
        } label: {
            Image(systemName: "magnifyingglass")
                .font(.system(size: 10, weight: .semibold))
        }
        .buttonStyle(HeaderSearchButtonStyle(isActive: isActive))
        .help("Filter \(column.title)")
        .popover(isPresented: Binding(
            get: { activeFilterColumnID == column.id },
            set: { if !$0 { activeFilterColumnID = nil } }
        )) {
            ColumnFilterBuilderView(
                columns: filterColumns,
                initialConditions: draftConditions,
                onSearch: { conditions in
                    appliedFilterConditions = conditions
                    activeFilterColumnID = nil
                    onFilterApplied?(conditions)
                },
                onDiscard: {
                    activeFilterColumnID = nil
                },
                onClearAll: {
                    activeFilterColumnID = nil
                    appliedFilterConditions = []
                    onFilterApplied?([])
                },
                onSearchWithPartiQL: onSearchWithPartiQL.map { handler in
                    { conditions in
                        activeFilterColumnID = nil
                        handler(conditions)
                    }
                }
            )
        }
    }

    /// Opens the shared filter popover for `column`.
    private func openFilterPopover(for column: DataGridColumn) {
        if appliedFilterConditions.count < FilterCondition.maxConditions {
            let newCondition = FilterCondition(
                logicalOperator: appliedFilterConditions.isEmpty ? nil : .and,
                columnID: column.id
            )
            draftConditions = appliedFilterConditions + [newCondition]
        } else {
            draftConditions = appliedFilterConditions
        }
        activeFilterColumnID = column.id
    }

    private func rowView(_ row: RowValue, isEven: Bool, isSelected: Bool, availableWidth: CGFloat) -> some View {
        HStack(spacing: 0) {
            ForEach(columns) { column in
                cell(row, column)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 7)
                    .frame(width: width(for: column, availableWidth: availableWidth), alignment: Alignment(horizontal: column.alignment, vertical: .center))
                    .overlay(alignment: .trailing) { columnBorder }
            }
            if let rowActions {
                rowActions(row)
                    .frame(width: actionsColumnWidth)
            }
        }
        .modifier(DataGridRowChrome(isEven: isEven, isSelected: isSelected))
        .contentShape(Rectangle())
        .onTapGesture(count: 2) {
            onDoubleTapRow?(row)
        }
        .simultaneousGesture(TapGesture().onEnded { selectedRowID = row.id })
        .modifier(DataGridOptionalContextMenu(row: row, builder: contextMenu))
    }
}

/// Row background: clearer zebra stripes, a hover tint, and a selected row in the accent color with a bar on its left edge.
private struct DataGridRowChrome: ViewModifier {
    let isEven: Bool
    let isSelected: Bool
    @State private var isHovered = false

    func body(content: Content) -> some View {
        content
            .background(background)
            .overlay(alignment: .leading) {
                if isSelected {
                    Rectangle().fill(Color.accentColor).frame(width: 3)
                }
            }
            .onHover { isHovered = $0 }
    }

    private var background: Color {
        if isSelected { return Color.accentColor.opacity(isHovered ? 0.30 : 0.24) }
        if isHovered { return Color.accentColor.opacity(0.11) }
        return isEven ? Color.clear : Color.secondary.opacity(0.14)
    }
}

/// Applies `.contextMenu` only when the caller actually supplied one.
private struct DataGridOptionalContextMenu<RowValue>: ViewModifier {
    let row: RowValue
    let builder: ((RowValue) -> AnyView)?

    func body(content: Content) -> some View {
        if let builder {
            content.contextMenu { builder(row) }
        } else {
            content
        }
    }
}

/// A column's own right-edge drag handle.
private struct DataGridColumnResizeHandle: View {
    let minWidth: CGFloat
    let maxWidth: CGFloat
    let currentWidth: CGFloat
    let onChange: (CGFloat) -> Void
    /// Double-clicking the handle fits this column to its content right now, regardless of the grid's `autoFitColumns` mode.
    var onDoubleClick: (() -> Void)?

    @State private var dragStartWidth: CGFloat?

    var body: some View {
        Rectangle()
            .fill(Color.clear)
            .frame(width: 6)
            .contentShape(Rectangle())
            .onHover { hovering in
                if hovering {
                    NSCursor.resizeLeftRight.push()
                } else {
                    NSCursor.pop()
                }
            }
            .gesture(
                DragGesture(minimumDistance: 1, coordinateSpace: .global)
                    .onChanged { value in
                        let base = dragStartWidth ?? currentWidth
                        if dragStartWidth == nil { dragStartWidth = currentWidth }
                        let proposed = base + value.translation.width
                        onChange(min(maxWidth, max(minWidth, proposed)))
                    }
                    .onEnded { _ in
                        dragStartWidth = nil
                    }
            )
            .simultaneousGesture(
                TapGesture(count: 2).onEnded { onDoubleClick?() }
            )
    }
}

/// The round search button on every filterable column header.
private struct HeaderSearchButtonStyle: ButtonStyle {
    let isActive: Bool

    func makeBody(configuration: Configuration) -> some View {
        SearchCircle(configuration: configuration, isActive: isActive)
    }

    private struct SearchCircle: View {
        let configuration: ButtonStyleConfiguration
        let isActive: Bool
        @State private var isHovered = false

        var body: some View {
            configuration.label
                .foregroundStyle(isActive ? Color.white : (isHovered ? Color.accentColor : Color.secondary))
                .frame(width: 20, height: 20)
                .background(
                    Circle().fill(isActive ? Color.accentColor : Color.accentColor.opacity(isHovered ? 0.18 : 0.08))
                )
                .overlay(Circle().stroke(Color.accentColor.opacity(isActive ? 0 : (isHovered ? 0.5 : 0.25)), lineWidth: 1))
                .contentShape(Circle())
                .scaleEffect(configuration.isPressed ? 0.88 : 1)
                .animation(.easeOut(duration: 0.12), value: isHovered)
                .animation(.easeOut(duration: 0.08), value: configuration.isPressed)
                .onHover { isHovered = $0 }
        }
    }
}
