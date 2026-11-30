import Foundation

public enum SessionState: String, Codable {
    case idle, working, waiting, done
}

/// El permiso o la pregunta que tiene detenida a la sesión. Sirve para que
/// los eventos de otras herramientas o subagentes no borren el estado `waiting`.
public struct PendingRequest: Codable, Equatable {
    public var tool: String?
    public var agentId: String?

    public init(tool: String?, agentId: String?) {
        self.tool = tool
        self.agentId = agentId
    }
}

/// Datos de la terminal que el hook lee de su entorno.
public struct HookEnvironment: Equatable {
    public var terminal: String?
    public var bundleId: String?

    public init(terminal: String? = nil, bundleId: String? = nil) {
        self.terminal = terminal
        self.bundleId = bundleId
    }

    public init(variables: [String: String]) {
        self.init(
            terminal: variables["TERM_PROGRAM"],
            bundleId: variables["__CFBundleIdentifier"]
        )
    }
}

public struct Session: Codable, Equatable {
    public var id: String
    public var state: SessionState
    public var cwd: String
    public var project: String
    public var detail: String?
    public var terminal: String?
    public var bundleId: String?
    public var pending: PendingRequest?
    public var updatedAt: Date
    /// La herramienta en curso (o la que espera permiso). `nil`: está pensando.
    public var activity: String?
    public var turnStartedAt: Date?
    /// Cuándo terminó el último turno (para el salto del personaje).
    public var finishedAt: Date?

    public init(
        id: String,
        state: SessionState = .idle,
        cwd: String = "",
        project: String = "?",
        detail: String? = nil,
        terminal: String? = nil,
        bundleId: String? = nil,
        pending: PendingRequest? = nil,
        updatedAt: Date = Date(),
        activity: String? = nil,
        turnStartedAt: Date? = nil,
        finishedAt: Date? = nil
    ) {
        self.id = id
        self.state = state
        self.cwd = cwd
        self.project = project
        self.detail = detail
        self.terminal = terminal
        self.bundleId = bundleId
        self.pending = pending
        self.updatedAt = updatedAt
        self.activity = activity
        self.turnStartedAt = turnStartedAt
        self.finishedAt = finishedAt
    }
}
