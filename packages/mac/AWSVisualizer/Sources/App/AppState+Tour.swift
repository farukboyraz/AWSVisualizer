import Foundation

/// A tour being played: which one and which step.
struct TourRun: Equatable {
    let tourID: String
    var index: Int

    var tour: Tour? { TourCatalog.tour(tourID) }
    var step: TourStep? { tour.flatMap { $0.steps.indices.contains(index) ? $0.steps[index] : nil } }
}

/// Starting, moving through and finishing guided tours.
extension AppState {
    /// Plays a tour from its first step, opening its screen first for a screen tour.
    func startTour(_ id: String) {
        guard let tour = TourCatalog.tour(id) else { return }
        if let service = tour.service, selectedService != service {
            openInNewTab(service)
        }
        activeTour = TourRun(tourID: id, index: 0)
        runStepAction()
    }

    /// The general tour once, after the first sign-in.
    func offerGeneralTour() {
        guard hasLoadedSeenTours, activeTour == nil, !seenTours.contains(TourCatalog.generalID), !needsServiceSelection else { return }
        startTour(TourCatalog.generalID)
    }

    /// A screen's own tour the first time that screen opens (after the general tour).
    func offerScreenTour(for service: String) {
        guard hasLoadedSeenTours, activeTour == nil, seenTours.contains(TourCatalog.generalID),
              let tour = TourCatalog.screenTour(for: service), !seenTours.contains(tour.id) else { return }
        activeTour = TourRun(tourID: tour.id, index: 0)
    }

    func nextTourStep() {
        guard var run = activeTour, let tour = run.tour else { return }
        if run.index + 1 >= tour.steps.count {
            finishTour()
            return
        }
        run.index += 1
        activeTour = run
        runStepAction()
    }

    func previousTourStep() {
        guard var run = activeTour, run.index > 0 else { return }
        run.index -= 1
        activeTour = run
        runStepAction()
    }

    /// Ends the tour (finished or skipped) and remembers it was shown.
    func finishTour() {
        guard let run = activeTour else { return }
        activeTour = nil
        seenTours.insert(run.tourID)
    }

    private func runStepAction() {
        switch activeTour?.step?.action {
        case .showDashboard:
            if selectedService != dashboardServiceID { openInNewTab(dashboardServiceID) }
        case nil:
            break
        }
    }
}
