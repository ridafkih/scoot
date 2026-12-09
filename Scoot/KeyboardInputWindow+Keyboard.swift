import Cocoa
import Carbon.HIToolbox

// MARK: - Keyboard

extension KeyboardInputWindow {

    /// Returns true, if the character or keycode is specifically reserved for a keyboard shortcut.
    func isReserved(_ character: Character, or keycode: UInt16) -> Bool {
        let reservedCharacters: [Character] = ["\r", "[", "]", "=", "\\", "'"]
        let reservedKeycodes: [Int] = [
            kVK_Return,
            kVK_Escape,
            kVK_UpArrow,
            kVK_DownArrow,
            kVK_LeftArrow,
            kVK_RightArrow
        ]
        return reservedCharacters.contains(character) ||
            reservedKeycodes.contains(Int(keycode))
    }

    override func keyDown(with event: NSEvent) {
        let modifiers = event.modifierFlags
            .intersection(.deviceIndependentFlagsMask)
            .subtracting([.function, .numericPad])

        if activeJumpMode == .label && handleLabelSearchKey(event, modifiers: modifiers) {
            return
        }

        guard let characters = event.charactersIgnoringModifiers else {
            return
        }

        let character = characters[characters.startIndex]

        let mode = UserSettings.shared.keybindingMode

        // Cancel, if user hits the escape key, or Control-G (Emacs: keyboard-quit).
        if event.keyCode == kVK_Escape || (modifiers, character) == (.control, "g") {
            cancelOperation(self)
            return
        }

        if handleArrowOrPageKey(event, modifiers: modifiers) {
            return
        }

        if modifiers == [.command], let third = third(of: event) {
            mouse.move(toThird: third)
            return
        }

        let isJumpKey = modifiers.isEmpty && characters.count == 1 && event.specialKey == nil &&
            !isReserved(character, or: event.keyCode) && !mode.isCharacterSpecial(character)

        if isJumpKey && (activeJumpMode == .grid || activeJumpMode == .element) {
            guard let tree = currentTree else {
                return
            }

            if let nextNode = (currentNode ?? tree.root).step(by: character) {
                if nextNode.isLeaf , let rect = nextNode.value {
                    mouse.move(to: CGPoint(x: rect.midX, y: rect.midY))
                    flashFeedback(at: rect, duration: 1.4)
                    let target = activeJumpMode == .element ? appDelegate?.elementIndex?.element(at: rect) : nil
                    appDelegate?.updateTypedSequence([])
                    if let target = target {
                        appDelegate?.focusWindow(of: target)
                    }
                    return
                }
                appDelegate?.updateTypedSequence(currentSequence + [character])
            } else {
                // Provide visual feedback: an invalid key (not corresponding to
                // any valid sequence) was just typed by the user.
                flashFeedback(duration: 0.8)
            }
            return
        }

        switch (character, isHoldingDownLeftMouseButton, modifiers) {
        // Scoot is brought to the background before issuing any mouse-related
        // operation (like clicking). If the target window was focused ahead of
        // invoking Scoot, it will regain focus _before_ clicking, which
        // significantly improves reliability. For more context, see
        // <https://github.com/mjrusso/scoot/issues/28>.
        case ("\r", false, []):
            appDelegate?.bringToBackground()
            mouse.click(button: .left)
            return
        case ("\r", false, _), ("[", false, _), ("]", false, _):
            appDelegate?.bringToBackground()

            // Note that if a modifier is being held, it will "pass through" to
            // the corresponding click.
            switch character {
            case "\r":
                mouse.click(button: .left)
            case "[":
                mouse.click(button: .center)
            case "]":
                mouse.click(button: .right)
            default:
                break
            }
            return
        case ("\r", true, _):
            appDelegate?.bringToBackground()
            mouse.notifyDrag(.left)
            mouse.release(.left)
            isHoldingDownLeftMouseButton = false
            return
        case ("=", false, _):
            let jumpMode = activeJumpMode ?? .freestyle
            appDelegate?.bringToBackground()
            usleep(10000)
            mouse.pressDown(.left)
            isHoldingDownLeftMouseButton = true
            // Automatically bring Scoot to the foreground, so the user can
            // continue their drag operation.
            usleep(10000)
            appDelegate?.bringToForeground(using: jumpMode)
            return
        case ("\\", false, _):
            appDelegate?.bringToBackground()
            mouse.doubleClick(button: .left)
            return
        case ("'", false, _):
            mouse.click(button: .left)
            return
        default:
            break
        }

        // By default, we vend to the system directly (by calling `interpretKeyEvents`
        // with the input event). However, in some cases we need to override the
        // system behaviour: for example, Control-A maps to `moveToBeginningOfParagraph`,
        // but `moveToBeginningOfLine` is more appropriate here.

        switch (mode, modifiers, character) {

        case (.emacs, [.shift, .option], "P"), (.vi, [.control, .option], "b"):
            mouse.scroll(.up, stepSize: scrollStep, stepMultiple: largeScrollMultiple)

        case (.emacs, [.shift, .option], "N"), (.vi, [.control, .option], "f"):
            mouse.scroll(.down, stepSize: scrollStep, stepMultiple: largeScrollMultiple)

        case (.emacs, [.shift, .option], "B"), (.vi, [.control, .option], "i"):
            mouse.scroll(.left, stepSize: scrollStep, stepMultiple: largeScrollMultiple)

        case (.emacs, [.shift, .option], "F"), (.vi, [.control, .option], "a"):
            mouse.scroll(.right, stepSize: scrollStep, stepMultiple: largeScrollMultiple)

        case (.emacs, .shift, "P"), (.vi, .control, "b"):
            mouse.scroll(.up, stepSize: scrollStep)

        case (.emacs, .shift, "N"), (.vi, .control, "f"):
            mouse.scroll(.down, stepSize: scrollStep)

        case (.emacs, .shift, "B"), (.vi, .control, "i"):
            mouse.scroll(.left, stepSize: scrollStep)

        case (.emacs, .shift, "F"), (.vi, .control, "a"):
            mouse.scroll(.right, stepSize: scrollStep)

        case (.emacs, .control, "a"):
            // Emacs: move-beginning-of-line
            moveToBeginningOfLine(self)

        case (.emacs, .control, "e"):
            // Emacs: move-end-of-line
            moveToEndOfLine(self)

        case (.emacs, .option, "a"):
            // Emacs: backward-sentence
            moveToBeginningOfParagraph(self)

        case (.emacs, .option, "e"):
            // Emacs: forward-sentence
            moveToEndOfParagraph(self)

        case (.emacs, [.shift, .option], "<"):
            // Emacs: beginning-of-buffer
            moveToBeginningOfDocument(self)

        case (.emacs, [.shift, .option], ">"):
            // Emacs: end-of-buffer
            moveToEndOfDocument(self)

        case (.vi, [], "k"):
            moveUp(self)

        case (.vi, [], "j"):
            moveDown(self)

        case (.vi, [], "h"):
            moveLeft(self)

        case (.vi, [], "l"):
            moveRight(self)

        case (.vi, .control, "k"):
            moveToBeginningOfParagraph(self)

        case (.vi, .control, "j"):
            moveToEndOfParagraph(self)

        case (.vi, .control, "h"):
            moveWordLeft(self)

        case (.vi, .control, "l"):
            moveWordRight(self)

        case (.vi, .shift, "K"):
            moveToBeginningOfDocument(self)

        case (.vi, .shift, "J"):
            moveToEndOfDocument(self)

        case (.vi, .shift, "H"):
            moveToBeginningOfLine(self)

        case (.vi, .shift, "L"):
            moveToEndOfLine(self)

        case (.vi, .shift, "M"):
            centerSelectionInVisibleArea(self)

        // Allow the system to handle the event. We override methods in the
        // NSStandardKeyBindingResponding protocol, to enable many of the default
        // "document shortcuts" [0] that are built in to MacOS.
        //
        // [0]: https://support.apple.com/en-ca/HT201236
        default:
            interpretKeyEvents([event])
        }
    }

