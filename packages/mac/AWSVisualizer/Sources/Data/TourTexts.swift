import Foundation

/// The guided tours' text in one language, read from `Resources/Tours/guidetour-<code>.json`.
struct TourTexts: Decodable {
    struct UI: Decodable {
        var tours = ""
        var toursHint = ""
        var start = ""
        var skip = ""
        var back = ""
        var next = ""
        var done = ""
        var startGeneral = ""
        var toolbarHint = ""
        var stepCounter = "{index} / {total}"
    }

    struct Step: Decodable {
        let title: String
        let text: String
    }

    struct TourText: Decodable {
        let title: String
        let steps: [String: Step]
    }

    var ui = UI()
    var tours: [String: TourText] = [:]

    func tourTitle(_ tourID: String) -> String { tours[tourID]?.title ?? tourID }

    func step(_ tourID: String, _ stepID: String) -> Step? { tours[tourID]?.steps[stepID] }

    nonisolated(unsafe) private static var cache: [AppLanguage: TourTexts] = [:]

    /// The language's file; a missing file, tour or step falls back to English.
    static func of(_ language: AppLanguage) -> TourTexts {
        if let cached = cache[language] { return cached }
        var texts = load(code(language)) ?? TourTexts()
        if language != .en, let english = load("en") { texts.fill(from: english) }
        cache[language] = texts
        return texts
    }

    private static func code(_ language: AppLanguage) -> String {
        switch language {
        case .en: "en"
        case .tr: "tr"
        }
    }

    private static func load(_ code: String) -> TourTexts? {
        guard let url = fileURL(code), let data = try? Data(contentsOf: url) else { return nil }
        return try? JSONDecoder().decode(TourTexts.self, from: data)
    }

    /// The file inside the app's resource bundle (in the .app, or next to the executable in a build folder).
    private static func fileURL(_ code: String) -> URL? {
        let relative = "AWSVisualizer_AWSVisualizer.bundle/Resources/Tours/guidetour-\(code).json"
        let roots = [Bundle.main.resourceURL, Bundle.main.bundleURL, Bundle.main.executableURL?.deletingLastPathComponent()]
        return roots.compactMap { $0?.appendingPathComponent(relative) }.first { FileManager.default.fileExists(atPath: $0.path) }
    }

    private mutating func fill(from english: TourTexts) {
        for (id, tour) in english.tours {
            guard var own = tours[id] else { tours[id] = tour; continue }
            for (stepID, step) in tour.steps where own.steps[stepID] == nil {
                var steps = own.steps
                steps[stepID] = step
                own = TourText(title: own.title, steps: steps)
            }
            tours[id] = own
        }
        if ui.next.isEmpty { ui = english.ui }
    }
}

extension TourTexts.UI {
    private enum CodingKeys: String, CodingKey {
        case tours, toursHint, start, skip, back, next, done, startGeneral, toolbarHint, stepCounter
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let read = { (key: CodingKeys) in (try? c.decode(String.self, forKey: key)) ?? "" }
        tours = read(.tours)
        toursHint = read(.toursHint)
        start = read(.start)
        skip = read(.skip)
        back = read(.back)
        next = read(.next)
        done = read(.done)
        startGeneral = read(.startGeneral)
        toolbarHint = read(.toolbarHint)
        stepCounter = (try? c.decode(String.self, forKey: .stepCounter)) ?? "{index} / {total}"
    }
}
