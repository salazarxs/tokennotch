import Foundation

/// Los Mac que tienen Touch Bar. La lista está cerrada: Apple dejó de fabricarlos en 2023.
public enum TouchBarModels {
    private static let models: Set<String> = [
        "MacBookPro13,2", "MacBookPro13,3", "MacBookPro14,2", "MacBookPro14,3",
        "MacBookPro15,1", "MacBookPro15,2", "MacBookPro15,3", "MacBookPro15,4",
        "MacBookPro16,1", "MacBookPro16,2", "MacBookPro16,3", "MacBookPro16,4",
        "MacBookPro17,1", "Mac14,7",
    ]

    /// `model` es el valor de `sysctl hw.model`.
    public static func contains(_ model: String) -> Bool {
        models.contains(model)
    }
}

/// Dónde se muestra la app.
public struct Surfaces: Equatable {
    public var menuBar: Bool
    public var touchBar: Bool

    public init(menuBar: Bool, touchBar: Bool) {
        self.menuBar = menuBar
        self.touchBar = touchBar
    }

    /// Si no queda Touch Bar, la barra de menú se muestra siempre: la app nunca es invisible.
    public static func resolve(config: Config, model: String, touchBarAPIAvailable: Bool) -> Surfaces {
        let touchBar = touchBarAPIAvailable && (config.touchBar ?? TouchBarModels.contains(model))
        return Surfaces(menuBar: config.menuBar || !touchBar, touchBar: touchBar)
    }
}
