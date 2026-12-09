import Cocoa

enum SessionMode: Equatable {
    case grid(typed: [Character])
    case element(typed: [Character])
    case freestyle
    case label(query: String)

    init(_ jumpMode: JumpMode) {
        switch jumpMode {
        case .grid:
            self = .grid(typed: [])
        case .element:
            self = .element(typed: [])
        case .freestyle:
            self = .freestyle
        case .label:
            self = .label(query: "")
        }
    }

    var jumpMode: JumpMode {
        switch self {
        case .grid:
            return .grid
        case .element:
            return .element
        case .freestyle:
            return .freestyle
        case .label:
            return .label
        }
    }

    var typed: [Character] {
        switch self {
        case .grid(let typed), .element(let typed):
            return typed
        case .freestyle, .label:
            return []
        }
    }

    var labelQuery: String? {
        guard case .label(let query) = self else {
            return nil
        }
        return query
    }

    var usesElements: Bool {
        switch self {
        case .element, .label:
            return true
        case .grid, .freestyle:
            return false
        }
    }

    func typing(_ typed: [Character]) -> SessionMode {
        switch self {
        case .grid:
            return .grid(typed: typed)
        case .element:
            return .element(typed: typed)
        case .freestyle, .label:
            return self
        }
    }

    func searching(_ query: String) -> SessionMode {
        guard case .label = self else {
            return self
        }
        return .label(query: query)
    }
}

enum PointerButton: Equatable {
    case released
    case held
}

enum SessionState: Equatable {
    case inactive
    case active(SessionMode, PointerButton)

    var mode: SessionMode? {
        guard case .active(let mode, _) = self else {
            return nil
        }
        return mode
    }

    var button: PointerButton {
        guard case .active(_, let button) = self else {
            return .released
        }
        return button
    }

    var isActive: Bool {
        mode != nil
    }
}

struct ElementScan: @unchecked Sendable {
    let searchable: [Accessibility.Element]
    let navigable: [Accessibility.Element]
}

struct ElementIndex {
    let searchable: [Accessibility.Element]
    let navigable: [(element: Accessibility.Element, sequence: String)]
    let tree: Tree<CGRect>

    init(scan: ElementScan, screens: [NSScreen], keys: (Int) -> [Character]) {
        let ordered = screens.flatMap { screen in
            scan.navigable.filter { $0.screen == screen }
        }
        let tree = Tree(candidates: ordered.map { $0.frame }, keys: keys(ordered.count))

        self.searchable = scan.searchable
        self.navigable = Array(zip(ordered, tree.sequences))
        self.tree = tree
    }

    func element(at frame: CGRect) -> Accessibility.Element? {
        navigable.first { $0.element.frame == frame }?.element
    }
}
