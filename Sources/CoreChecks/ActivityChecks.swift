import Foundation
import TouchbarAddonCore

private let t0 = Date(timeIntervalSince1970: 1_000_000)

private func summary(_ tool: String?, _ input: [String: Any] = [:]) -> String? {
    ActivitySummary.summarize(tool: tool, input: input)
}

private func decoded(_ json: String) throws -> HookEvent {
    try require(HookEvent.decode(Data(json.utf8)))
}

private func apply(_ events: [HookEvent], at date: Date = t0, from start: Session? = nil) -> Session? {
    events.reduce(start) { SessionReducer.reduce($0, $1, now: date) }
}

private func hook(_ name: String, tool: String? = nil, activity: String? = nil,
                  source: String? = nil, agent: String? = nil) -> HookEvent {
    HookEvent(sessionId: "s1", name: name, cwd: "/tmp/p", toolName: tool,
              source: source, agentId: agent, activity: activity)
}

func activityChecks() {
    check("resume cada herramienta con lo más útil de su entrada") {
        expectEqual(summary("Bash", ["command": "swift build"]), "Bash: swift build")
        expectEqual(summary("Edit", ["file_path": "/a/b/main.swift"]), "Edit: main.swift")
        expectEqual(summary("Write", ["file_path": "/a/b/notas.md"]), "Write: notas.md")
        expectEqual(summary("Read", ["file_path": "/a/b/x.json"]), "Read: x.json")
        expectEqual(summary("NotebookEdit", ["notebook_path": "/a/n.ipynb"]), "NotebookEdit: n.ipynb")
        expectEqual(summary("Grep", ["pattern": "foo.*bar"]), "Grep: foo.*bar")
        expectEqual(summary("Glob", ["pattern": "**/*.swift"]), "Glob: **/*.swift")
        expectEqual(summary("Agent", ["description": "Revisar diseño"]), "Agent: Revisar diseño")
        expectEqual(summary("Task", ["description": "Explorar"]), "Task: Explorar")
        expectEqual(summary("WebFetch", ["url": "https://code.claude.com/docs/x?q=secreto"]),
                    "WebFetch: code.claude.com")
        expectEqual(summary("mcp__claude_ai_Gmail__search", ["q": "x"]), "claude_ai_Gmail: search")
    }

    check("sin datos útiles queda el nombre de la herramienta") {
        expectEqual(summary("Bash"), "Bash")
        expectEqual(summary("Edit", ["file_path": 7]), "Edit")
        expectEqual(summary("Bash", ["command": "   \n "]), "Bash")
        expectEqual(summary("Rara", ["x": "y"]), "Rara")
        expectEqual(summary(nil), nil)
        expectEqual(summary(""), nil)
    }

    check("el resumen junta líneas y se corta en 40 caracteres") {
        expectEqual(summary("Bash", ["command": "cd /tmp &&\n\n   ls   -la"]), "Bash: cd /tmp && ls -la")
        let long = try require(summary("Bash", ["command": String(repeating: "a", count: 200)]))
        expectEqual(long.count, 40)
        expectEqual(long.hasSuffix("…"), true)
    }

    check("decode calcula la actividad desde tool_input") {
        let e = try decoded(#"{"session_id":"s","hook_event_name":"PreToolUse","tool_name":"Bash","tool_input":{"command":"ls"}}"#)
        expectEqual(e.activity, "Bash: ls")
        expectEqual(try decoded(#"{"session_id":"s","hook_event_name":"Stop"}"#).activity, nil)
        expectEqual(try decoded(#"{"session_id":"s","hook_event_name":"PreToolUse","tool_name":"Read","tool_input":"roto"}"#).activity, "Read")
    }

    check("UserPromptSubmit marca el inicio del turno y SessionStart lo borra") {
        let working = try require(apply([hook("UserPromptSubmit")]))
        expectEqual(working.turnStartedAt, t0)
        let later = try require(apply([hook("PreToolUse", tool: "Bash")], at: t0 + 30, from: working))
        expectEqual(later.turnStartedAt, t0)
        let compacted = try require(apply([hook("SessionStart", source: "compact")], at: t0 + 40, from: later))
        expectEqual(compacted.turnStartedAt, t0)
        let restarted = try require(apply([hook("SessionStart", source: "resume")], at: t0 + 50, from: later))
        expectEqual(restarted.turnStartedAt, nil)
        expectEqual(restarted.activity, nil)
    }

    check("la actividad aparece al empezar la herramienta y se limpia al terminar") {
        let running = try require(apply([hook("UserPromptSubmit"),
                                         hook("PreToolUse", tool: "Bash", activity: "Bash: ls")]))
        expectEqual(running.activity, "Bash: ls")
        let after = try require(apply([hook("PostToolUse", tool: "Bash", activity: "Bash: ls")], from: running))
        expectEqual(after.activity, nil)
        expectEqual(after.detail, "Bash")
    }

    check("un permiso conserva la actividad aunque otro subagente siga trabajando") {
        let waiting = try require(apply([hook("PermissionRequest", tool: "Bash", activity: "Bash: rm x")]))
        expectEqual(waiting.activity, "Bash: rm x")
        let other = try require(apply([hook("PreToolUse", tool: "Read", activity: "Read: a", agent: "sub")], from: waiting))
        expectEqual(other.activity, "Bash: rm x")
        let stopped = try require(apply([hook("Stop")], from: other))
        expectEqual(stopped.activity, nil)
    }

    check("finishedAt marca el Stop y los avisos posteriores no lo mueven") {
        let done = try require(apply([hook("UserPromptSubmit"), hook("Stop")]))
        expectEqual(done.finishedAt, t0)
        let idlePrompt = HookEvent(sessionId: "s1", name: "Notification", notificationType: "idle_prompt")
        let later = try require(apply([idlePrompt], at: t0 + 60, from: done))
        expectEqual(later.state, .done)
        expectEqual(later.finishedAt, t0)
        expectEqual(apply([hook("UserPromptSubmit")], at: t0 + 90, from: later)?.finishedAt, nil)
    }

    check("los archivos de sesión antiguos se siguen leyendo") {
        let old = #"{"id":"s","state":"done","cwd":"/x","project":"x","updatedAt":1}"#
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .secondsSince1970
        let session = try decoder.decode(Session.self, from: Data(old.utf8))
        expectEqual(session.activity, nil)
        expectEqual(session.turnStartedAt, nil)
    }

    check("el verbo es estable por sesión, cambia cada 4 s y recorre la lista") {
        let a = Whimsy.verb(seed: "abc", at: t0)
        expectEqual(Whimsy.verb(seed: "abc", at: t0 + 1), a)
        expectEqual(Whimsy.verb(seed: "abc", at: t0 + 4) == a, false)
        let all = Set((0..<Whimsy.verbs.count).map { Whimsy.verb(seed: "abc", at: t0 + Double($0 * 4)) })
        expectEqual(all, Set(Whimsy.verbs))
        expectEqual(Whimsy.verbs.contains("Cocinando"), true)
        // La semilla depende del id y no del proceso.
        expectEqual(Whimsy.verb(seed: "a", at: Date(timeIntervalSince1970: 0)),
                    Whimsy.verbs[97 % Whimsy.verbs.count])
    }

    check("el tiempo transcurrido se abrevia") {
        expectEqual(Elapsed.format(-3), "0s")
        expectEqual(Elapsed.format(45.9), "45s")
        expectEqual(Elapsed.format(65), "1m05s")
        expectEqual(Elapsed.format(72), "1m12s")
        expectEqual(Elapsed.format(3600 + 3 * 60 + 59), "1h03m")
    }
}