    var scrollStep: CGFloat {
        20
    }

    var largeScrollMultiple: CGFloat {
        10
    }

    var largeMoveMultiple: CGFloat {
        numStepsPerCell * 4
    }

    func handleArrowOrPageKey(_ event: NSEvent, modifiers: NSEvent.ModifierFlags) -> Bool {
        if let direction = arrowDirection(of: event) {
            let stepSize = direction == .up || direction == .down ? stepHeight : stepWidth

            switch modifiers {
            case [.control], [.control, .option]:
                mouse.move(direction, stepSize: stepSize, stepMultiple: largeMoveMultiple)
                return true
            case [.option]:
                mouse.move(direction, stepSize: stepSize, stepMultiple: numStepsPerCell)
                return true
            case [.shift]:
                mouse.scroll(direction, stepSize: scrollStep)
                return true
            case [.shift, .option]:
                mouse.scroll(direction, stepSize: scrollStep, stepMultiple: largeScrollMultiple)
                return true
            default:
                return false
            }
        }

        if let direction = pageDirection(of: event) {
            switch modifiers {
            case []:
                mouse.scroll(direction, stepSize: scrollStep)
            case [.option]:
                mouse.scroll(direction, stepSize: scrollStep, stepMultiple: largeScrollMultiple)
            case [.shift]:
                mouse.scroll(direction, stepSize: pageLength(in: direction))
            default:
                return false
            }
            return true
        }

        return false
    }

    private func arrowDirection(of event: NSEvent) -> NSPoint.Direction? {
        switch Int(event.keyCode) {
        case kVK_UpArrow:
            return .up
        case kVK_DownArrow:
            return .down
        case kVK_LeftArrow:
            return .left
        case kVK_RightArrow:
            return .right
        default:
            return nil
        }
    }

    private func third(of event: NSEvent) -> Int? {
        switch Int(event.keyCode) {
        case kVK_ANSI_1, kVK_ANSI_Keypad1:
            return 0
        case kVK_ANSI_2, kVK_ANSI_Keypad2:
            return 1
        case kVK_ANSI_3, kVK_ANSI_Keypad3:
            return 2
        default:
            return nil
        }
    }

    private func pageDirection(of event: NSEvent) -> NSPoint.Direction? {
        switch Int(event.keyCode) {
        case kVK_PageUp:
            return .up
        case kVK_PageDown:
            return .down
        case kVK_Home:
            return .left
        case kVK_End:
            return .right
        default:
            return nil
        }
    }

    private func pageLength(in direction: NSPoint.Direction) -> CGFloat {
        guard let frame = activeScreen?.visibleFrame else {
            return scrollStep * largeScrollMultiple * 4
        }

        let length = direction == .up || direction == .down ? frame.height : frame.width
        return (length * 0.8).rounded()
    }

}
