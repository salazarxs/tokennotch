import Foundation
import TouchbarAddonCore

private func withTemporaryPaths(_ body: (Paths, SessionFiles) throws -> Void) throws {
    let root = FileManager.default.temporaryDirectory
        .appendingPathComponent("tbaddon-checks-\(UUID().uuidString)", isDirectory: true)
    defer { try? FileManager.default.removeItem(at: root) }
    let paths = Paths(root: root.appendingPathComponent("home", isDirectory: true))
    try body(paths, SessionFiles(paths: paths))
}

private func event(_ name: String, id: String = "s1") -> HookEvent {
    HookEvent(sessionId: id, name: name, cwd: "/tmp/proyecto")
}

func storeChecks() {
    check("Paths usa ~/.touchbar-addon y permite cambiarlo por entorno") {
        let home = URL(fileURLWithPath: "/Users/x")
        expectEqual(Paths(variables: [:], home: home).root.path, "/Users/x/.touchbar-addon")
        expectEqual(Paths(variables: ["TOUCHBAR_ADDON_HOME": "/tmp/otro"], home: home).root.path, "/tmp/otro")
        expectEqual(Paths(variables: ["TOUCHBAR_ADDON_HOME": ""], home: home).root.path, "/Users/x/.touchbar-addon")
    }

    check("apply crea, actualiza y borra el archivo de la sesión") {
        try withTemporaryPaths { paths, files in
            let file = paths.sessions.appendingPathComponent("s1.json")
            try files.apply(event("UserPromptSubmit"))
            expectEqual(FileManager.default.fileExists(atPath: file.path), true)
            expectEqual(files.loadAll().map(\.state), [.working])
            try files.apply(event("Stop"))
            expectEqual(files.loadAll().map(\.state), [.done])
            try files.apply(event("SessionEnd"))
            expectEqual(FileManager.default.fileExists(atPath: file.path), false)
        }
    }

    check("loadAll ignora archivos corruptos o ajenos") {
        try withTemporaryPaths { paths, files in
            try files.apply(event("Stop"))
            try Data("{".utf8).write(to: paths.sessions.appendingPathComponent("roto.json"))
            try Data("x".utf8).write(to: paths.sessions.appendingPathComponent("nota.txt"))
            expectEqual(files.loadAll().map(\.id), ["s1"])
        }
    }

    check("un session_id con rutas no escribe nada") {
        try withTemporaryPaths { paths, files in
            for id in ["../fuera", "a/b", "..", ".oculto", String(repeating: "a", count: 300)] {
                try files.apply(event("Stop", id: id))
            }
            expectEqual(files.loadAll(), [])
            expectEqual(FileManager.default.fileExists(atPath: paths.root.appendingPathComponent("fuera.json").path), false)
        }
    }

    check("apply espera mientras otro proceso tiene el lock") {
        try withTemporaryPaths { paths, files in
            try FileManager.default.createDirectory(at: paths.root, withIntermediateDirectories: true)
            let descriptor = open(paths.lock.path, O_CREAT | O_RDWR, 0o600)
            defer { close(descriptor) }
            expectEqual(flock(descriptor, LOCK_EX), 0)
            let finished = DispatchSemaphore(value: 0)
            DispatchQueue.global().async {
                try? files.apply(event("Stop"))
                finished.signal()
            }
            expectEqual(finished.wait(timeout: .now() + 0.3), .timedOut)
            flock(descriptor, LOCK_UN)
            expectEqual(finished.wait(timeout: .now() + 3), .success)
            expectEqual(files.loadAll().count, 1)
        }
    }

    check("removeFinished borra las terminadas e inactivas, no las activas") {
        try withTemporaryPaths { _, files in
            try files.apply(event("Stop", id: "done"))
            try files.apply(event("SessionStart", id: "idle"))
            try files.apply(event("UserPromptSubmit", id: "working"))
            try files.apply(event("PermissionRequest", id: "waiting"))
            try files.removeFinished()
            expectEqual(files.loadAll().map(\.id).sorted(), ["waiting", "working"])
        }
    }

    check("la configuración tiene valores por defecto") {
        expectEqual(Config.decode(Data("{}".utf8)), Config(
            terminalApp: nil, autoExpandOnAttention: false, hideIdleAfterMinutes: 720, showToolName: true,
            trayMetric: .fiveHour, animate: true))
    }

    check("la configuración acepta la métrica del botón y apagar la animación") {
        let json = #"{"trayMetric":"context","animate":false}"#
        expectEqual(Config.decode(Data(json.utf8)), Config(trayMetric: .context, animate: false))
        expectEqual(Config.decode(Data(#"{"trayMetric":"otra"}"#.utf8))?.trayMetric, .fiveHour)
    }

    check("la configuración se puede cambiar parcialmente") {
        let json = #"{"terminalApp":"com.googlecode.iterm2","autoExpandOnAttention":true,"otra":1}"#
        expectEqual(Config.decode(Data(json.utf8)),
                    Config(terminalApp: "com.googlecode.iterm2", autoExpandOnAttention: true))
    }

    check("un campo con tipo equivocado conserva su valor por defecto") {
        let json = #"{"hideIdleAfterMinutes":"mucho","showToolName":false,"terminalApp":null}"#
        expectEqual(Config.decode(Data(json.utf8)), Config(showToolName: false))
    }

    check("JSON inválido devuelve nil para conservar la configuración anterior") {
        expectEqual(Config.decode(Data("{ roto".utf8)), nil)
        expectEqual(Config.decode(Data("[1]".utf8)), nil)
    }

    check("sin archivo de configuración se usan los valores por defecto") {
        try withTemporaryPaths { paths, _ in
            expectEqual(Config.load(from: paths.config), Config())
            try FileManager.default.createDirectory(at: paths.root, withIntermediateDirectories: true)
            try Data("{".utf8).write(to: paths.config)
            expectEqual(Config.load(from: paths.config), nil)
        }
    }
}
