import Foundation

/// One stop of a guided tour: the screen parts it highlights (its text is in guidetour-<code>.json).
struct TourStep: Identifiable {
    enum Placement {
        /// A centered card (welcome, finish, or a part that isn't on screen).
        case center
        /// The highlighted parts on screen.
        case anchored
        /// The window's toolbar (outside the content), top right.
        case toolbar
    }

    /// What the app does before the step is shown.
    enum Action {
        case showDashboard
    }

    let id: String
    var anchors: [String] = []
    var placement: Placement = .anchored
    var action: Action?
    var symbol: String?
}

/// A guided tour: the general one, or one for a screen (shown the first time it opens).
struct Tour: Identifiable {
    let id: String
    /// The service whose screen the tour is about (nil = the general tour).
    var service: String?
    let steps: [TourStep]
}

/// Every tour of the app: steps and highlighted parts.
enum TourCatalog {
    static let generalID = "general"

    static var all: [Tour] { [general, codecommit, s3] }

    static func tour(_ id: String) -> Tour? { all.first { $0.id == id } }

    static func screenTour(for service: String) -> Tour? { all.first { $0.service == service } }

    static let general = Tour(id: generalID, steps: [
        TourStep(id: "welcome", placement: .center, action: .showDashboard, symbol: "hand.wave.fill"),
        TourStep(id: "profile", placement: .toolbar, symbol: "person.crop.circle"),
        TourStep(id: "account", placement: .toolbar, symbol: "questionmark.circle"),
        TourStep(id: "sidebar", anchors: ["sidebar"]),
        TourStep(id: "tabs", anchors: ["tabbar"]),
        TourStep(id: "dashboard", anchors: ["dash.header"], action: .showDashboard),
        TourStep(id: "arrange", anchors: ["dash.arrange"], action: .showDashboard),
        TourStep(id: "kpis", anchors: ["dash.resourcesKpi", "dash.activeKpi", "dash.costKpi", "dash.attentionKpi"], action: .showDashboard),
        TourStep(id: "spend", anchors: ["dash.costTrend"], action: .showDashboard),
        TourStep(id: "cards", anchors: ["dash.customCards"], action: .showDashboard),
        TourStep(id: "devtools", anchors: ["devtools"]),
        TourStep(id: "done", placement: .center, symbol: "checkmark.seal.fill"),
    ])

    static let codecommit = Tour(id: "codecommit", service: "codecommit", steps: [
        TourStep(id: "repos", anchors: ["cc.list"]),
        TourStep(id: "search", anchors: ["cc.search"]),
        TourStep(id: "detail", anchors: ["cc.detail"]),
    ])

    static let s3 = Tour(id: "s3", service: "s3", steps: [
        TourStep(id: "path", anchors: ["s3.path"]),
        TourStep(id: "list", anchors: ["s3.list"]),
        TourStep(id: "preview", anchors: ["s3.preview"]),
    ])
}
