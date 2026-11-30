import AppKit
import TouchbarAddonCore

/// Muestra la app en la barra de menú y, en los Mac que la tienen, en la Touch Bar.
final class AppDelegate: NSObject, NSApplicationDelegate {
    private let store = SessionStore(paths: .current)
    private var menuBar: MenuBarController?
    private var touchBar: TouchBarController?

    func applicationDidFinishLaunching(_ notification: Notification) {
        // Abrir la app a mano con ella ya en marcha no debe duplicar los íconos.
        if isAlreadyRunning {
            NSLog("TouchbarAddon: ya está en marcha")
            exit(0)
        }
        let config = Config.load(from: Paths.current.config) ?? Config()
        let surfaces = Surfaces.resolve(config: config, model: HardwareModel.current,
                                        touchBarAPIAvailable: PrivateTouchBarAPI.isAvailable)
        if surfaces.touchBar {
            let controller = TouchBarController(store: store)
            controller.install()
            touchBar = controller
        }
        if surfaces.menuBar {
            let controller = MenuBarController(store: store)
            controller.install()
            menuBar = controller
        }
        store.start()
    }

    private var isAlreadyRunning: Bool {
        guard let identifier = Bundle.main.bundleIdentifier else { return false }
        return NSRunningApplication.runningApplications(withBundleIdentifier: identifier)
            .contains { $0.processIdentifier != ProcessInfo.processInfo.processIdentifier }
    }
}

enum HardwareModel {
    /// Por ejemplo `MacBookPro14,3`. Vacío si no se puede leer.
    static var current: String {
        var size = 0
        guard sysctlbyname("hw.model", nil, &size, nil, 0) == 0, size > 0 else { return "" }
        var value = [CChar](repeating: 0, count: size)
        guard sysctlbyname("hw.model", &value, &size, nil, 0) == 0 else { return "" }
        return String(cString: value)
    }
}
