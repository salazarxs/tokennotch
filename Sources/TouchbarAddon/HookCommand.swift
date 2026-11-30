import Foundation
import TouchbarAddonCore

/// `TouchbarAddon hook`: lo ejecuta Claude Code en cada evento.
/// No escribe nada en stdout (entraría al contexto de Claude) y nunca falla.
enum HookCommand {
    static func run() {
        let input = FileHandle.standardInput.readDataToEndOfFile()
        guard let event = HookEvent.decode(input) else { return }
        let variables = ProcessInfo.processInfo.environment
        let files = SessionFiles(paths: Paths.current)
        try? files.apply(event, environment: HookEnvironment(variables: variables))
    }
}

extension Paths {
    static var current: Paths {
        Paths(variables: ProcessInfo.processInfo.environment,
              home: FileManager.default.homeDirectoryForCurrentUser)
    }
}
