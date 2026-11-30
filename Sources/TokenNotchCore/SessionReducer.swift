import Foundation

public enum SessionReducer {
    private static let handledEvents: Set<String> = [
        "SessionStart", "UserPromptSubmit", "PreToolUse", "PermissionRequest",
        "PostToolUse", "PostToolUseFailure", "Notification", "Stop", "StopFailure",
    ]
    /// Herramientas que detienen a Claude hasta que el usuario responda.
    private static let questionTools: Set<String> = ["AskUserQuestion", "ExitPlanMode"]
    private static let attentionNotifications: Set<String> = [
        "permission_prompt", "elicitation_dialog", "elicitation_url_dialog", "agent_needs_input",
    ]
    private static let answeredNotifications: Set<String> = [
        "elicitation_complete", "elicitation_response",
    ]

    /// Devuelve la sesión resultante, o `nil` si hay que borrarla.
    public static func reduce(
        _ current: Session?,
        _ event: HookEvent,
        environment: HookEnvironment = HookEnvironment(),
        now: Date = Date()
    ) -> Session? {
        if event.name == "SessionEnd" { return nil }
        guard handledEvents.contains(event.name) else { return current }

        var session = current ?? newSession(for: event)
        session.terminal = environment.terminal ?? session.terminal
        session.bundleId = environment.bundleId ?? session.bundleId
        session.updatedAt = now

        switch event.name {
        case "SessionStart":
            // La compactación ocurre a mitad de un turno: no cambia el estado.
            if event.source == "compact" { break }
            if let cwd = event.cwd { session.cwd = cwd }
            set(&session, .idle)
            session.turnStartedAt = nil
        case "UserPromptSubmit":
            set(&session, .working)
            session.turnStartedAt = now
        case "PreToolUse":
            // Un subagente que sigue trabajando no responde el permiso de otro.
            if let pending = session.pending, pending.agentId != event.agentId { break }
            if let tool = event.toolName, questionTools.contains(tool) {
                wait(&session, detail: tool, for: event)
            } else {
                set(&session, .working, detail: event.toolName)
                session.activity = event.activity
            }
        case "PermissionRequest":
            wait(&session, detail: event.toolName, for: event)
        case "PostToolUse", "PostToolUseFailure":
            if event.isInterrupt == true {
                set(&session, .idle)
            } else if let pending = session.pending,
                      pending.agentId != event.agentId || pending.tool != event.toolName {
                break
            } else {
                set(&session, .working, detail: event.toolName)
            }
        case "Notification":
            notify(&session, event)
        case "Stop":
            set(&session, .done)
            session.finishedAt = now
        case "StopFailure":
            // Un error de API detiene el turno sin `Stop`: hay que mirarlo.
            set(&session, .waiting, detail: "Error: \(event.error ?? "API")")
        default:
            break
        }
        return session
    }

    private static func notify(_ session: inout Session, _ event: HookEvent) {
        let type = event.notificationType
        let isIdlePrompt = type == "idle_prompt"
            || (type == nil && event.message?.contains("waiting for your input") == true)

        if isIdlePrompt {
            // Claude ya no está respondiendo. Nunca levanta atención.
            if session.pending == nil && session.state != .done { set(&session, .idle) }
        } else if type.map(attentionNotifications.contains) ?? true {
            session.state = .waiting
            // Con un permiso pendiente ya se conoce la herramienta: es más útil que el mensaje.
            if session.pending == nil { session.detail = event.message ?? session.detail }
        } else if let type, answeredNotifications.contains(type), session.state == .waiting {
            set(&session, .working)
        }
    }

    private static func newSession(for event: HookEvent) -> Session {
        let cwd = event.cwd ?? ""
        let folder = (cwd as NSString).lastPathComponent
        return Session(id: event.sessionId, cwd: cwd, project: folder.isEmpty ? "?" : folder)
    }

    private static func set(_ session: inout Session, _ state: SessionState, detail: String? = nil) {
        session.state = state
        session.detail = detail
        session.pending = nil
        session.activity = nil
        session.finishedAt = nil
    }

    private static func wait(_ session: inout Session, detail: String?, for event: HookEvent) {
        session.state = .waiting
        session.detail = detail
        session.activity = event.activity
        session.pending = PendingRequest(tool: event.toolName, agentId: event.agentId)
    }
}
