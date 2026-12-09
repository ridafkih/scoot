import AppKit
import OSLog

extension KeyboardInputWindow {

    // When using the element-based navigation jump mode, automatically update
    // the displayed elements when the user scrolls.
    //
    // See https://github.com/mjrusso/scoot/issues/3 for more details.

    func startMonitoringScrollEvents() {
        guard scrollEventMonitor == nil else {
            return
        }

        #if DEBUG
        OSLog.main.debug("Registering monitor for scroll events.")
        #endif

        scrollEventMonitor = NSEvent.addGlobalMonitorForEvents(matching: .scrollWheel) {
            [weak self] _ in

            guard let self = self, self.appDelegate?.sessionState.mode?.usesElements == true else {
                return
            }

            self.appDelegate?.jumpViewControllers.forEach {
                $0.hideElements()
            }

            self.scrollEventDebounceTimer?.invalidate()

            self.scrollEventDebounceTimer = Timer.scheduledTimer(withTimeInterval: 0.3, repeats: false) { _ in
                MainActor.assumeIsolated {
                    self.appDelegate?.rescanElements()
                    self.appDelegate?.jumpViewControllers.forEach {
                        $0.showElements()
                    }
                }
            }
        }
    }

    func startMonitoringPhysicalClicks() {
        guard physicalClickMonitor == nil else {
            return
        }

        physicalClickMonitor = NSEvent.addGlobalMonitorForEvents(
            matching: [.leftMouseDown, .rightMouseDown, .otherMouseDown]
        ) { [weak self] event in
            guard event.cgEvent?.isFromScoot != true else {
                return
            }
            self?.appDelegate?.bringToBackground()
        }
    }

    func stopMonitoringPhysicalClicks() {
        if let monitor = physicalClickMonitor {
            NSEvent.removeMonitor(monitor)
        }
        physicalClickMonitor = nil
    }

    func stopMonitoringScrollEvents() {

        #if DEBUG
        OSLog.main.debug("De-registering monitor for scroll events.")
        #endif

        scrollEventDebounceTimer?.invalidate()
        scrollEventDebounceTimer = nil

        if let scrollMonitor = scrollEventMonitor {
            NSEvent.removeMonitor(scrollMonitor)
        }
        scrollEventMonitor = nil
    }

}
