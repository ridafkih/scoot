import AXSwift
import AppKit
import OSLog

struct Accessibility {

    struct Element: Positionable, Equatable {
        let role: Role

        let subrole: Subrole?

        let title: String?

        let description: String?

        let valueDescription: String?

        /// True, if the element responds to user.
        let enabled: Bool

        /// The screen that the element is located on.
        let screen: NSScreen

        let window: UIElement

        let processIdentifier: pid_t

        /// The element's frame, in Cocoa/AppKit screen (*not* window) coordinates.
        let frame: CGRect

        /// The element's frame, in Cocoa/AppKit screen coordinates.
        var screenRect: CGRect {
            frame
        }

        /// The element's frame, in Cocoa/AppKit window coordinates.
        var windowRect: CGRect {
            CGRect(x: frame.origin.x - screen.visibleFrame.origin.x,
                   y: frame.origin.y - screen.visibleFrame.origin.y,
                   width: frame.width,
                   height: frame.height)
        }

        var label: String? {
            [title, description, valueDescription]
                .compactMap { $0?.trimmingCharacters(in: .whitespacesAndNewlines) }
                .first { !$0.isEmpty }
        }

        /// The element's width.
        var width: CGFloat {
            frame.width
        }

        /// The element's height.
        var height: CGFloat {
            frame.height
        }

    }

    static func checkIfProcessIsTrusted(withPrompt showPrompt: Bool = false) -> Bool {
        UIElement.isProcessTrusted(withPrompt: showPrompt)
    }

    @discardableResult
    static func enableEnhancedUserInterfaceIfNecessary(for runningApp: NSRunningApplication) -> Bool {

        guard let app = Application(runningApp) else {
            return false
        }

        let enhancedUserInterfaceAlreadyEnabled = (try? app.attribute(.enhancedUserInterface) ?? false) ?? false

        if !enhancedUserInterfaceAlreadyEnabled {

            OSLog.main.log("Enabling AXEnhancedUserInterface for \(String(describing: runningApp.localizedName ?? "<unknown>"), privacy: .private(mask: .hash))")

            try? app.setAttribute(.enhancedUserInterface, value: true)
        }

        return enhancedUserInterfaceAlreadyEnabled
    }

    static func disableEnhancedUserInterface(for runningApp: NSRunningApplication) {
        guard let app = Application(runningApp) else {
            return
        }

        OSLog.main.log("Disabling AXEnhancedUserInterface for \(String(describing: runningApp.localizedName ?? "<unknown>"), privacy: .private(mask: .hash))")

        try? app.setAttribute(.enhancedUserInterface, value: false)
    }

    // Some apps are not accessible unless an assistive client (such as
    // VoiceOver) is enabled. (VoiceOver sets the `AXEnhancedUserInterface`
    // attribute on the main application window.)
    //
    // In order to ensure that Scoot can see what a screenreader sees,
    // Scoot adds this attribute to all running apps.
    //
    // Note that in earlier releases, Scoot added the `AXEnhancedUserInterface`
    // attribute (when necessary) immediately before traversing the element
    // tree; however, this solution was not ideal because apps may take some
    // time to enable their accessibility APIs, resulting in Scoot seeing an
    // incomplete picture of all available elements.
    //
    // For additional notes and discussion, see: https://github.com/mjrusso/scoot/issues/11
    private static let enhancedUserInterfaceQueue = DispatchQueue(
        label: "Scoot.enhancedUserInterface",
        qos: .utility,
        attributes: .concurrent
    )

