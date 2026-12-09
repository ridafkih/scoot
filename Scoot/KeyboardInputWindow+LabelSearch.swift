import Cocoa
import Carbon.HIToolbox

extension KeyboardInputWindow {

    func handleLabelSearchKey(_ event: NSEvent, modifiers: NSEvent.ModifierFlags) -> Bool {
        switch Int(event.keyCode) {
        case kVK_Escape:
            guard !labelQuery.isEmpty else {
                return false
            }
            updateLabelQuery("")
            return true
        case kVK_Delete:
            if !labelQuery.isEmpty {
                updateLabelQuery(String(labelQuery.dropLast()))
            }
            return true
        case kVK_Return, kVK_ANSI_KeypadEnter, kVK_Tab, kVK_ForwardDelete,
             kVK_UpArrow, kVK_DownArrow, kVK_LeftArrow, kVK_RightArrow:
            return false
        default:
            break
        }

        guard modifiers.isSubset(of: [.shift]),
              let characters = event.characters,
              !characters.isEmpty,
              !characters.unicodeScalars.contains(where: { CharacterSet.controlCharacters.contains($0) }) else {
            return false
        }

        updateLabelQuery(labelQuery + characters)
        return true
    }

    func updateLabelQuery(_ query: String) {
        labelQuery = query
        labelMatches = rankedLabelMatches(for: query)
        appDelegate?.cursorMarker.caption = query

        let shownElements = query.trimmingCharacters(in: .whitespaces).isEmpty
            ? elementsForElementBasedNavigation.filter { $0.label != nil }
            : labelMatches

        appDelegate?.jumpWindowControllers.forEach { controller in
            guard let screen = controller.assignedScreen else {
                return
            }

            controller.viewController.elements = shownElements
                .filter { $0.screen == screen }
                .map { ($0, $0.label ?? "") }
            controller.viewController.redrawElements()
        }

        if let best = labelMatches.first {
            mouse.move(to: CGPoint(x: best.frame.midX, y: best.frame.midY))
        } else if !query.isEmpty {
            flashFeedback(duration: 0.4)
        }
    }

    func rankedLabelMatches(for query: String) -> [Accessibility.Element] {
        let needle = query.trimmingCharacters(in: .whitespaces)

        guard !needle.isEmpty else {
            return []
        }

        let options: String.CompareOptions = [.caseInsensitive, .diacriticInsensitive]
        let cursor = NSEvent.mouseLocation

        let scored: [(element: Accessibility.Element, rank: Int, length: Int, distance: CGFloat)] =
            searchableElements.compactMap { element in
                guard let label = element.label,
                      let range = label.range(of: needle, options: options) else {
                    return nil
                }

                let rank: Int
                if label.compare(needle, options: options) == .orderedSame {
                    rank = 0
                } else if range.lowerBound == label.startIndex {
                    rank = 1
                } else if !label[label.index(before: range.lowerBound)].isLetter,
                          !label[label.index(before: range.lowerBound)].isNumber {
                    rank = 2
                } else {
                    rank = 3
                }

                let distance = hypot(element.frame.midX - cursor.x, element.frame.midY - cursor.y)

                return (element, rank, label.count, distance)
            }

        return scored.sorted {
            ($0.rank, $0.length, $0.distance) < ($1.rank, $1.length, $1.distance)
        }.map { $0.element }
    }

}
