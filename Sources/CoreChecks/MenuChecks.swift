import Foundation
import TokenNotchCore

private let now = Date(timeIntervalSince1970: 2_000_000) // sábado 1970-01-24 03:33:20 UTC
private let utc = TimeZone(secondsFromGMT: 0)!

private func session(_ id: String, _ state: SessionState = .working, project: String? = nil,
                     activity: String? = nil, finished: Date? = nil) -> Session {
    Session(id: id, state: state, project: project ?? id, updatedAt: now,
            activity: activity, finishedAt: finished)
}

private func window(_ percent: Double, resets: Double = 3600, age: Double = 0) -> LimitWindow {
    LimitWindow(usedPercentage: percent, resetsAt: now + resets, updatedAt: now - age)
}

private func usage(_ id: String, tokens: Int, percent: Double) -> SessionUsage {
    SessionUsage(sessionId: id, contextTokens: tokens, contextSize: 200_000,
                 contextPercentage: percent, updatedAt: now)
}

func menuChecks() {
    check("la lista de modelos con Touch Bar es cerrada y exacta") {
        for model in ["MacBookPro13,2", "MacBookPro13,3", "MacBookPro14,2", "MacBookPro14,3",
                      "MacBookPro15,1", "MacBookPro15,2", "MacBookPro15,3", "MacBookPro15,4",
                      "MacBookPro16,1", "MacBookPro16,2", "MacBookPro16,3", "MacBookPro16,4",
                      "MacBookPro17,1", "Mac14,7"] {
            expectEqual(TouchBarModels.contains(model), true)
        }
        for model in ["MacBookPro13,1", "MacBookPro14,1", "MacBookPro18,3", "MacBookAir10,1",
                      "Mac14,2", "Mac15,3", "Macmini9,1", ""] {
            expectEqual(TouchBarModels.contains(model), false)
        }
    }

    check("las superficies salen del modelo y la configuración") {
        func resolve(_ config: Config, _ model: String, api: Bool = true) -> Surfaces {
            Surfaces.resolve(config: config, model: model, touchBarAPIAvailable: api)
        }
        let withBar = "MacBookPro14,3", without = "Mac14,2"
        expectEqual(resolve(Config(), withBar), Surfaces(menuBar: true, touchBar: true))
        expectEqual(resolve(Config(), without), Surfaces(menuBar: true, touchBar: false))
        expectEqual(resolve(Config(menuBar: false), withBar), Surfaces(menuBar: false, touchBar: true))
        expectEqual(resolve(Config(touchBar: false), withBar), Surfaces(menuBar: true, touchBar: false))
        expectEqual(resolve(Config(touchBar: true), without), Surfaces(menuBar: true, touchBar: true))
        expectEqual(resolve(Config(), withBar, api: false), Surfaces(menuBar: true, touchBar: false))
        // La app nunca queda invisible.
        expectEqual(resolve(Config(menuBar: false), without), Surfaces(menuBar: true, touchBar: false))
        expectEqual(resolve(Config(menuBar: false, touchBar: false), withBar), Surfaces(menuBar: true, touchBar: false))
    }

    check("la configuración lee menuBar y touchBar") {
        expectEqual(Config().menuBar, true)
        expectEqual(Config().touchBar, nil)
        let read = try require(Config.decode(Data(#"{"menuBar":false,"touchBar":false}"#.utf8)))
        expectEqual(read.menuBar, false)
        expectEqual(read.touchBar, false)
        expectEqual(Config.decode(Data(#"{"touchBar":"auto"}"#.utf8))?.touchBar, nil)
    }

    check("el reinicio muestra la hora, y el día si no es hoy") {
        expectEqual(BarText.reset(now + 3600, now: now, timeZone: utc), "↻04:33")
        // 1970-01-24 fue sábado.
        expectEqual(BarText.reset(now + 86_400, now: now, timeZone: utc), "↻dom 03:33")
        expectEqual(BarText.reset(now + 4 * 86_400, now: now, timeZone: utc), "↻mié 03:33")
    }

    check("el botón refleja la fijada mientras exista y si no la más urgente") {
        var pin = PinnedSession()
        let a = session("a", .waiting), b = session("b", .done)
        expectEqual(pin.shown([a, b])?.id, "a")
        pin.toggle("b")
        expectEqual(pin.id, "b")
        expectEqual(pin.shown([a, b])?.id, "b")
        pin.toggle("b")
        expectEqual(pin.id, nil)
        pin.toggle("b")
        expectEqual(pin.shown([a])?.id, "a")
        // La fijada desaparecida se olvida: no vuelve a imponerse si reaparece.
        expectEqual(pin.shown([a, b])?.id, "a")
        expectEqual(pin.shown([])?.id, nil)
    }

    check("el botón muestra el porcentaje y avisa si espera otra sesión") {
        let a = session("a", .working), b = session("b", .waiting), c = session("c", .waiting)
        let limits = Limits(fiveHour: window(46))
        func state(_ shown: Session?, _ visible: [Session], _ custom: Limits? = nil) -> MenuBarState {
            MenuBarState.make(shown: shown, visible: visible, limits: custom ?? limits,
                              usage: ["a": usage("a", tokens: 1000, percent: 62)], metric: .fiveHour, now: now)
        }
        expectEqual(state(a, [a]).title, "46%")
        expectEqual(state(a, [b, a]).title, "46% ⚠")
        expectEqual(state(a, [b, a]).isWaiting, false)
        expectEqual(state(b, [b, a]).title, "46%")
        expectEqual(state(b, [b, a]).isWaiting, true)
        expectEqual(state(b, [b, c]).title, "46% ⚠")
        expectEqual(state(a, [a], Limits()).title, "62%")
        expectEqual(state(session("z"), [b], Limits()).title, "⚠")
        expectEqual(state(nil, [], Limits()).title, "")
        expectEqual(state(a, [a], Limits(fiveHour: window(46, age: 3600))).isStale, true)
    }

    check("las filas del panel ponen primero las que esperan y después van por proyecto") {
        let list = [session("1", .working, project: "web"), session("2", .done, project: "api"),
                    session("3", .waiting, project: "zeta"), session("4", .working, project: "api")]
        let rows = PanelModel.rows(list, usage: [:], pinned: nil, showToolName: true, now: now)
        expectEqual(rows.map(\.id), ["3", "2", "4", "1"])
    }

    check("cada fila lleva proyecto, contexto, actividad y fijado") {
        let s = session("a", .done, project: "api")
        let rows = PanelModel.rows([s], usage: ["a": usage("a", tokens: 124_000, percent: 62)],
                                   pinned: "a", showToolName: true, now: now)
        expectEqual(rows, [PanelRow(id: "a", project: "api", state: .done, activity: "Listo",
                                    context: "ctx 124k/200k", isPinned: true)])
        expectEqual(PanelModel.rows([s], usage: [:], pinned: nil, showToolName: true, now: now).first?.context, "ctx —")
    }

    check("las barras de límites muestran uso y reinicio, o una raya") {
        let rows = PanelModel.limits(Limits(fiveHour: window(46), sevenDay: window(41, resets: 4 * 86_400, age: 3600)),
                                     now: now, timeZone: utc)
        expectEqual(rows, [
            LimitRow(name: "Sesión", fraction: 0.46, percent: "46%", reset: "↻04:33", isStale: false),
            LimitRow(name: "Semana", fraction: 0.41, percent: "41%", reset: "↻mié 03:33", isStale: true),
        ])
        let empty = PanelModel.limits(Limits(fiveHour: window(130, resets: -1)), now: now, timeZone: utc)
        expectEqual(empty.map(\.percent), ["—", "—"])
        expectEqual(empty.map(\.fraction), [nil, nil])
        expectEqual(PanelModel.limits(Limits(fiveHour: window(130)), now: now, timeZone: utc).first?.fraction, 1)
    }

    check("sin datos de uso se explica en una nota") {
        expectEqual(PanelModel.note(Limits(), now: now), "Sin datos de uso todavía")
        expectEqual(PanelModel.note(Limits(fiveHour: window(1, resets: -1)), now: now), "Sin datos de uso todavía")
        expectEqual(PanelModel.note(Limits(sevenDay: window(1)), now: now), nil)
    }

    check("el cuadro de una sesión sale de su estado y actividad") {
        func frame(_ s: Session?) -> SpriteFrame { SpriteClock.frame(for: s, now: now, animate: true) }
        expectEqual(frame(session("a", .working)).pose, .stir)
        expectEqual(frame(session("a", .working, activity: "Bash: ls")).pose, .walk)
        expectEqual(frame(session("a", .done, finished: now)).pose, .jump)
        expectEqual(frame(nil).pose, .sleep)
    }

    check("la línea de estado previa se lee y nunca se llama a sí misma") {
        let file = FileManager.default.temporaryDirectory.appendingPathComponent("tb-previa-\(UUID().uuidString).json")
        defer { try? FileManager.default.removeItem(at: file) }
        expectEqual(PreviousStatusline.command(at: file), nil)
        try Data(#"{"type":"command","command":"~/mi-linea.sh","padding":2}"#.utf8).write(to: file)
        expectEqual(PreviousStatusline.command(at: file), "~/mi-linea.sh")
        for bad in ["{roto", #"{"type":"command"}"#, #"{"command":"  "}"#,
                    #"{"command":"\"$HOME/Applications/tokenNotch.app/Contents/MacOS/tokenNotch\" statusline"}"#,
                    #"{"command":"\"$HOME/Applications/TouchbarAddon.app/Contents/MacOS/TouchbarAddon\" statusline"}"#] {
            try Data(bad.utf8).write(to: file)
            expectEqual(PreviousStatusline.command(at: file), nil)
        }
    }

    check("la línea previa recibe la misma entrada y devuelve su salida") {
        let output = PreviousStatusline.run("cat; echo ' fin'", input: Data("hola".utf8), timeout: 3)
        expectEqual(output.map { String(decoding: $0, as: UTF8.self) }, "hola fin\n")
        expectEqual(PreviousStatusline.run("echo ruido >&2; exit 1", input: Data(), timeout: 3), nil)
        // Ignora su entrada sin que eso sea un error.
        expectEqual(PreviousStatusline.run("echo ok", input: Data(count: 200_000), timeout: 3)?.count, 3)
    }

    check("una línea previa lenta se abandona a tiempo") {
        let started = Date()
        expectEqual(PreviousStatusline.run("sleep 5; echo tarde", input: Data(), timeout: 0.3), nil)
        expectEqual(Date().timeIntervalSince(started) < 2, true)
    }
}
