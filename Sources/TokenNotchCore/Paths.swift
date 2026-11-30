import Foundation

public struct Paths {
    public let root: URL

    public init(root: URL) {
        self.root = root
    }

    /// `TOUCHBAR_ADDON_HOME` cambia la carpeta (se usa en las pruebas).
    public init(variables: [String: String], home: URL) {
        if let custom = variables["TOUCHBAR_ADDON_HOME"], !custom.isEmpty {
            self.root = URL(fileURLWithPath: custom, isDirectory: true)
        } else {
            self.root = home.appendingPathComponent(".touchbar-addon", isDirectory: true)
        }
    }

    public var sessions: URL { root.appendingPathComponent("sessions", isDirectory: true) }
    public var config: URL { root.appendingPathComponent("config.json") }
    public var lock: URL { root.appendingPathComponent("lock") }
    public var usage: URL { root.appendingPathComponent("usage", isDirectory: true) }
    public var limits: URL { root.appendingPathComponent("limits.json") }
    public var usageLock: URL { root.appendingPathComponent("usage.lock") }
    /// La `statusLine` que la persona tenía antes, si aceptó envolverla.
    public var previousStatusline: URL { root.appendingPathComponent("statusline-previa.json") }
}
