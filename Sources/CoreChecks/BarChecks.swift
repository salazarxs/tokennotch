import Foundation
import TouchbarAddonCore

private let now = Date(timeIntervalSince1970: 2_000_000)
private let utc = TimeZone(secondsFromGMT: 0)!

private func session(_ id: String, _ state: SessionState = .working, detail: String? = nil,
                     activity: String? = nil, pending: PendingRequest? = nil,
                     started: Date? = nil, project: String = "tardon") -> Session {
    Session(id: id, state: state, project: project, detail: detail, pending: pending,
            updatedAt: now, activity: activity, turnStartedAt: started)
}

private func window(_ percent: Double, resets: Double = 3600, age: Double = 0) -> LimitWindow {
    LimitWindow(usedPercentage: percent, resetsAt: now + resets, updatedAt: now - age)
}

private func usage(_ tokens: Int?, size: Int? = 200_000, percent: Double? = 62) -> SessionUsage {
    SessionUsage(sessionId: "s", contextTokens: tokens, contextSize: size,
                 contextPercentage: percent, updatedAt: now)
}

func barChecks() {
    check("los tokens se abrevian") {
        expectEqual([0, 950, 1000, 124_000, 124_600, 200_000, 999_600, 1_000_000, 1_240_000].map(TokenFormat.short),
                    ["0", "950", "1k", "124k", "125k", "200k", "1M", "1M", "1.2M"])
    }

    check("el porcentaje desconocido se muestra como raya") {
        expectEqual(PercentText.format(nil), "—")
        expectEqual(PercentText.format(34.5), "35%")
        expectEqual(PercentText.format(Double.nan), "—")
    }

    check("el contexto muestra tokens y tamaño, o una raya") {
        expectEqual(BarText.context(usage(124_000), showSize: true), "ctx 124k/200k")
        expectEqual(BarText.context(usage(124_000), showSize: false), "ctx 124k")
        expectEqual(BarText.context(usage(124_000, size: nil), showSize: true), "ctx 124k")
        expectEqual(BarText.context(usage(nil), showSize: true), "ctx —")
        expectEqual(BarText.context(nil, showSize: true), "ctx —")
    }

    check("la sesión de 5 h muestra uso y hora de reinicio; vencida es una raya") {
        // now = 1970-01-24 03:33:20 UTC
        expectEqual(BarText.fiveHour(window(34), now: now, showReset: true, timeZone: utc), "sesión 34% ↻04:33")
        expectEqual(BarText.fiveHour(window(34), now: now, showReset: false, timeZone: utc), "sesión 34%")
        expectEqual(BarText.fiveHour(window(34, resets: -1), now: now, showReset: true, timeZone: utc), "sesión —")
        expectEqual(BarText.fiveHour(nil, now: now, showReset: true, timeZone: utc), "sesión —")
        expectEqual(BarText.week(window(12), now: now), "sem 12%")
        expectEqual(BarText.week(window(12, resets: -1), now: now), "sem —")
    }

    check("trabajando: verbo y tiempo, más la herramienta si hay") {
        let verb = Whimsy.verb(seed: "a", at: now)
        expectEqual(BarText.activity(session("a", started: now - 72), now: now, showToolName: true), "\(verb)… 1m12s")
        let running = session("a", activity: "Bash: swift build", started: now - 5)
        expectEqual(BarText.activity(running, now: now, showToolName: true), "\(verb)… 5s · Bash: swift build")
        expectEqual(BarText.activity(running, now: now, showToolName: false), "\(verb)… 5s")
        expectEqual(BarText.activity(session("a"), now: now, showToolName: true), "\(verb)…")
    }

    check("esperando: dice qué pide") {
        func text(_ s: Session, tool: Bool = true) -> String { BarText.activity(s, now: now, showToolName: tool) }
        func pending(_ tool: String) -> Session {
            session("a", .waiting, detail: tool, pending: PendingRequest(tool: tool, agentId: nil))
        }
        expectEqual(text(pending("Bash")), "Te pide permiso: Bash")
        expectEqual(text(pending("mcp__gmail__send")), "Te pide permiso: gmail: send")
        expectEqual(text(pending("AskUserQuestion")), "Te hace una pregunta")
        expectEqual(text(pending("ExitPlanMode")), "Revisa el plan")
        expectEqual(text(session("a", .waiting, detail: "Error: rate_limit")), "Error: rate_limit")
        expectEqual(text(session("a", .waiting)), "Te espera")
        expectEqual(text(pending("Bash"), tool: false), "Te espera")
    }

    check("listo, inactiva y sin sesiones") {
        expectEqual(BarText.activity(session("a", .done), now: now, showToolName: true), "Listo")
        expectEqual(BarText.activity(session("a", .idle), now: now, showToolName: true), "Inactiva")
        expectEqual(BarText.activity(nil, now: now, showToolName: true), "Sin sesiones de Claude Code")
    }

    check("el selector muestra la flecha con varias sesiones y avisa de otras en espera") {
        let s = session("a", project: "un-proyecto-con-nombre-larguisimo")
        expectEqual(BarText.picker(s, sessionCount: 1, otherWaiting: 0), "un-proyecto-con-nom…")
        expectEqual(BarText.picker(session("a"), sessionCount: 2, otherWaiting: 0), "tardon ▾")
        expectEqual(BarText.picker(session("a"), sessionCount: 3, otherWaiting: 2), "tardon ▾ +2⚠")
    }

    check("el botón de la Control Strip usa la métrica elegida y cae a la otra") {
        let limits = Limits(fiveHour: window(34))
        let context = usage(124_000)
        expectEqual(TrayText.percent(.fiveHour, limits: limits, usage: context, now: now), TrayPercent(text: "34%", isStale: false))
        expectEqual(TrayText.percent(.context, limits: limits, usage: context, now: now), TrayPercent(text: "62%", isStale: false))
        expectEqual(TrayText.percent(.fiveHour, limits: Limits(), usage: context, now: now)?.text, "62%")
        expectEqual(TrayText.percent(.fiveHour, limits: Limits(fiveHour: window(34, resets: -1)), usage: context, now: now)?.text, "62%")
        expectEqual(TrayText.percent(.context, limits: limits, usage: nil, now: now)?.text, "34%")
        expectEqual(TrayText.percent(.fiveHour, limits: Limits(fiveHour: window(34, age: 3600)), usage: nil, now: now)?.isStale, true)
        expectEqual(TrayText.percent(.fiveHour, limits: Limits(), usage: usage(nil, percent: nil), now: now), nil)
    }

    check("si no cabe, se quitan sem, la hora de reinicio y el tamaño, en ese orden") {
        func fit(_ available: Double) -> BarLayout {
            BarLayout.fit(available: available) {
                500 + ($0.showWeek ? 100 : 0) + ($0.showReset ? 60 : 0) + ($0.showContextSize ? 40 : 0)
            }
        }
        expectEqual(fit(700), BarLayout(showWeek: true, showReset: true, showContextSize: true))
        expectEqual(fit(699), BarLayout(showWeek: false, showReset: true, showContextSize: true))
        expectEqual(fit(599), BarLayout(showWeek: false, showReset: false, showContextSize: true))
        expectEqual(fit(539), BarLayout(showWeek: false, showReset: false, showContextSize: false))
        expectEqual(fit(10), BarLayout(showWeek: false, showReset: false, showContextSize: false))
    }

    check("sin elegir, se muestra la más urgente al abrir y no salta con la barra abierta") {
        var selection = SessionSelection()
        let a = session("a", .done), b = session("b", .working)
        expectEqual(selection.opening([b, a])?.id, "b")
        expectEqual(selection.current([a, b])?.id, "b")
        expectEqual(selection.opening([a, b])?.id, "a")
    }

    check("la sesión elegida se mantiene mientras exista") {
        var selection = SessionSelection()
        let a = session("a", .working), b = session("b", .done)
        _ = selection.opening([a, b])
        selection.choose("b")
        expectEqual(selection.opening([a, b])?.id, "b")
        expectEqual(selection.current([a])?.id, "a")
        // Tras perder la elegida vuelve a seguir a la más urgente.
        expectEqual(selection.opening([session("c"), a])?.id, "c")
        expectEqual(selection.current([])?.id, nil)
        expectEqual(selection.selected, nil)
    }

    check("al abrir, una sesión que acaba de empezar a esperar gana una sola vez") {
        var selection = SessionSelection()
        let a = session("a", .working), b = session("b", .done)
        _ = selection.opening([a, b])
        selection.choose("a")
        let waiting = session("b", .waiting)
        expectEqual(selection.current([waiting, a])?.id, "a")
        expectEqual(selection.opening([waiting, a])?.id, "b")
        selection.choose("a")
        expectEqual(selection.opening([waiting, a])?.id, "a")
        // Si deja de esperar y vuelve a hacerlo, es nueva otra vez.
        _ = selection.current([a, b])
        expectEqual(selection.opening([waiting, a])?.id, "b")
    }

    check("cuenta las otras sesiones que esperan") {
        let list = [session("a", .waiting), session("b", .waiting), session("c", .working)]
        expectEqual(SessionSelection.otherWaiting(list, selected: "a"), 1)
        expectEqual(SessionSelection.otherWaiting(list, selected: "c"), 2)
        expectEqual(SessionSelection.otherWaiting([], selected: nil), 0)
    }
}
