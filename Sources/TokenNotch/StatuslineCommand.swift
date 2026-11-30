import Foundation
import TouchbarAddonCore

/// `TouchbarAddon statusline`: lo ejecuta Claude Code para dibujar su línea de estado.
/// Guarda las cifras para la app, imprime una línea corta y nunca falla.
/// Si la persona tenía otra línea de estado y aceptó envolverla, se muestra la suya.
enum StatuslineCommand {
    private static let previousTimeout: TimeInterval = 5

    static func run() {
        // Si Claude Code cierra la tubería antes, no hay que morir con error.
        signal(SIGPIPE, SIG_IGN)
        let data = FileHandle.standardInput.readDataToEndOfFile()
        let paths = Paths.current
        let input = StatuslineInput.decode(data)
        let limits = input.map { (try? UsageFiles(paths: paths).apply($0)) ?? $0.limits }

        if let previous = PreviousStatusline.command(at: paths.previousStatusline) {
            if let output = PreviousStatusline.run(previous, input: data, timeout: previousTimeout) {
                try? FileHandle.standardOutput.write(contentsOf: output)
            }
        } else if let input, let limits {
            let line = StatuslineText.line(usage: input.usage, limits: limits)
            if !line.isEmpty { print(line) }
        }
    }
}
