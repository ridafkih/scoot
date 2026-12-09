import Cocoa

class ElementView: NSView {

    weak var viewController: JumpViewController!

    func redraw() {
        setNeedsDisplay(bounds)
    }

    override func draw(_ dirtyRect: NSRect) {
        super.draw(dirtyRect)

        guard let elements = viewController?.elements else {
            return
        }

        guard let ctx = NSGraphicsContext.current else {
            return
        }

        if let inputWindow = viewController.keyboardInputWindow, inputWindow.activeJumpMode == .label {
            drawLabelMatches(elements, query: inputWindow.labelQuery, best: inputWindow.labelMatches.first)
            return
        }

        ctx.cgContext.setFillColor(
            NSColor.black.withAlphaComponent(
                viewController.elementBackgroundAlphaComponent
            ).cgColor)

        for (element, _) in elements {
            ctx.cgContext.fill(element.windowRect)
        }

        let fontSize = UserSettings.shared.elementViewFontSize
        let font = NSFont.monospacedSystemFont(ofSize: fontSize, weight: .medium)

        let paragraphStyle = NSMutableParagraphStyle()
        paragraphStyle.alignment = .center

        let foregroundColor = UserSettings.shared.primaryColor.withAlphaComponent(
            viewController.elementLabelAlphaComponent
        )

        let backgroundColor = NSColor.black.withAlphaComponent(
            viewController.elementLabelBackgroundAlphaComponent
        )

        let attrs: [NSAttributedString.Key: Any] = [
            .font: font,
            .foregroundColor: foregroundColor,
            .backgroundColor: backgroundColor,
            .paragraphStyle: paragraphStyle,
        ]

        let currentSequence = String(viewController.keyboardInputWindow?.currentSequence ?? [])

        for (element, sequence) in elements {
            let rect = element.windowRect

            let text = sequence
            let string = NSMutableAttributedString(string: text)

            string.addAttributes(attrs, range: NSRange(text.startIndex..., in: text))

            if !currentSequence.isEmpty {
                if let range = text.range(of: currentSequence),
                   text.distance(from: text.startIndex, to: range.lowerBound) == 0  {
                    string.addAttribute(.foregroundColor,
                                        value: foregroundColor.withAlphaComponent(0.5),
                                        range: NSRange(range, in: text))
                } else {
                    string.addAttribute(.foregroundColor,
                                        value: foregroundColor.withAlphaComponent(0.1),
                                        range: NSRange(text.startIndex..., in: text))
                }
            }

            let boundingRect = string.boundingRect(
                with: rect.size,
                options: .usesLineFragmentOrigin
            ).integral

            let textHeight = boundingRect.height

            let padding = CGSize(width: 18.0, height: 18.0)

            let y = rect.origin.y - rect.height + (0.4 * textHeight) - padding.height

            string.draw(
                with: CGRect(
                    origin: CGPoint(
                        x: rect.origin.x - (padding.width / 2),
                        y: max(y, self.frame.minY)
                    ),
                    size: rect.size + padding
                ),
                options: .usesLineFragmentOrigin,
                context: nil
            )

        }

    }

    private func drawLabelMatches(
        _ elements: [(element: Accessibility.Element, sequence: String)],
        query: String,
        best: Accessibility.Element?
    ) {
        let font = NSFont.systemFont(ofSize: UserSettings.shared.elementViewFontSize, weight: .medium)
        let primaryColor = UserSettings.shared.primaryColor
        let options: String.CompareOptions = [.caseInsensitive, .diacriticInsensitive]
        let needle = query.trimmingCharacters(in: .whitespaces)
        let padding = CGSize(width: 6, height: 3)

        for (element, label) in elements {
            let isBest = element == best
            let text = label.count > 60 ? String(label.prefix(59)) + "…" : label

            let string = NSMutableAttributedString(string: text, attributes: [
                .font: font,
                .foregroundColor: primaryColor.withAlphaComponent(isBest ? 0.8 : 0.5),
            ])

            if !needle.isEmpty, let range = text.range(of: needle, options: options) {
                string.addAttribute(.foregroundColor, value: primaryColor, range: NSRange(range, in: text))
            }

            let textSize = string.size()
            let rect = element.windowRect
            let pill = CGRect(
                x: rect.midX - textSize.width / 2 - padding.width,
                y: rect.midY - textSize.height / 2 - padding.height,
                width: textSize.width + padding.width * 2,
                height: textSize.height + padding.height * 2
            ).integral

            let background = NSBezierPath(roundedRect: pill, xRadius: 4, yRadius: 4)
            NSColor.black.withAlphaComponent(viewController.elementLabelBackgroundAlphaComponent).setFill()
            background.fill()

            if isBest {
                NSColor.controlAccentColor.setStroke()
                background.lineWidth = 2
                background.stroke()
            }

            string.draw(at: CGPoint(x: pill.minX + padding.width, y: pill.minY + padding.height))
        }
    }

}
