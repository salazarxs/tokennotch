import Foundation

/// Lo que resume el botón fijo de la Control Strip.
public struct Summary: Equatable {
    public var state: SessionState?
    public var count: Int

    public init(state: SessionState?, count: Int) {
        self.state = state
        self.count = count
    }
}

public enum Aggregate {
    /// Sesiones a mostrar, la más urgente primero. `hideAfterMinutes <= 0` no oculta ninguna.
    public static func visible(_ sessions: [Session], hideAfterMinutes: Int, now: Date = Date()) -> [Session] {
        sessions
            .filter { hideAfterMinutes <= 0 || now.timeIntervalSince($0.updatedAt) <= Double(hideAfterMinutes) * 60 }
            .sorted {
                let (left, right) = (priority($0.state), priority($1.state))
                return left != right ? left > right : $0.updatedAt > $1.updatedAt
            }
    }

    public static func summary(_ sessions: [Session]) -> Summary {
        let top = sessions.map(\.state).max { priority($0) < priority($1) }
        return Summary(state: top, count: sessions.filter { $0.state == top }.count)
    }

    private static func priority(_ state: SessionState) -> Int {
        switch state {
        case .waiting: return 3
        case .working: return 2
        case .done: return 1
        case .idle: return 0
        }
    }
}
