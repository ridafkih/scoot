import AXSwift
import Cocoa
import Carbon
import OSLog
import SwiftUI

@main
@MainActor
class AppDelegate: NSObject, NSApplicationDelegate {

    @IBOutlet weak var menu: NSMenu!

    var statusItem: NSStatusItem?

    var isProcessTrustedForAccessibilityAccess = false

    @IBOutlet weak var hideMenuItem: NSMenuItem!

    @IBOutlet weak var useElementBasedNavigationMenuItem: NSMenuItem!

    @IBOutlet weak var useGridBasedNavigationMenuItem: NSMenuItem!

    @IBOutlet weak var useFreestyleNavigationMenuItem: NSMenuItem!

    lazy var inputWindow: KeyboardInputWindow = {
        NSApp.windows.compactMap({ $0 as? KeyboardInputWindow }).first!
    }()

    let cursorMarker = CursorMarker()

    var pendingActivationObserver: NSObjectProtocol?

    var jumpWindowControllers = [JumpWindowController]()

    var jumpWindows: [JumpWindow] {
        jumpWindowControllers.compactMap { $0.window as? JumpWindow }
    }

    var jumpViewControllers: [JumpViewController] {
        jumpWindowControllers.compactMap { $0.contentViewController as? JumpViewController }
    }

    func applicationDidFinishLaunching(_ aNotification: Notification) {

        OSLog.main.log("Scoot: applicationDidFinishLaunching")

        #if DEBUG
        guard !isRunningTests && !isRunningSwiftUIPreviews else {
            return
        }
        #endif

        #if !DEBUG
        guard Accessibility.checkIfProcessIsTrusted(withPrompt: true) else {

            OSLog.main.log("Process is not trusted for AX.")

            func showAlert(completion: (Bool) -> Void) {
                let alert = NSAlert()
                alert.messageText = "Allow Scoot to Control Your Mac"
                alert.informativeText = "Grant access in your Mac’s privacy settings, then relaunch Scoot."
                alert.alertStyle = .critical
                alert.addButton(withTitle: "View Documentation")
                alert.addButton(withTitle: "Exit")
                completion(alert.runModal() == .alertFirstButtonReturn)
            }

            showAlert { viewDocumentation in
                if viewDocumentation {
                    self.installationHelpRequested(self)
                }
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) {
                    OSLog.main.log("Terminating because not trusted as an AX process.")
                    NSApp.terminate(self)
                }
            }
            return
        }
        isProcessTrustedForAccessibilityAccess = true
        #else
        if !Accessibility.checkIfProcessIsTrusted(withPrompt: false) {
            OSLog.main.warning("Process is **not** trusted for AX; some features will not work!")
        } else {
            isProcessTrustedForAccessibilityAccess = true
        }
        #endif

        Accessibility.enableEnhancedUserInterfaceForAllApps()

        GlobalKeybindings.synchronizeMenuBarItemsWithGlobalKeyboardShortcuts()
        GlobalKeybindings.registerGlobalKeyboardShortcuts()

        self.configureMenuBarExtra()

        OSLog.main.logDetailsForAllConnectedScreens()

        for screen in NSScreen.screens {
            self.spawnJumpWindow(on: screen)
        }

        OSLog.main.logDetailsForAllJumpWindows()

        OSLog.main.log("Using \(UserSettings.shared.keybindingMode.rawValue, privacy: .public) keybindings.")

        self.inputWindow.initializeCoreDataStructuresForGridBasedMovement()

        self.initializeChangeScreenParametersObserver()

