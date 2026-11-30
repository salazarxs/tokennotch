import Foundation

/// Qué sesión refleja el botón de la barra de menú.
public struct PinnedSession {
    public private(set) var id: String?

    public init() {}

    public mutating func toggle(_ other: String) {
        id = id == other ? nil : other
    }

    /// La fijada si sigue; si no, la más urgente. `visible` viene ordenada por urgencia.
    public mutating func shown(_ visible: [Session]) -> Session? {
        if let session = visible.first(where: { $0.id == id }) { return session }
        id = nil
        return visible.first
    }
}

/// El texto y el estado del botón de la barra de menú.
public struct MenuBarState: Equatable {
    public var title: String
    public var isWaiting: Bool
    public var isStale: Bool

    public static func make(shown: Session?, visible: [Session], limits: Limits,
                            usage: [String: SessionUsage], metric: TrayMetric, now: Date) -> MenuBarState {
        let percent = TrayText.percent(metric, limits: limits, usage: shown.flatMap { usage[$0.id] }, now: now)
        let otherWaiting = visible.contains { $0.state == .waiting && $0.id != shown?.id }
        return MenuBarState(
            title: [percent?.text, otherWaiting ? "⚠" : nil].compactMap { $0 }.joined(separator: " "),
            isWaiting: shown?.state == .waiting,
            isStale: percent?.isStale == true)
    }
}

/// Una sesión en el panel.
public struct PanelRow: Equatable {
    public var id: String
    public var project: String
    public var state: SessionState
    public var activity: String
    public var context: String
    public var isPinned: Bool

    public init(id: String, project: String, state: SessionState, activity: String,
                context: String, isPinned: Bool) {
        self.id = id
        self.project = project
        self.state = state
        self.activity = activity
        self.context = context
        self.isPinned = isPinned
    }
}

/// Una barra de límite en el panel.
public struct LimitRow: Equatable {
    public var name: String
    /// De 0 a 1. `nil` si no hay dato vigente.
    public var fraction: Double?
    public var percent: String
    public var reset: String
    public var isStale: Bool

    public init(name: String, fraction: Double?, percent: String, reset: String, isStale: Bool) {
        self.name = name
        self.fraction = fraction
        self.percent = percent
        self.reset = reset
        self.isStale = isStale
    }
}

public enum PanelModel {
    /// Primero las que esperan; el resto por proyecto, para que no salten al hacer clic.
    public static func rows(_ sessions: [Session], usage: [String: SessionUsage], pinned: String?,
                            showToolName: Bool, now: Date) -> [PanelRow] {
        func key(_ session: Session) -> (Int, String, String) {
            (session.state == .waiting ? 0 : 1, session.project, session.id)
        }
        return sessions.sorted { key($0) < key($1) }.map { session in
            PanelRow(id: session.id, project: session.project, state: session.state,
                     activity: BarText.activity(session, now: now, showToolName: showToolName),
                     context: BarText.context(usage[session.id], showSize: true),
                     isPinned: session.id == pinned)
        }
    }

    public static func limits(_ limits: Limits, now: Date, timeZone: TimeZone = .current) -> [LimitRow] {
        [("Sesión", limits.fiveHour), ("Semana", limits.sevenDay)].map { name, window in
            guard let window, !window.isExpired(at: now) else {
                return LimitRow(name: name, fraction: nil, percent: "—", reset: "", isStale: false)
            }
            return LimitRow(
                name: name,
                fraction: min(max(window.usedPercentage / 100, 0), 1),
                percent: PercentText.format(window.usedPercentage),
                reset: window.resetsAt.map { BarText.reset($0, now: now, timeZone: timeZone) } ?? "",
                isStale: window.isStale(at: now))
        }
    }

    /// Explica las rayas cuando no hay ninguna cifra vigente.
    public static func note(_ limits: Limits, now: Date) -> String? {
        let current = [limits.fiveHour, limits.sevenDay].contains { $0?.isExpired(at: now) == false }
        return current ? nil : "Sin datos de uso todavía"
    }
}
