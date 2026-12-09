import Cocoa

private let windowObserverCallback: AXObserverCallback = { observer, element, notification, refcon in
    guard let refcon = refcon else {
        return
    }

    Unmanaged<WindowObserver>
        .fromOpaque(refcon)
        .takeUnretainedValue()
        .handle(notification as String, from: element, observer: observer)
}

final class WindowObserver {

    var onChange: () -> Void = {}

    private var workspaceObservers = [NSObjectProtocol]()

    private var observers = [pid_t: AXObserver]()

    private let registrationQueue = DispatchQueue(label: "Scoot.windowObserver", qos: .userInitiated)

    private static let workspaceNotifications: [Notification.Name] = [
        NSWorkspace.didActivateApplicationNotification,
        NSWorkspace.didHideApplicationNotification,
        NSWorkspace.didUnhideApplicationNotification,
        NSWorkspace.didLaunchApplicationNotification,
        NSWorkspace.didTerminateApplicationNotification,
        NSWorkspace.activeSpaceDidChangeNotification,
    ]

    private static let applicationNotifications = [
        kAXFocusedWindowChangedNotification,
        kAXMainWindowChangedNotification,
        kAXWindowCreatedNotification,
    ]

    private static let windowNotifications = [
        kAXWindowMovedNotification,
        kAXWindowResizedNotification,
        kAXWindowMiniaturizedNotification,
        kAXWindowDeminiaturizedNotification,
        kAXUIElementDestroyedNotification,
    ]

    private var isRunning: Bool {
        !workspaceObservers.isEmpty
    }

    private var refcon: UnsafeMutableRawPointer {
        Unmanaged.passUnretained(self).toOpaque()
    }

    func start() {
        guard !isRunning else {
            return
        }

        let center = NSWorkspace.shared.notificationCenter

        workspaceObservers = WindowObserver.workspaceNotifications.map { name in
            center.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in
                self?.windowsDidChange()
            }
        }

        observeVisibleApplications()
    }

    func stop() {
        let center = NSWorkspace.shared.notificationCenter
        workspaceObservers.forEach { center.removeObserver($0) }
        workspaceObservers = []

        observers.values.forEach { observer in
            CFRunLoopRemoveSource(CFRunLoopGetMain(), AXObserverGetRunLoopSource(observer), .commonModes)
        }
        observers = [:]
    }

    fileprivate func handle(_ notification: String, from element: AXUIElement, observer: AXObserver) {
        guard isRunning else {
            return
        }

        if notification == kAXWindowCreatedNotification {
            let refcon = self.refcon
            registrationQueue.async {
                WindowObserver.register(window: element, with: observer, refcon: refcon)
            }
        }

        windowsDidChange()
    }

    private func windowsDidChange() {
        guard isRunning else {
            return
        }

        observeVisibleApplications()
        onChange()
    }

    private func observeVisibleApplications() {
        var processIdentifiers = Accessibility.processIdentifiersWithVisibleWindows()

        if let frontmost = NSWorkspace.shared.frontmostApplication?.processIdentifier {
            processIdentifiers.insert(frontmost)
        }

        processIdentifiers.remove(ProcessInfo.processInfo.processIdentifier)

        for processIdentifier in processIdentifiers where observers[processIdentifier] == nil {
            observe(processIdentifier)
        }
    }

    private func observe(_ processIdentifier: pid_t) {
        var created: AXObserver?

        guard AXObserverCreate(processIdentifier, windowObserverCallback, &created) == .success,
              let observer = created else {
            return
        }

        observers[processIdentifier] = observer
        CFRunLoopAddSource(CFRunLoopGetMain(), AXObserverGetRunLoopSource(observer), .commonModes)

        let refcon = self.refcon

        registrationQueue.async {
            let application = AXUIElementCreateApplication(processIdentifier)

            for notification in WindowObserver.applicationNotifications {
                AXObserverAddNotification(observer, application, notification as CFString, refcon)
            }

            var value: CFTypeRef?
            guard AXUIElementCopyAttributeValue(application, kAXWindowsAttribute as CFString, &value) == .success,
                  let windows = value as? [AXUIElement] else {
                return
            }

            for window in windows {
                WindowObserver.register(window: window, with: observer, refcon: refcon)
            }
        }
    }

    private static func register(window: AXUIElement, with observer: AXObserver, refcon: UnsafeMutableRawPointer) {
        for notification in windowNotifications {
            AXObserverAddNotification(observer, window, notification as CFString, refcon)
        }
    }

}