        #if DEBUG
        self.bringToForeground(using: .element)
        #endif
    }

    func applicationWillTerminate(_ aNotification: Notification) {
        #if DEBUG
        OSLog.main.log("Scoot: applicationWillTerminate")
        #endif

        // FIXME: Only remove `AXEnhancedUserInterface` attributes that Scoot
        // itself was responsible for adding.
        Accessibility.disableEnhancedUserInterfaceForAllApps()
    }

    func applicationWillBecomeActive(_ notification: Notification) {
        #if DEBUG
        OSLog.main.debug("AppDelegate: applicationWillBecomeActive")
        #endif
    }

    func applicationDidBecomeActive(_ notification: Notification) {
        #if DEBUG
        OSLog.main.debug("AppDelegate: applicationDidBecomeActive")
        #endif
    }

    func applicationWillResignActive(_ notification: Notification) {
        #if DEBUG
        OSLog.main.debug("AppDelegate: applicationWillResignActive")
        #endif
    }

    // MARK: Handling Screen Changes

    func spawnJumpWindow(on screen: NSScreen) {
        let controller = JumpWindowController.spawn(on: screen)
        jumpWindowControllers.append(controller)
    }

    func closeJumpWindow(managedBy controller: JumpWindowController) {
        controller.close()
        jumpWindowControllers.removeAll(where: {
            $0 == controller
        })
    }

    func rebuildJumpWindows() {
        OSLog.main.log("Closing existing jump windows.")

        for windowController in jumpWindowControllers {
            closeJumpWindow(managedBy: windowController)
        }

        OSLog.main.log("Spawning new jump windows.")

        for screen in NSScreen.screens {
            spawnJumpWindow(on: screen)
        }

        OSLog.main.log("Finished spawning; logging updated state.")
        OSLog.main.logDetailsForAllJumpWindows()

        inputWindow.initializeCoreDataStructuresForGridBasedMovement()
    }

    func initializeChangeScreenParametersObserver() {
        NotificationCenter.default.addObserver(
            forName: NSApplication.didChangeScreenParametersNotification,
            object: NSApplication.shared,
            queue: OperationQueue.main
        ) { [weak self] notification in
            MainActor.assumeIsolated {
                OSLog.main.log("Received event: didChangeScreenParametersNotification.")

                guard let self = self else {
                    return
                }

                OSLog.main.logDetailsForAllConnectedScreens()

                // For simplicity (and instead of diffing the current window state),
                // always rebuild all jump windows.
                self.rebuildJumpWindows()

                if self.sessionState.isActive {
                    self.inputWindow.showAppropriateJumpView()
                    self.presentWindows()
                    self.rescanElements()
                }

                OSLog.main.log("Finished responding to screen change.")
            }
        }
    }

    // MARK: Convenience

    func jumpWindowController(for screen: NSScreen) -> JumpWindowController? {
        self.jumpWindowControllers.first(where: {
            $0.assignedScreen == screen
        })
    }

    // MARK: Settings UI

    lazy var settingsView: SettingsView = {
        SettingsView()
    }()

    lazy var settingsWindowController: NSWindowController = {
        let hostingController = NSHostingController(rootView: self.settingsView)

        let window = NSWindow(contentViewController: hostingController)
        window.title = "Scoot Settings"

        return NSWindowController(window: window)
    }()

    // MARK: About UI

    lazy var aboutView: AboutView = {
        AboutView()
    }()

    lazy var aboutWindowController: NSWindowController = {
        let hostingController = NSHostingController(rootView: self.aboutView)

        let window = NSWindow(contentViewController: hostingController)
        window.styleMask = [.closable, .titled]
        window.titlebarAppearsTransparent = true
        window.title = ""

        window.center()

        return NSWindowController(window: window)
    }()

    // MARK: Menu Bar

    func configureMenuBarExtra() {
        let item = NSStatusBar.system.statusItem(
            withLength: NSStatusItem.squareLength
        )
        item.button?.image = menuBarStatusItemOutlinedImage
        item.menu = menu
        self.statusItem = item
    }

    lazy var menuBarStatusItemFilledImage: NSImage? = {
        let image = NSImage(named: "MenuIcon-Filled")
        image?.size = NSSize(width: 18.0, height: 18.0)
        image?.isTemplate = true
        return image
    }()

    lazy var menuBarStatusItemOutlinedImage: NSImage? = {
        let image = NSImage(named: "MenuIcon-Outlined")
        image?.size = NSSize(width: 18.0, height: 18.0)
        image?.isTemplate = true
        return image
    }()

    func updateMenuBarStatusItemForInactiveState() {
        self.statusItem?.button?.image = isProcessTrustedForAccessibilityAccess ?
            menuBarStatusItemOutlinedImage :
            menuBarStatusItemOutlinedImage?.withTintColor(.systemRed)
    }

    func updateMenuBarStatusItemForActiveState() {
        self.statusItem?.button?.image = isProcessTrustedForAccessibilityAccess ?
            menuBarStatusItemFilledImage :
            menuBarStatusItemFilledImage?.withTintColor(.systemRed)
    }

    private(set) var sessionState = SessionState.inactive {
        didSet {
            sessionStateDidChange(from: oldValue)
        }
    }

    private(set) var elementIndex: ElementIndex?

    func bringToForeground(using jumpMode: JumpMode) {
        OSLog.main.log("Scoot invoked in \(String(describing: jumpMode), privacy: .public) mode")

        sessionState = .active(SessionMode(jumpMode))
        presentWindows()

        if jumpMode == .element || jumpMode == .label {
            rescanElements()
        }
    }

    func bringToBackground() {
        sessionState = .inactive
    }

    func updateTypedSequence(_ typed: [Character]) {
        guard let mode = sessionState.mode else {
            return
        }
        sessionState = .active(mode.typing(typed))
    }

    func updateLabelQuery(_ query: String) {
        guard let mode = sessionState.mode else {
            return
        }
        sessionState = .active(mode.searching(query))
    }

    private func sessionStateDidChange(from oldState: SessionState) {
        switch (oldState.mode, sessionState.mode) {
        case (nil, let mode?):
            beginSession()
            enter(mode)
        case (let oldMode?, let mode?) where oldMode.jumpMode != mode.jumpMode:
            enter(mode)
        case (_?, nil):
            endSession()
        default:
            break
        }

        inputWindow.render()
    }

    private func beginSession() {
        cursorMarker.show()
        inputWindow.startMonitoringScrollEvents()
        inputWindow.startMonitoringPhysicalClicks()
        updateMenuBarStatusItemForActiveState()
    }

    private func enter(_ mode: SessionMode) {
        if !mode.usesElements {
            elementIndex = nil
        }
        inputWindow.showAppropriateJumpView()
    }

    private func endSession() {
        stopWaitingForActivation()
        elementIndex = nil
        inputWindow.stopMonitoringPhysicalClicks()
        inputWindow.stopMonitoringScrollEvents()
        cursorMarker.hide()
        inputWindow.hideJumpViews()
        inputWindow.orderOut(self)
        jumpWindows.forEach { window in
            window.orderOut(self)
        }
        updateMenuBarStatusItemForInactiveState()
    }

    private func presentWindows() {
        jumpWindows.forEach { window in
            window.orderFront(self)
        }
        inputWindow.makeKeyAndOrderFront(self)
    }

    func rescanElements() {
        guard sessionState.mode?.usesElements == true else {
            return
        }

        let searchable = Accessibility.getAccessibleElementsForVisibleWindows(
            focusedApp: NSWorkspace.shared.frontmostApplication
        )
        let navigable = searchable.reducingCrowding(intersectionThreshold: 0.1, paddingX: 0.0, paddingY: 10.0)

        elementScanDidChange(ElementScan(searchable: searchable, navigable: navigable))
    }

    private func elementScanDidChange(_ scan: ElementScan?) {
        elementIndex = scan.map {
            ElementIndex(
                scan: $0,
                screens: jumpWindowControllers.compactMap { $0.assignedScreen },
                keys: inputWindow.determineAvailableKeys(numCandidates:)
            )
        }

        if case .active(.element(let typed)) = sessionState, !typed.isEmpty {
            updateTypedSequence([])
        } else {
            inputWindow.render()
        }
    }

    func focusWindow(of element: Accessibility.Element) {
        guard let runningApp = NSRunningApplication(processIdentifier: element.processIdentifier),
              let app = Application(runningApp) else {
            return
        }

        let isFrontmost = NSWorkspace.shared.frontmostApplication?.processIdentifier == element.processIdentifier
        let focusedWindow: UIElement? = try? app.attribute(.focusedWindow)

        guard !(isFrontmost && focusedWindow == element.window) else {
            return
        }

        try? element.window.setAttribute(.main, value: true)
        try? element.window.performAction(.raise)

        if isFrontmost {
            DispatchQueue.main.async {
                self.rescanElements()
            }
            return
        }

        stopWaitingForActivation()

        pendingActivationObserver = NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.didActivateApplicationNotification,
            object: nil,
            queue: .main
        ) { [weak self] notification in
            let activated = notification.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication

            guard activated?.processIdentifier == element.processIdentifier else {
                return
            }

            self?.stopWaitingForActivation()
            self?.rescanElements()
        }

        try? app.setAttribute(.frontmost, value: true)
    }

    func stopWaitingForActivation() {
        if let observer = pendingActivationObserver {
            NSWorkspace.shared.notificationCenter.removeObserver(observer)
        }
        pendingActivationObserver = nil
    }

    // MARK: Actions

    @IBAction func hidePressed(_ sender: NSMenuItem) {
        bringToBackground()
    }

    @IBAction func useElementBasedNavigationPressed(_ sender: NSMenuItem) {
        bringToForeground(using: .element)
    }

    @IBAction func useGridBasedNavigationPressed(_ sender: NSMenuItem) {
        bringToForeground(using: .grid)
    }

    @IBAction func useFreestyleNavigationPressed(_ sender: NSMenuItem) {
        bringToForeground(using: .freestyle)
    }

    @IBAction func settingsPressed(_ sender: NSMenuItem) {
        NSApp.activate(ignoringOtherApps: true)
        settingsWindowController.showWindow(sender)
    }

    @IBAction func aboutPressed(_ sender: NSMenuItem) {
        NSApp.activate(ignoringOtherApps: true)
        aboutWindowController.showWindow(sender)
    }

    @IBAction func helpPressed(_ sender: NSMenuItem) {
        NSWorkspace.shared.open(URL(string: "https://github.com/mjrusso/scoot")!)
    }

    @IBAction func installationHelpRequested(_ sender: Any) {
        NSWorkspace.shared.open(URL(string: "https://github.com/mjrusso/scoot#installation")!)
    }

    // MARK: Debug Actions

    @IBAction func logScreenConfigurationAndUserInterfaceState(_ sender: NSMenuItem) {
        OSLog.main.log("Debug: logging screen configuration and UI state.")
        OSLog.main.logDetailsForAllConnectedScreens()
        OSLog.main.logDetailsForAllJumpWindows()
    }

    @IBAction func debugRebuildJumpWindows(_ sender: NSMenuItem) {
        OSLog.main.log("Debug: rebuilding all jump windows.")

        rebuildJumpWindows()

        bringToForeground(using: sessionState.mode?.jumpMode ?? .grid)
    }

    @IBAction func toggleJumpWindowTint(_ sender: NSMenuItem) {
        OSLog.main.log("Debug: toggling tint of all jump windows.")

        jumpWindows.forEach {
            $0.backgroundColor = $0.backgroundColor == .clear ?
                UserSettings.shared.secondaryColor.withAlphaComponent(0.3) :
                .clear
        }
    }

    // MARK: Testing and Previewing

    var isRunningTests: Bool {
        ProcessInfo.processInfo.environment["XCTestConfigurationFilePath"] != nil
    }

    var isRunningSwiftUIPreviews: Bool {
        ProcessInfo.processInfo.environment["XCODE_RUNNING_FOR_PREVIEWS"] == "1"
    }

}