    static func enableEnhancedUserInterfaceForAllApps() {
        NSWorkspace.shared.runningApplications.filter {
            $0.activationPolicy == .regular
        }.forEach { app in
            enhancedUserInterfaceQueue.async {
                Accessibility.enableEnhancedUserInterfaceIfNecessary(for: app)
            }
        }

        NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.didLaunchApplicationNotification,
            object: nil,
            queue: nil
        ) { notification in
            guard let app = notification.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication else {
                return
            }

            enhancedUserInterfaceQueue.async {
                Accessibility.enableEnhancedUserInterfaceIfNecessary(for: app)
            }
        }
    }

    static func disableEnhancedUserInterfaceForAllApps() {
        NSWorkspace.shared.runningApplications.filter {
            $0.activationPolicy == .regular
        }.forEach { app in
            Accessibility.disableEnhancedUserInterface(for: app)
        }
    }

    private struct OnScreenWindow {
        let processIdentifier: pid_t
        let frame: CGRect
        let layer: Int
    }

    private struct ScanTarget {
        let window: UIElement
        let frame: CGRect
        let coveringFrames: [CGRect]
    }

    private static func onScreenWindows() -> [OnScreenWindow] {
        let options: CGWindowListOption = [.optionOnScreenOnly, .excludeDesktopElements]

        guard let entries = CGWindowListCopyWindowInfo(options, kCGNullWindowID) as? [[String: Any]] else {
            return []
        }

        let ownProcessIdentifier = ProcessInfo.processInfo.processIdentifier

        return entries.compactMap { entry in
            guard
                let processIdentifier = entry[kCGWindowOwnerPID as String] as? pid_t,
                processIdentifier != ownProcessIdentifier,
                let layer = entry[kCGWindowLayer as String] as? Int,
                let bounds = entry[kCGWindowBounds as String] as? NSDictionary,
                let frame = CGRect(dictionaryRepresentation: bounds),
                (entry[kCGWindowAlpha as String] as? Double ?? 1) > 0
            else {
                return nil
            }

            return OnScreenWindow(processIdentifier: processIdentifier, frame: frame, layer: layer)
        }
    }

    static func processIdentifiersWithVisibleWindows() -> Set<pid_t> {
        Set(onScreenWindows().filter { $0.layer == 0 }.map { $0.processIdentifier })
    }

    private static func accessibilityWindows(of processIdentifiers: [pid_t]) -> [pid_t: [(window: UIElement, frame: CGRect)]] {
        var windowsByProcess = [pid_t: [(window: UIElement, frame: CGRect)]]()
        let lock = NSLock()

        DispatchQueue.concurrentPerform(iterations: processIdentifiers.count) { index in
            let processIdentifier = processIdentifiers[index]

            guard let app = Application(forProcessID: processIdentifier),
                  let windows = try? app.windows() else {
                return
            }

            let framedWindows: [(window: UIElement, frame: CGRect)] = windows.compactMap { window in
                guard let frame: CGRect = try? window.attribute(.frame) else {
                    return nil
                }
                return (window, frame)
            }

            lock.lock()
            windowsByProcess[processIdentifier] = framedWindows
            lock.unlock()
        }

        return windowsByProcess
    }

    private static func framesMatch(_ first: CGRect, _ second: CGRect) -> Bool {
        abs(first.minX - second.minX) < 2 &&
            abs(first.minY - second.minY) < 2 &&
            abs(first.width - second.width) < 2 &&
            abs(first.height - second.height) < 2
    }

    static func getAccessibleElementsForVisibleWindows(focusedApp: NSRunningApplication?) -> [Element] {
        let appWindows = onScreenWindows().filter { $0.layer == 0 }

        let windowsByProcess = accessibilityWindows(of: Array(Set(appWindows.map { $0.processIdentifier })))

        var targets = [ScanTarget]()
        var claimedWindows = [UIElement]()

        for (index, onScreenWindow) in appWindows.enumerated() {
            let coveringFrames = appWindows[..<index].map { $0.frame }

            guard !coveringFrames.contains(where: { $0.contains(onScreenWindow.frame) }) else {
                continue
            }

            guard let match = windowsByProcess[onScreenWindow.processIdentifier]?.first(where: {
                !claimedWindows.contains($0.window) && framesMatch($0.frame, onScreenWindow.frame)
            }) else {
                continue
            }

            claimedWindows.append(match.window)
            targets.append(ScanTarget(window: match.window, frame: match.frame, coveringFrames: coveringFrames))
        }

        if let focusedApp = focusedApp,
           let app = Application(focusedApp),
           let focusedWindow: UIElement = try? app.attribute(.focusedWindow),
           !claimedWindows.contains(focusedWindow),
           let focusedWindowFrame: CGRect = try? focusedWindow.attribute(.frame) {
            targets.insert(ScanTarget(window: focusedWindow, frame: focusedWindowFrame, coveringFrames: []), at: 0)
        }

        var elementsByTarget = [[Element]](repeating: [], count: targets.count)
        let lock = NSLock()

        DispatchQueue.concurrentPerform(iterations: targets.count) { index in
            let target = targets[index]

            let visibleElements = getAccessibleElements(in: target.window, frame: target.frame).filter { element in
                let center = NSPoint(x: element.frame.midX, y: element.frame.midY).convertToCG()
                return !target.coveringFrames.contains { $0.contains(center) }
            }

            lock.lock()
            elementsByTarget[index] = visibleElements
            lock.unlock()
        }

        let elements = elementsByTarget.flatMap { $0 }

        OSLog.main.debug("Found \(elements.count) accessibility elements across \(targets.count) windows.")

        return elements
    }

    static func getAccessibleElements(in window: UIElement, frame windowFrame: CGRect) -> [Element] {
        var elements = [Element]()

        guard let processIdentifier = try? window.pid() else {
            return elements
        }

        func traverse(node: UIElement) {
            guard let children: [UIElement] = try? node.arrayAttribute(.children) else {
                return
            }

            for child in children {

                // Bail, if the parent and child are (somehow?) the same node.
                //
                // See: https://github.com/mjrusso/scoot/issues/13
                guard child != node else {
                    continue
                }

                guard let frame: CGRect = try? child.attribute(.frame) else {
                    continue
                }

                // Ignore any elements that don't intersect with the window
                // bounds.
                guard windowFrame.intersects(frame) else {
                    continue
                }

                let convertedFrame = frame.convertToCocoa()

                let screen = NSScreen.screens.first(where: {
                    $0.frame.contains(convertedFrame)
                })

                let role: Role? = try? child.role()

                if let role = role, let screen = screen {

                    func addElement() {
                        let element = Element(
                            role: role,
                            subrole: try? child.subrole(),
                            title: try? child.attribute(.title),
                            description: try? child.attribute(.description),
                            valueDescription: try? child.attribute(.valueDescription),
                            enabled: (try? child.attribute(.enabled)) ?? false,
                            screen: screen,
                            window: window,
                            processIdentifier: processIdentifier,
                            frame: convertedFrame
                        )
                        elements.append(element)
                    }

                    switch role {
                    case .cell, .button, .radioButton, .link, .checkBox, .slider, .popUpButton, .menuButton, .incrementor, .handle:
                        addElement()
                    default:
                        break
                    }
                }

                traverse(node: child)
            }

        }

        traverse(node: window)

        return elements
    }

}
