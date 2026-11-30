import Foundation

/// El JSON que Claude Code entrega por stdin a cada hook.
public struct HookEvent: Equatable {
    public var sessionId: String
    public var name: String
    public var cwd: String?
    public var toolName: String?
    public var message: String?
    public var notificationType: String?
    public var source: String?
    public var agentId: String?
    public var isInterrupt: Bool?
    public var error: String?
    /// Resumen de `tool_name` y `tool_input`, listo para mostrar.
    public var activity: String?

    public init(
        sessionId: String,
        name: String,
        cwd: String? = nil,
        toolName: String? = nil,
        message: String? = nil,
        notificationType: String? = nil,
        source: String? = nil,
        agentId: String? = nil,
        isInterrupt: Bool? = nil,
        error: String? = nil,
        activity: String? = nil
    ) {
        self.sessionId = sessionId
        self.name = name
        self.cwd = cwd
        self.toolName = toolName
        self.message = message
        self.notificationType = notificationType
        self.source = source
        self.agentId = agentId
        self.isInterrupt = isInterrupt
        self.error = error
        self.activity = activity
    }

    public static func decode(_ data: Data) -> HookEvent? {
        guard let object = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any],
              let sessionId = object["session_id"] as? String, !sessionId.isEmpty,
              let name = object["hook_event_name"] as? String, !name.isEmpty
        else { return nil }
        // Un campo opcional con otro tipo se ignora; no invalida el evento.
        return HookEvent(
            sessionId: sessionId,
            name: name,
            cwd: object["cwd"] as? String,
            toolName: object["tool_name"] as? String,
            message: object["message"] as? String,
            notificationType: object["notification_type"] as? String,
            source: object["source"] as? String,
            agentId: object["agent_id"] as? String,
            isInterrupt: object["is_interrupt"] as? Bool,
            error: object["error"] as? String,
            activity: ActivitySummary.summarize(
                tool: object["tool_name"] as? String,
                input: object["tool_input"] as? [String: Any] ?? [:])
        )
    }
}
