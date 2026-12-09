import Cocoa
import OSLog

@MainActor
final class ElementScanner {

    var onChange: (ElementScan?) -> Void = { _ in }

    var isEnabled = false {
        didSet {
            if !isEnabled {
                discard()
            }
        }
    }

    private let queue = DispatchQueue(label: "Scoot.elementScan", qos: .userInitiated)

    private var generation = 0

    private var deliveredGeneration: Int?

    private var scanningGeneration: Int?

    private var settleTimer: Timer?

    func invalidate() {
        guard isEnabled else {
            return
        }

        cancelSettling()
        advance()
        scanIfNeeded()
    }

    func invalidate(settlingFor interval: TimeInterval) {
        guard isEnabled else {
            return
        }

        advance()
        settleTimer?.invalidate()
        settleTimer = Timer.scheduledTimer(withTimeInterval: interval, repeats: false) { [weak self] _ in
            self?.settleTimer = nil
            self?.scanIfNeeded()
        }
    }

    private func discard() {
        cancelSettling()
        advance()
    }

    private func advance() {
        generation += 1
        deliveredGeneration = nil
        onChange(nil)
    }

    private func cancelSettling() {
        settleTimer?.invalidate()
        settleTimer = nil
    }

    private func scanIfNeeded() {
        guard isEnabled,
              settleTimer == nil,
              scanningGeneration == nil,
              deliveredGeneration != generation else {
            return
        }

        let generation = self.generation
        let focusedApp = NSWorkspace.shared.frontmostApplication
        scanningGeneration = generation

        queue.async {
            let start = CACurrentMediaTime()
            let searchable = Accessibility.getAccessibleElementsForVisibleWindows(focusedApp: focusedApp)
            let scan = ElementScan(
                searchable: searchable,
                navigable: searchable.reducingCrowding(intersectionThreshold: 0.1, paddingX: 0.0, paddingY: 10.0)
            )
            let duration = Int((CACurrentMediaTime() - start) * 1000)

            OSLog.main.log("Scan \(generation) found \(searchable.count) elements in \(duration) ms")

            Task { @MainActor in
                self.finish(generation, with: scan)
            }
        }
    }

    private func finish(_ scannedGeneration: Int, with scan: ElementScan) {
        scanningGeneration = nil

        if isEnabled && scannedGeneration == generation {
            deliveredGeneration = scannedGeneration
            onChange(scan)
        }

        scanIfNeeded()
    }

}
