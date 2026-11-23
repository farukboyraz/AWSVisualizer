import SwiftUI

/// The dashboard layout, top to bottom.
struct DashboardContent: View {
    let model: DashboardModel
    let prefs: DashboardPrefs
    let language: AppLanguage
    let profile: String
    let region: String
    let account: String?
    /// Starred services (Settings › Services).
    var favorites: Set<String> = []
    let width: CGFloat
    var isRefreshing = false
    /// The cost view shown now (starts from the settings' default).
    @Binding var costView: DashboardPrefs.CostView
    @Binding var costMonth: String
    @Binding var costMonths: Int
    /// Bars / lines / points - switched in the chart's header (default from Settings).
    @Binding var chartStyle: DashboardPrefs.ChartStyle
    /// One color - switched in the chart's header (default from Settings).
    @Binding var singleColor: Bool
    /// The user's cards for this profile (the dashboard filters them).
    var visibleCards: [DashboardCard]? = nil
    var cardStates: [String: DashboardCardState] = [:]
    var runResults: [String: DashboardCached<CardActionResult>] = [:]
    var serviceName: (String) -> String = { $0 }
    var cardActions = DashboardCardActions()
    var onOpen: (String) -> Void = { _ in }
    var onRefresh: () -> Void = {}
    var onCustomize: () -> Void = {}

    /// Services whose count is still on its way.
    var loadingServices: Set<String> = []
    /// A section shown / hidden in the layout editor.
    var onToggleSection: (DashboardPrefs.Widget, Bool) -> Void = { _, _ in }
    /// Services whose packages are missing: their sections stay hidden.
    var missingPackages: Set<String> = []
    var packageName: (String) -> String = { $0 }
    var onInstallSection: (DashboardPrefs.Widget) -> Void = { _ in }
    /// Needs attention › Install: the packages of these services.
    var onInstallServices: ([String]) -> Void = { _ in }
    /// Saves a new section layout.
    var onLayoutChange: ((DashboardLayout) -> Void)? = nil

    @State private var isArranging = false

    /// Opened by a click on a KPI card.
    @State private var kpiDetail: DashboardKPIDetail?

    private func on(_ widget: DashboardPrefs.Widget) -> Bool { prefs.isOn(widget) }

    private var ctx: DashboardSectionContext {
        DashboardSectionContext(model: model, prefs: prefs, language: language, width: width, loadingServices: loadingServices, favorites: favorites, onOpen: onOpen, onKPI: { kpiDetail = $0 })
    }

    private var costSelection: DashboardCostSelection {
        DashboardCostSelection(view: $costView, month: $costMonth, months: $costMonths, chartStyle: $chartStyle, singleColor: $singleColor)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 22) {
            header
                .tourAnchor("dash.header")
                .id("tour.dash.header")
            if !DashboardPrefs.Widget.allCases.contains(where: on) {
                EmptyStateView(message: language.dashSectionsOff).frame(minHeight: 300)
            }
            if isArranging, let onLayoutChange {
                DashboardLayoutEditor(
                    layout: prefs.layout, prefs: prefs, language: language, onChange: onLayoutChange,
                    onToggle: onToggleSection, missingPackages: missingPackages, packageName: packageName, onInstall: onInstallSection
                ) {
                    withAnimation(.easeInOut(duration: 0.2)) { isArranging = false }
                }
            } else {
                DashboardRowsView(layout: prefs.layout, isOn: on, width: width, spacing: ctx.spacing) { widget, size in
                    section(widget, size: size)
                        .tourAnchor("dash.\(widget.rawValue)")
                        .id("tour.dash.\(widget.rawValue)")
                }
            }
        }
        .saturation(prefs.colorStyle == .muted ? 0.55 : 1)
        .sheet(item: $kpiDetail) { kpi in
            DashboardKPIDetailSheet(detail: kpi, model: model, language: language, costTitle: costSelection.title(language), onOpen: onOpen, onInstall: onInstallServices) { kpiDetail = nil }
        }
    }

    @ViewBuilder private func section(_ widget: DashboardPrefs.Widget, size: DashboardPrefs.WidgetSize) -> some View {
        switch widget {
        case .resourcesKpi, .activeKpi, .costKpi, .attentionKpi:
            DashboardKPIWidget(widget: widget, size: size, ctx: ctx, cost: costSelection)
        case .customCards:
            DashboardCardsSection(cards: visibleCards ?? prefs.cards, states: cardStates, runResults: runResults, language: language, serviceName: serviceName, actions: cardActions)
        case .distribution, .topServices:
            DashboardResourceWidget(widget: widget, size: size, ctx: ctx)
        case .costTrend, .costByService:
            DashboardCostWidget(widget: widget, size: size, ctx: ctx, cost: costSelection)
        case .services:
            DashboardServicesSection(ctx: ctx)
        }
    }

    // MARK: Header

    /// One row: title, then read-only info (profile / region / account /updated), then the buttons.
    private var header: some View {
        HStack(alignment: .center, spacing: 18) {
            VStack(alignment: .leading, spacing: 4) {
                Text(language.dashTitle)
                    .font(.system(size: 30, weight: .bold))
                Text(language.dashSubtitle)
                    .foregroundStyle(.secondary)
            }
            Spacer(minLength: 12)
            HStack(spacing: 16) {
                if !profile.isEmpty { DashboardInfoItem(title: language.dashProfile, icon: "person.crop.circle", value: profile) }
                DashboardInfoItem(title: language.dashRegion, icon: "globe.europe.africa", value: region)
                if let account { DashboardInfoItem(title: language.dashAccount, icon: "building.columns", value: account) }
                DashboardInfoItem(title: language.dashUpdatedTitle, icon: "clock", value: model.updatedAt.formatted(date: .omitted, time: .shortened))
            }
            Divider().frame(height: 30)
            HStack(spacing: 8) {
                if onLayoutChange != nil {
                    EditButton(systemImage: "rectangle.3.group", compactSize: 30, help: language.dashArrange) {
                        withAnimation(.easeInOut(duration: 0.2)) { isArranging.toggle() }
                    }
                    .tourAnchor("dash.arrange")
                }
                OpenButton(language.dsCustomize, systemImage: "slider.horizontal.3", compactSize: 30, action: onCustomize)
                RefreshButton(compactSize: 30, isLoading: isRefreshing, help: language.dashRefresh, action: onRefresh)
            }
        }
    }

    /// `YYYY-MM` of this month and the 13 before it (what Cost Explorer keeps).
    static var monthKeys: [String] {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC")!
        let f = DateFormatter()
        f.dateFormat = "yyyy-MM"
        f.timeZone = TimeZone(identifier: "UTC")
        return (0...13).compactMap { calendar.date(byAdding: .month, value: -$0, to: Date()).map(f.string(from:)) }
    }

    static var currentMonthKey: String { monthKeys[0] }
}
