import Foundation
import TouchbarAddonCore

private let t0 = Date(timeIntervalSince1970: 1_000_000)

private func event(
    _ name: String,
    tool: String? = nil,
    message: String? = nil,
    type: String? = nil,
    source: String? = nil,
    agent: String? = nil,
    interrupt: Bool? = nil,
    error: String? = nil,
    cwd: String? = "/Users/x/code/tardon"
) -> HookEvent {
    HookEvent(
        sessionId: "s1", name: name, cwd: cwd, toolName: tool, message: message,
        notificationType: type, source: source, agentId: agent, isInterrupt: interrupt, error: error
    )
}

/// Aplica una secuencia de eventos partiendo de `start`.
private func run(_ events: [HookEvent], from start: Session? = nil) -> Session? {
    events.reduce(start) { SessionReducer.reduce($0, $1, now: t0) }
}

func reducerChecks() {
    check("decode lee los campos del JSON del hook") {
        let json = """
        {"session_id":"abc","hook_event_name":"Notification","cwd":"/tmp/p","message":"hola",
         "notification_type":"permission_prompt","agent_id":"a1","tool_name":"Bash","source":"startup",
         "is_interrupt":true,"error":"boom","tool_input":{"command":"ls"}}
        """
        let e = try require(HookEvent.decode(Data(json.utf8)))
        expectEqual(e, HookEvent(
            sessionId: "abc", name: "Notification", cwd: "/tmp/p", toolName: "Bash", message: "hola",
            notificationType: "permission_prompt", source: "startup", agentId: "a1", isInterrupt: true, error: "boom",
            activity: "Bash: ls"
        ))
    }

    check("decode tolera campos opcionales con tipos inesperados") {
        let json = #"{"session_id":"abc","hook_event_name":"StopFailure","error":{"code":1}}"#
        let e = try require(HookEvent.decode(Data(json.utf8)))
        expectEqual(e.name, "StopFailure")
        expectEqual(e.error, nil)
    }

    check("decode rechaza JSON sin session_id, vacío o corrupto") {
        expectEqual(HookEvent.decode(Data(#"{"hook_event_name":"Stop"}"#.utf8)), nil)
        expectEqual(HookEvent.decode(Data(#"{"session_id":"","hook_event_name":"Stop"}"#.utf8)), nil)
        expectEqual(HookEvent.decode(Data("no es json".utf8)), nil)
        expectEqual(HookEvent.decode(Data()), nil)
    }

    check("SessionStart crea una sesión inactiva con proyecto y terminal") {
        let env = HookEnvironment(terminal: "Apple_Terminal", bundleId: "com.apple.Terminal")
        let s = try require(SessionReducer.reduce(nil, event("SessionStart", source: "startup"), environment: env, now: t0))
        expectEqual(s, Session(
            id: "s1", state: .idle, cwd: "/Users/x/code/tardon", project: "tardon",
            terminal: "Apple_Terminal", bundleId: "com.apple.Terminal", updatedAt: t0
        ))
    }

    check("un evento de una sesión desconocida la crea") {
        let s = try require(run([event("UserPromptSubmit")]))
        expectEqual(s.state, .working)
        expectEqual(s.project, "tardon")
    }

    check("sin cwd el proyecto queda como ?") {
        expectEqual(run([event("UserPromptSubmit", cwd: nil)])?.project, "?")
    }

    check("un cd posterior no renombra el proyecto") {
        let s = run([event("SessionStart"), event("PreToolUse", tool: "Bash", cwd: "/tmp/otro")])
        expectEqual(s?.project, "tardon")
    }

    check("un entorno vacío no borra la terminal conocida") {
        let env = HookEnvironment(terminal: "iTerm.app", bundleId: nil)
        let first = SessionReducer.reduce(nil, event("SessionStart"), environment: env, now: t0)
        expectEqual(run([event("Stop")], from: first)?.terminal, "iTerm.app")
    }

    check("PreToolUse deja trabajando con el nombre de la herramienta") {
        let s = run([event("PreToolUse", tool: "Bash")])
        expectEqual(s?.state, .working)
        expectEqual(s?.detail, "Bash")
    }

    check("PreToolUse de AskUserQuestion o ExitPlanMode es una espera") {
        expectEqual(run([event("PreToolUse", tool: "AskUserQuestion")])?.state, .waiting)
        expectEqual(run([event("PreToolUse", tool: "ExitPlanMode")])?.state, .waiting)
        expectEqual(run([event("PreToolUse", tool: "AskUserQuestion"),
                         event("PostToolUse", tool: "AskUserQuestion")])?.state, .working)
    }

    check("PermissionRequest espera y PostToolUse de esa herramienta vuelve a trabajar") {
        let waiting = run([event("PreToolUse", tool: "Bash"), event("PermissionRequest", tool: "Bash")])
        expectEqual(waiting?.state, .waiting)
        expectEqual(waiting?.detail, "Bash")
        expectEqual(run([event("PostToolUse", tool: "Bash")], from: waiting)?.state, .working)
    }

    check("el fin de otra herramienta en paralelo no borra la espera") {
        let s = run([event("PermissionRequest", tool: "Bash"), event("PostToolUse", tool: "Read")])
        expectEqual(s?.state, .waiting)
    }

    check("la actividad de un subagente no borra la espera del hilo principal") {
        let s = run([
            event("PermissionRequest", tool: "Bash"),
            event("PreToolUse", tool: "Bash", agent: "sub"),
            event("PostToolUse", tool: "Bash", agent: "sub"),
        ])
        expectEqual(s?.state, .waiting)
    }

    check("tras un rechazo, la siguiente herramienta del mismo agente vuelve a trabajar") {
        let s = run([event("PermissionRequest", tool: "Bash"), event("PreToolUse", tool: "Read")])
        expectEqual(s?.state, .working)
        expectEqual(s?.pending, nil)
    }

    check("PostToolUseFailure sigue trabajando, salvo interrupción") {
        expectEqual(run([event("PostToolUseFailure", tool: "Bash")])?.state, .working)
        let s = run([event("PreToolUse", tool: "Bash"), event("PostToolUseFailure", tool: "Bash", interrupt: true)])
        expectEqual(s?.state, .idle)
        expectEqual(s?.detail, nil)
    }

    check("Notification de permiso espera con el mensaje") {
        let s = run([event("PreToolUse", tool: "Bash"),
                     event("Notification", message: "Claude needs your permission", type: "permission_prompt")])
        expectEqual(s?.state, .waiting)
        expectEqual(s?.detail, "Claude needs your permission")
    }

    check("el aviso tardío de permiso conserva el nombre de la herramienta") {
        let s = run([event("PermissionRequest", tool: "Bash"),
                     event("Notification", message: "Claude needs your permission", type: "permission_prompt")])
        expectEqual(s?.state, .waiting)
        expectEqual(s?.detail, "Bash")
    }

    check("sin PermissionRequest, cualquier PostToolUse limpia la espera") {
        let s = run([event("Notification", type: "permission_prompt"), event("PostToolUse", tool: "Bash")])
        expectEqual(s?.state, .working)
    }

    check("Notification sin tipo también pide atención") {
        expectEqual(run([event("Notification", message: "Claude needs your permission")])?.state, .waiting)
    }

    check("los avisos informativos no cambian el estado") {
        for type in ["auth_success", "agent_completed", "plugin_notification"] {
            let s = run([event("UserPromptSubmit"), event("Notification", type: type)])
            expectEqual(s?.state, .working)
        }
    }

    check("responder una elicitación vuelve a trabajar") {
        let s = run([event("Notification", type: "elicitation_dialog"),
                     event("Notification", type: "elicitation_response")])
        expectEqual(s?.state, .working)
    }

    check("idle_prompt conserva done") {
        expectEqual(run([event("Stop"), event("Notification", type: "idle_prompt")])?.state, .done)
        expectEqual(run([event("Stop"),
                         event("Notification", message: "Claude is waiting for your input")])?.state, .done)
    }

    check("idle_prompt tras una interrupción sin Stop deja la sesión inactiva") {
        expectEqual(run([event("UserPromptSubmit"), event("Notification", type: "idle_prompt")])?.state, .idle)
    }

    check("idle_prompt respeta un permiso pendiente") {
        let s = run([event("PermissionRequest", tool: "Bash"), event("Notification", type: "idle_prompt")])
        expectEqual(s?.state, .waiting)
    }

    check("Stop termina y limpia detalle y pendiente") {
        let s = run([event("PermissionRequest", tool: "Bash"), event("Stop")])
        expectEqual(s?.state, .done)
        expectEqual(s?.detail, nil)
        expectEqual(s?.pending, nil)
    }

    check("StopFailure pide atención con el error") {
        let s = run([event("UserPromptSubmit"), event("StopFailure", error: "rate_limit")])
        expectEqual(s?.state, .waiting)
        expectEqual(s?.detail, "Error: rate_limit")
    }

    check("SessionStart por compactación conserva el estado") {
        let s = run([event("UserPromptSubmit"), event("SessionStart", source: "compact")])
        expectEqual(s?.state, .working)
    }

    check("SessionStart por resume deja la sesión inactiva") {
        let s = run([event("Stop"), event("SessionStart", source: "resume")])
        expectEqual(s?.state, .idle)
    }

    check("SessionEnd borra la sesión") {
        expectEqual(run([event("UserPromptSubmit"), event("SessionEnd")]), nil)
    }

    check("un evento no registrado no crea ni cambia sesiones") {
        expectEqual(run([event("PreCompact")]), nil)
        let s = run([event("Stop")])
        expectEqual(run([event("PreCompact")], from: s), s)
    }
}
