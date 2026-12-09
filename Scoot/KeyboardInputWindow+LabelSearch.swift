import Cocoa
import Carbon.HIToolbox

extension KeyboardInputWindow {

    var labelQuery: String {
        appDelegate?.sessionState.mode?.labelQuery ?? ""
    }

    func handleLabelSearchKey(_ event: NSEvent, modifiers: NSEvent.ModifierFlags) -> Bool {
        switch Int(event.keyCode) {
        case kVK_Escape:
            guard !labelQuery.isEmpty else {
                return false
            }
            appDelegate?.updateLabelQuery("")
            return true
        case kVK_Delete:
            if !labelQuery.isEmpty {
                typeLabelQuery(String(labelQuery.dropLast()))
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

        typeLabelQuery(labelQuery + characters)
        return true
    }

    private func typeLabelQuery(_ query: String) {
        appDelegate?.updateLabelQuery(query)

        if !query.trimmingCharacters(in: .whitespaces).isEmpty && labelMatches.isEmpty {
            flashFeedback(duration: 0.4)
        }
    }

    func rankedLabelMatches(for query: String, in elements: [Accessibility.Element]) -> [Accessibility.Element] {
        let needle = query.trimmingCharacters(in: .whitespaces)

        guard !needle.isEmpty else {
            return []
        }

        let options: String.CompareOptions = [.caseInsensitive, .diacriticInsensitive]
        let cursor = NSEvent.mouseLocation

        let scored: [(element: Accessibility.Element, rank: Int, length: Int, distance: CGFloat)] =
            elements.compactMap { element in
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
