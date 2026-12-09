import Cocoa

class JumpWindow: TransparentWindow {

    override func awakeFromNib() {
        super.awakeFromNib()

        level = .floating
    }

    override var canBecomeKey: Bool {
        return false
    }

    override var canBecomeMain: Bool {
        return false
    }

}
