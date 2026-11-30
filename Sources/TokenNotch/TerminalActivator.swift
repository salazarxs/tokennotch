import AppKit

enum TerminalActivator {
    private static let folders = [
        "/Applications", "/System/Applications", "/System/Applications/Utilities",
        NSHomeDirectory() + "/Applications",
    ]

    /// `application` es un identificador de bundle o el nombre de una app.
    static func activate(_ application: String) {
        let workspace = NSWorkspace.shared
        let byName = folders.lazy
            .map { "\($0)/\(application).app" }
            .first { FileManager.default.fileExists(atPath: $0) }
        guard let url = workspace.urlForApplication(withBundleIdentifier: application)
                ?? byName.map({ URL(fileURLWithPath: $0) })
        else {
            NSLog("TouchbarAddon: no encuentro la app \(application)")
            return
        }
        let configuration = NSWorkspace.OpenConfiguration()
        configuration.activates = true
        workspace.openApplication(at: url, configuration: configuration) { _, error in
            if let error { NSLog("TouchbarAddon: no se pudo activar \(application): \(error)") }
        }
    }
}
