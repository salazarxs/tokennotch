import Foundation
import TokenNotchCore

private let now = Date(timeIntervalSince1970: 2_000_000)
private let later = now.addingTimeInterval(3600)

private func input(_ json: String, at date: Date = now) throws -> StatuslineInput {
    try require(StatuslineInput.decode(Data(json.utf8), now: date))
}

private func window(_ percent: Double, resets: Date? = later, seen: Date = now) -> LimitWindow {
    LimitWindow(usedPercentage: percent, resetsAt: resets, updatedAt: seen)
}

private func payload(_ id: String = "s1", five: Double? = 34) -> String {
    let limits = five.map { #","rate_limits":{"five_hour":{"used_percentage":\#($0),"resets_at":2003600}}"# } ?? ""
    return #"{"session_id":"\#(id)","context_window":{"total_input_tokens":124000,"context_window_size":200000,"used_percentage":62}\#(limits)}"#
}

private func withUsage(_ body: (Paths, UsageFiles) throws -> Void) throws {
    let root = FileManager.default.temporaryDirectory
        .appendingPathComponent("tokennotch-usage-\(UUID().uuidString)", isDirectory: true)
    defer { try? FileManager.default.removeItem(at: root) }
    let paths = Paths(root: root.appendingPathComponent("home", isDirectory: true))
    try body(paths, UsageFiles(paths: paths))
}

func usageChecks() {
    check("decode lee contexto y límites del JSON de la línea de estado") {
        let json = """
        {"session_id":"abc","model":{"display_name":"Opus"},
         "context_window":{"total_input_tokens":124000,"total_output_tokens":900,"context_window_size":200000,
           "used_percentage":62,"current_usage":{"input_tokens":1}},
         "rate_limits":{"five_hour":{"used_percentage":34.5,"resets_at":2003600},
                        "seven_day":{"used_percentage":12,"resets_at":"1970-01-24T04:33:20Z"}}}
        """
        let read = try input(json)
        expectEqual(read.usage, SessionUsage(sessionId: "abc", contextTokens: 124_000, contextSize: 200_000,
                                             contextPercentage: 62, updatedAt: now))
        expectEqual(read.limits, Limits(fiveHour: window(34.5), sevenDay: window(12)))
    }

    check("sin respuesta todavía o tras /compact el contexto queda vacío") {
        let early = try input(#"{"session_id":"a","context_window":{"total_input_tokens":0,"context_window_size":200000,"used_percentage":null,"current_usage":null}}"#)
        expectEqual(early.usage.contextTokens, nil)
        expectEqual(early.usage.contextPercentage, nil)
        expectEqual(early.usage.contextSize, 200_000)
        let compacted = try input(#"{"session_id":"a","context_window":{"total_input_tokens":500,"context_window_size":200000,"used_percentage":1,"current_usage":null}}"#)
        expectEqual(compacted.usage.contextTokens, nil)
        expectEqual(compacted.usage.contextPercentage, nil)
    }

    check("el porcentaje se calcula si no viene") {
        let read = try input(#"{"session_id":"a","context_window":{"total_input_tokens":50000,"context_window_size":200000}}"#)
        expectEqual(read.usage.contextPercentage, 25)
    }

    check("cada ventana de límite puede faltar y los tipos raros se ignoran") {
        let read = try input(#"{"session_id":"a","context_window":null,"rate_limits":{"five_hour":{"used_percentage":null},"seven_day":{"used_percentage":8,"resets_at":"mañana"}}}"#)
        expectEqual(read.limits, Limits(fiveHour: nil, sevenDay: window(8, resets: nil)))
        expectEqual(read.usage.contextTokens, nil)
    }

    check("decode de la línea de estado rechaza entradas sin session_id o corruptas") {
        for bad in ["", "{roto", "[1]", #"{"session_id":""}"#, #"{"cwd":"/x"}"#] {
            expectEqual(StatuslineInput.decode(Data(bad.utf8)), nil)
        }
    }

    check("la mezcla de límites nunca retrocede dentro de una misma ventana") {
        let old = Limits(fiveHour: window(40), sevenDay: window(10))
        let stale = Limits(fiveHour: window(30, seen: now + 60), sevenDay: nil)
        expectEqual(old.merged(with: stale), old)
        let higher = Limits(fiveHour: window(41, seen: now + 60))
        expectEqual(old.merged(with: higher).fiveHour, window(41, seen: now + 60))
        let same = Limits(fiveHour: window(40, seen: now + 60))
        expectEqual(old.merged(with: same).fiveHour?.updatedAt, now + 60)
        expectEqual(old.merged(with: Limits()), old)
    }

    check("al cambiar la ventana gana la que se reinicia más tarde") {
        let old = Limits(fiveHour: window(90))
        let next = Limits(fiveHour: window(2, resets: later + 18_000))
        expectEqual(old.merged(with: next), next)
        expectEqual(next.merged(with: old), next)
        expectEqual(old.merged(with: Limits(fiveHour: window(5, resets: nil))).fiveHour?.usedPercentage, 5)
    }

    check("una ventana vence al pasar su reinicio y envejece a los 15 minutos") {
        expectEqual(window(1).isExpired(at: later - 1), false)
        expectEqual(window(1).isExpired(at: later), true)
        expectEqual(window(1, resets: nil).isExpired(at: later), false)
        expectEqual(window(1).isStale(at: now + 15 * 60), false)
        expectEqual(window(1).isStale(at: now + 15 * 60 + 1), true)
    }

    check("la línea de la terminal omite lo que falta o ya venció") {
        let read = try input(payload())
        let limits = Limits(fiveHour: window(34), sevenDay: window(12))
        expectEqual(StatuslineText.line(usage: read.usage, limits: limits, now: now), "ctx 62% · 5h 34% · sem 12%")
        expectEqual(StatuslineText.line(usage: read.usage, limits: Limits(), now: now), "ctx 62%")
        expectEqual(StatuslineText.line(usage: read.usage, limits: limits, now: later), "ctx 62%")
        let empty = try input(#"{"session_id":"a"}"#)
        expectEqual(StatuslineText.line(usage: empty.usage, limits: Limits(), now: now), "")
    }

    check("apply guarda el uso por sesión y los límites en una carpeta privada") {
        try withUsage { paths, files in
            let result = try files.apply(input(payload()))
            expectEqual(result.fiveHour, window(34))
            expectEqual(files.loadLimits().fiveHour, window(34))
            expectEqual(files.loadUsage()["s1"]?.contextTokens, 124_000)
            for folder in [paths.root, paths.usage] {
                let mode = try FileManager.default.attributesOfItem(atPath: folder.path)[.posixPermissions] as? Int
                expectEqual(mode, 0o700)
            }
        }
    }

    check("un payload sin límites no borra los guardados") {
        try withUsage { paths, files in
            try files.apply(input(payload()))
            let before = try Data(contentsOf: paths.limits)
            let result = try files.apply(input(payload("s2", five: nil)))
            expectEqual(try Data(contentsOf: paths.limits), before)
            expectEqual(result.fiveHour, window(34))
        }
    }

    check("un session_id con rutas no escribe el uso") {
        try withUsage { paths, files in
            try files.apply(input(payload("../fuera", five: nil)))
            expectEqual(files.loadUsage(), [:])
            expectEqual(FileManager.default.fileExists(atPath: paths.root.appendingPathComponent("fuera.json").path), false)
        }
    }

    check("con el lock ocupado se salta los límites sin quedarse esperando") {
        try withUsage { paths, files in
            try FileManager.default.createDirectory(at: paths.root, withIntermediateDirectories: true)
            let descriptor = open(paths.usageLock.path, O_CREAT | O_RDWR, 0o600)
            defer { close(descriptor) }
            expectEqual(flock(descriptor, LOCK_EX), 0)
            let started = Date()
            let result = try files.apply(input(payload()))
            expectEqual(Date().timeIntervalSince(started) < 1, true)
            expectEqual(result.fiveHour, window(34))
            expectEqual(FileManager.default.fileExists(atPath: paths.limits.path), false)
            expectEqual(files.loadUsage()["s1"] != nil, true)
        }
    }

    check("al terminar o limpiar una sesión se borra su uso") {
        try withUsage { paths, files in
            let sessions = SessionFiles(paths: paths)
            for id in ["fin", "lista", "activa", "sola"] { try files.apply(input(payload(id))) }
            try sessions.apply(HookEvent(sessionId: "fin", name: "Stop"))
            try sessions.apply(HookEvent(sessionId: "lista", name: "Stop"))
            try sessions.apply(HookEvent(sessionId: "activa", name: "UserPromptSubmit"))
            try sessions.apply(HookEvent(sessionId: "fin", name: "SessionEnd"))
            // Un evento que no se maneja no debe borrar nada.
            try sessions.apply(HookEvent(sessionId: "sola", name: "PreCompact"))
            expectEqual(files.loadUsage().keys.sorted(), ["activa", "lista", "sola"])
            try sessions.removeFinished()
            expectEqual(files.loadUsage().keys.sorted(), ["activa", "sola"])
            try sessions.apply(HookEvent(sessionId: "sola", name: "SessionEnd"))
            expectEqual(files.loadUsage().keys.sorted(), ["activa"])
        }
    }

    check("prune borra el uso viejo y respeta el límite 0") {
        try withUsage { _, files in
            try files.apply(input(payload("vieja"), at: now - 7200))
            try files.apply(input(payload("nueva")))
            files.prune(hideAfterMinutes: 0, now: now)
            expectEqual(files.loadUsage().count, 2)
            files.prune(hideAfterMinutes: 60, now: now)
            expectEqual(files.loadUsage().keys.sorted(), ["nueva"])
        }
    }

    check("sin archivos o con basura no hay uso ni límites") {
        try withUsage { paths, files in
            expectEqual(files.loadUsage(), [:])
            expectEqual(files.loadLimits(), Limits())
            try FileManager.default.createDirectory(at: paths.usage, withIntermediateDirectories: true)
            try Data("{".utf8).write(to: paths.limits)
            try Data("{".utf8).write(to: paths.usage.appendingPathComponent("x.json"))
            expectEqual(files.loadUsage(), [:])
            expectEqual(files.loadLimits(), Limits())
        }
    }
}
