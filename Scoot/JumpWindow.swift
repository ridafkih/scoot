import Cocoa

class JumpWindow: TransparentWindow {

    override func configureWindow() {
        super.configureWindow()

        level = .floating
    }

    override var canBecomeKey: Bool {
        return false
    }

    override var canBecomeMain: Bool {
        return false
    }

}
