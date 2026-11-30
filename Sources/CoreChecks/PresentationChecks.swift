import Foundation
import TouchbarAddonCore

private let now = Date(timeIntervalSince1970: 2_000_000)

private func session(_ id: String, _ state: SessionState, minutesAgo: Double = 0, detail: String? = nil) -> Session {
    Session(id: id, state: state, project: "tardon", detail: detail,
            updatedAt: now.addingTimeInterval(-minutesAgo * 60))
}

func presentationChecks() {
    check("sin sesiones el resumen está vacío") {
        expectEqual(Aggregate.summary([]), Summary(state: nil, count: 0))
    }

    check("el resumen prioriza espera, trabajo, listo e inactiva y cuenta ese estado") {
        let idle = session("i", .idle), done = session("d", .done)
        let work = session("w", .working), wait1 = session("a", .waiting), wait2 = session("b", .waiting)
        expectEqual(Aggregate.summary([idle]), Summary(state: .idle, count: 1))
        expectEqual(Aggregate.summary([idle, done]), Summary(state: .done, count: 1))
        expectEqual(Aggregate.summary([done, work, idle]), Summary(state: .working, count: 1))
        expectEqual(Aggregate.summary([work, wait1, done, wait2]), Summary(state: .waiting, count: 2))
    }

    check("visible ordena por prioridad y luego por la más reciente") {
        let list = [session("viejo", .done, minutesAgo: 5), session("espera", .waiting, minutesAgo: 9),
                    session("nuevo", .done, minutesAgo: 1)]
        expectEqual(Aggregate.visible(list, hideAfterMinutes: 720, now: now).map(\.id), ["espera", "nuevo", "viejo"])
    }

    check("visible oculta las sesiones sin eventos recientes") {
        let list = [session("a", .working, minutesAgo: 61), session("b", .done, minutesAgo: 59)]
        expectEqual(Aggregate.visible(list, hideAfterMinutes: 60, now: now).map(\.id), ["b"])
        expectEqual(Aggregate.visible(list, hideAfterMinutes: 0, now: now).count, 2)
    }

    check("una espera nueva abre la barra una sola vez") {
        var policy = AttentionPolicy()
        let waiting = [session("a", .waiting)]
        expectEqual(policy.update(sessions: waiting, autoExpand: true, barVisible: false), .expand)
        expectEqual(policy.update(sessions: waiting, autoExpand: true, barVisible: true), .none)
        expectEqual(policy.update(sessions: waiting, autoExpand: true, barVisible: false), .none)
    }

    check("la barra abierta sola se cierra cuando nada espera") {
        var policy = AttentionPolicy()
        _ = policy.update(sessions: [session("a", .waiting)], autoExpand: true, barVisible: false)
        expectEqual(policy.update(sessions: [session("a", .working)], autoExpand: true, barVisible: true), .collapse)
        expectEqual(policy.update(sessions: [session("a", .working)], autoExpand: true, barVisible: false), .none)
    }

    check("la barra que abrió o cerró el usuario no se cierra sola") {
        var policy = AttentionPolicy()
        _ = policy.update(sessions: [session("a", .waiting)], autoExpand: true, barVisible: false)
        policy.userChangedBar()
        expectEqual(policy.update(sessions: [session("a", .done)], autoExpand: true, barVisible: true), .none)
    }

    check("si la barra ya estaba visible, la espera no pasa a gestionarla") {
        var policy = AttentionPolicy()
        expectEqual(policy.update(sessions: [session("a", .waiting)], autoExpand: true, barVisible: true), .none)
        expectEqual(policy.update(sessions: [session("a", .done)], autoExpand: true, barVisible: true), .none)
    }

    check("otra sesión que empieza a esperar vuelve a abrir la barra") {
        var policy = AttentionPolicy()
        _ = policy.update(sessions: [session("a", .waiting)], autoExpand: true, barVisible: false)
        policy.userChangedBar()
        let both = [session("a", .waiting), session("b", .waiting)]
        expectEqual(policy.update(sessions: both, autoExpand: true, barVisible: false), .expand)
    }

    check("con autoExpand desactivado nunca abre") {
        var policy = AttentionPolicy()
        expectEqual(policy.update(sessions: [session("a", .waiting)], autoExpand: false, barVisible: false), .none)
    }

    check("la etiqueta muestra proyecto, estado y herramienta") {
        expectEqual(SessionLabel.title(for: session("a", .working, detail: "Bash"), showToolName: true),
                    "tardon · trabajando · Bash")
        expectEqual(SessionLabel.title(for: session("a", .waiting, detail: "Bash"), showToolName: true),
                    "tardon · te espera · Bash")
        expectEqual(SessionLabel.title(for: session("a", .done), showToolName: true), "tardon · listo")
        expectEqual(SessionLabel.title(for: session("a", .idle), showToolName: true), "tardon · inactiva")
        expectEqual(SessionLabel.title(for: session("a", .working, detail: "Bash"), showToolName: false),
                    "tardon · trabajando")
    }

    check("la etiqueta recorta textos largos") {
        var long = session("a", .waiting, detail: "Claude needs your permission to use Bash")
        long.project = "un-proyecto-con-un-nombre-larguisimo"
        expectEqual(SessionLabel.title(for: long, showToolName: true),
                    "un-proyecto-con-un-… · te espera · Claude needs your p…")
    }

    check("la terminal configurada tiene prioridad") {
        let s = Session(id: "a", terminal: "Apple_Terminal", bundleId: "com.apple.Terminal")
        expectEqual(TerminalResolver.application(configured: "Ghostty", session: s), "Ghostty")
        expectEqual(TerminalResolver.application(configured: "", session: s), "com.apple.Terminal")
    }

    check("sin configuración usa el bundle de la sesión y luego TERM_PROGRAM") {
        let cursor = Session(id: "a", terminal: "vscode", bundleId: "com.todesktop.cursor")
        expectEqual(TerminalResolver.application(configured: nil, session: cursor), "com.todesktop.cursor")
        let expected = [
            "Apple_Terminal": "com.apple.Terminal", "iTerm.app": "com.googlecode.iterm2",
            "vscode": "com.microsoft.VSCode", "WarpTerminal": "dev.warp.Warp-Stable",
            "ghostty": "com.mitchellh.ghostty",
        ]
        for (program, bundle) in expected {
            expectEqual(TerminalResolver.application(configured: nil, session: Session(id: "a", terminal: program)), bundle)
        }
        expectEqual(TerminalResolver.application(configured: nil, session: Session(id: "a", terminal: "tmux")), nil)
    }
}
