import Cocoa
import OSLog

class KeyboardInputWindow: TransparentWindow {

    override func configureWindow() {
        super.configureWindow()

        delegate = self

        makeFirstResponder(self)
    }

    var appDelegate: AppDelegate? {
        NSApp.delegate as? AppDelegate
    }

    let mouse = Mouse()

    var activeJumpMode: JumpMode? {
        appDelegate?.sessionState.mode?.jumpMode
    }

    /// The decision tree enabling grid-based navigation.
    var treeForGridBasedNavigation: Tree<CGRect>!

    private(set) var labelMatches = [Accessibility.Element]()

    private var followedLabelMatch: Accessibility.Element?

    var currentTree: Tree<CGRect>? {
        switch activeJumpMode {
        case .grid?:
            return treeForGridBasedNavigation
        case .element?:
            return appDelegate?.elementIndex?.tree
        case .freestyle?, .label?, nil:
            return nil
        }
    }

    var currentSequence: [Character] {
        appDelegate?.sessionState.mode?.typed ?? []
    }

    var currentNode: Tree<CGRect>.Node? {
        guard let tree = currentTree, !currentSequence.isEmpty else {
            return nil
        }

        var node = tree.root
        for character in currentSequence {
            guard let next = node.step(by: character) else {
                return nil
            }
            node = next
        }
        return node
    }

    var isWalkingDecisionTree: Bool {
        !currentSequence.isEmpty
    }

    var isHoldingDownLeftMouseButton = false

    var physicalClickMonitor: Any?

    var scrollEventMonitor: Any?

    var scrollEventDebounceTimer: Timer?

    var targetCellSize: CGSize {
        let targetSideLength = UserSettings.shared.targetGridCellSideLength
        return CGSize(width: targetSideLength, height: targetSideLength)
    }

    let numStepsPerCell = CGFloat(6.0)

    /// The screen that the mouse cursor is currently on.
    var activeScreen: NSScreen? {
        mouse.currentScreen
    }

    /// The grid corresponding to the screen that the mouse cursor is currently on.
    var activeGrid: Grid? {
        guard let activeScreen = activeScreen else {
            return nil
        }

        return appDelegate?.jumpWindowController(for: activeScreen)?.viewController.grid
    }

    var stepWidth: CGFloat {
        (activeGrid?.cellWidth ?? targetCellSize.width) / numStepsPerCell
    }

    var stepHeight: CGFloat {
        (activeGrid?.cellHeight ?? targetCellSize.height) / numStepsPerCell
    }

    func initializeCoreDataStructuresForGridBasedMovement() {
        guard let jumpWindowControllers = appDelegate?.jumpWindowControllers else {
            return
        }

        OSLog.main.log("Preparing data structures for grid-based nav")

        var data = [(grid: Grid, screenRects: [CGRect])]()

        for jumpWindowController in jumpWindowControllers {
            guard let screen = jumpWindowController.assignedScreen else {
                return
            }

            let grid = Grid(gridSize: screen.visibleFrame.size,
                            targetCellSize: targetCellSize)

            jumpWindowController.viewController.grid = grid

            // All rects, transformed into screen coordinates. (This
            // transformation is needed to account for cases where multiple
            // screens are connected.)
            let screenRects = grid.rects.map {
                CGRect(
                    x: $0.origin.x + screen.visibleFrame.origin.x,
                    y: $0.origin.y + screen.visibleFrame.origin.y,
                    width: $0.width,
                    height: $0.height
                )
            }

            data.append((grid, screenRects))
        }

        let candidates = data.flatMap { $0.screenRects }

        let tree = Tree(
            candidates: candidates,
            keys: determineAvailableKeys(numCandidates: candidates.count)
        )

        for (n, (grid, _)) in data.enumerated() {
            assert(grid.numCells == grid.rects.count,
                   "grid.numCells \(grid.numCells) != grid.rects.count \(grid.rects.count)")

            let startIndex = data[0..<n].reduce(0, { $0 + $1.grid.numCells })
            let endIndex = startIndex + grid.numCells

            let sequences = tree.sequences[startIndex..<endIndex]

            grid.data = Array(sequences)
        }

        assert(tree.sequences.count == candidates.count)

        self.treeForGridBasedNavigation = tree
    }

    func render() {
        let mode = appDelegate?.sessionState.mode
        let index = appDelegate?.elementIndex

        if let query = mode?.labelQuery, let index = index {
            labelMatches = rankedLabelMatches(for: query, in: index.searchable)
        } else {
            labelMatches = []
        }

        appDelegate?.cursorMarker.caption = mode?.labelQuery

        let shownElements = displayedElements(for: mode, in: index)

        appDelegate?.jumpWindowControllers.forEach { controller in
            guard let screen = controller.assignedScreen else {
                return
            }
            controller.viewController.elements = shownElements.filter { $0.element.screen == screen }
        }

        redrawJumpViews()
        followBestLabelMatch()
    }

    private func displayedElements(
        for mode: SessionMode?,
        in index: ElementIndex?
    ) -> [(element: Accessibility.Element, sequence: String)] {
        guard let mode = mode, let index = index else {
            return []
        }

        switch mode {
        case .element:
            return index.navigable
        case .label(let query) where query.trimmingCharacters(in: .whitespaces).isEmpty:
            return index.navigable.compactMap { pair in
                pair.element.label.map { (element: pair.element, sequence: $0) }
            }
        case .label:
            return labelMatches.map { (element: $0, sequence: $0.label ?? "") }
        case .grid, .freestyle:
            return []
        }
    }

    private func followBestLabelMatch() {
        let best = labelMatches.first
        defer {
            followedLabelMatch = best
        }

        guard let best = best, best != followedLabelMatch else {
            return
        }

        mouse.move(to: CGPoint(x: best.frame.midX, y: best.frame.midY))
    }

    func determineAvailableKeys(numCandidates: Int) -> [Character] {

        let keys: [[Character]] = [
            ["a", "s", "d", "f", "j", "k", "l"],
            ["g", "h"],
            ["q", "w", "e", "r", "u", "i", "o", "p"],
            ["t", "y"],
            ["z", "x", "c", "v", "b", "n", "m"],
        ]

        let selectedKeys: [Character]

        switch numCandidates {
        case 0..<80:
            selectedKeys = keys[0] + keys[1]
        case 80..<200:
            selectedKeys = keys[0] + keys[1] + keys[2]
        case 200..<1400:
            selectedKeys = keys[0] + keys[1] + keys[2] + keys[3]
        default:
            selectedKeys = keys.flatMap { $0 }
        }

        return selectedKeys.filter {
            !UserSettings.shared.keybindingMode.isCharacterSpecial($0)
        }

    }

}
