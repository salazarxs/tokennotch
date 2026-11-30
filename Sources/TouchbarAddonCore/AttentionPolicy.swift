import Foundation

public enum BarAction: Equatable {
    case expand, collapse, none
}

/// Decide cuándo abrir o cerrar la barra sin que el usuario la toque.
public struct AttentionPolicy {
    private var waiting: Set<String> = []
    private var openedAutomatically = false

    public init() {}

    public mutating func update(sessions: [Session], autoExpand: Bool, barVisible: Bool) -> BarAction {
        let current = Set(sessions.filter { $0.state == .waiting }.map(\.id))
        let someoneArrived = !current.subtracting(waiting).isEmpty
        waiting = current

        if someoneArrived && autoExpand && !barVisible {
            openedAutomatically = true
            return .expand
        }
        if current.isEmpty && openedAutomatically {
            openedAutomatically = false
            return barVisible ? .collapse : .none
        }
        return .none
    }

    /// El usuario abrió o cerró la barra: deja de gestionarse sola.
    public mutating func userChangedBar() {
        openedAutomatically = false
    }
}
