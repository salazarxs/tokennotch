import Foundation

/// Qué porcentaje muestra el botón de la Control Strip primero.
public enum TrayMetric: String {
    case fiveHour = "5h"
    case context
}

public struct Config: Equatable {
    /// Identificador de bundle o nombre de la app a activar. `nil`: se detecta.
    public var terminalApp: String?
    public var autoExpandOnAttention: Bool
    public var hideIdleAfterMinutes: Int
    public var showToolName: Bool
    public var trayMetric: TrayMetric
    public var animate: Bool
    public var menuBar: Bool
    /// `nil`: se muestra en la Touch Bar solo si el Mac tiene una.
    public var touchBar: Bool?

    public init(
        terminalApp: String? = nil,
        autoExpandOnAttention: Bool = false,
        hideIdleAfterMinutes: Int = 720,
        showToolName: Bool = true,
        trayMetric: TrayMetric = .fiveHour,
        animate: Bool = true,
        menuBar: Bool = true,
        touchBar: Bool? = nil
    ) {
        self.terminalApp = terminalApp
        self.autoExpandOnAttention = autoExpandOnAttention
        self.hideIdleAfterMinutes = hideIdleAfterMinutes
        self.showToolName = showToolName
        self.trayMetric = trayMetric
        self.animate = animate
        self.menuBar = menuBar
        self.touchBar = touchBar
    }

    /// `nil` si no es un objeto JSON. Cada campo ausente o mal escrito usa su valor por defecto.
    public static func decode(_ data: Data) -> Config? {
        guard let object = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any] else { return nil }
        let defaults = Config()
        return Config(
            terminalApp: object["terminalApp"] as? String,
            autoExpandOnAttention: object["autoExpandOnAttention"] as? Bool ?? defaults.autoExpandOnAttention,
            hideIdleAfterMinutes: object["hideIdleAfterMinutes"] as? Int ?? defaults.hideIdleAfterMinutes,
            showToolName: object["showToolName"] as? Bool ?? defaults.showToolName,
            trayMetric: (object["trayMetric"] as? String).flatMap(TrayMetric.init) ?? defaults.trayMetric,
            animate: object["animate"] as? Bool ?? defaults.animate,
            menuBar: object["menuBar"] as? Bool ?? defaults.menuBar,
            touchBar: object["touchBar"] as? Bool
        )
    }

    /// Sin archivo: valores por defecto. Con un archivo ilegible: `nil`.
    public static func load(from url: URL) -> Config? {
        guard FileManager.default.fileExists(atPath: url.path) else { return Config() }
        return (try? Data(contentsOf: url)).flatMap(decode)
    }
}
