import Foundation

/// Text of the guided tours' controls, from the language's `guidetour-<code>.json`.
extension AppLanguage {
    private var tourUI: TourTexts.UI { TourTexts.of(self).ui }

    var tourTours: String { tourUI.tours }
    var tourToursHint: String { tourUI.toursHint }
    var tourStart: String { tourUI.start }
    var tourSkip: String { tourUI.skip }
    var tourBack: String { tourUI.back }
    var tourNext: String { tourUI.next }
    var tourDone: String { tourUI.done }
    var tourStartGeneral: String { tourUI.startGeneral }
    var tourToolbarHint: String { tourUI.toolbarHint }

    func tourStep(_ index: Int, of total: Int) -> String {
        tourUI.stepCounter.replacingOccurrences(of: "{index}", with: "\(index)").replacingOccurrences(of: "{total}", with: "\(total)")
    }

    func tourTitle(_ tour: Tour) -> String { TourTexts.of(self).tourTitle(tour.id) }

    func tourStepTitle(_ tour: Tour, _ step: TourStep) -> String { TourTexts.of(self).step(tour.id, step.id)?.title ?? step.id }

    func tourStepText(_ tour: Tour, _ step: TourStep) -> String { TourTexts.of(self).step(tour.id, step.id)?.text ?? "" }
}
