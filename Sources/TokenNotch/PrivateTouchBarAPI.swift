import AppKit

/// APIs privadas de la Touch Bar (las mismas que usan MTMR y Pock).
/// Se resuelven en tiempo de ejecución: si faltan, `isAvailable` es `false`.
enum PrivateTouchBarAPI {
    private typealias SetPresence = @convention(c) (CFString, Bool) -> Void
    private typealias ShowsCloseBox = @convention(c) (Bool) -> Void
    private typealias Present = @convention(c) (AnyClass, Selector, NSTouchBar, Int64, NSString) -> Void
    private typealias BarMessage = @convention(c) (AnyClass, Selector, NSTouchBar) -> Void
    private typealias ItemMessage = @convention(c) (AnyClass, Selector, NSTouchBarItem) -> Void

    private static let framework = dlopen(
        "/System/Library/PrivateFrameworks/DFRFoundation.framework/DFRFoundation", RTLD_NOW)

    private static let setPresence = symbol(
        "DFRElementSetControlStripPresenceForIdentifier", as: SetPresence.self)
    private static let showsCloseBox = symbol(
        "DFRSystemModalShowsCloseBoxWhenFrontMost", as: ShowsCloseBox.self)
    private static let presentBar = classMethod(
        NSTouchBar.self, "presentSystemModalTouchBar:placement:systemTrayItemIdentifier:", as: Present.self)
    private static let minimizeBar = classMethod(
        NSTouchBar.self, "minimizeSystemModalTouchBar:", as: BarMessage.self)
    private static let addTrayItem = classMethod(
        NSTouchBarItem.self, "addSystemTrayItem:", as: ItemMessage.self)

    static var isAvailable: Bool {
        setPresence != nil && presentBar != nil && minimizeBar != nil && addTrayItem != nil
    }

    static func addToControlStrip(_ item: NSTouchBarItem) {
        guard let addTrayItem else { return }
        addTrayItem.call(NSTouchBarItem.self, addTrayItem.selector, item)
        showInControlStrip(item.identifier)
    }

    static func showInControlStrip(_ identifier: NSTouchBarItem.Identifier) {
        setPresence?(identifier.rawValue as CFString, true)
    }

    /// La barra trae su propio botón de cerrar, así su estado no se desincroniza.
    static func hideSystemCloseBox() {
        showsCloseBox?(false)
    }

    /// `placement: 1` ocupa todo el ancho, incluida la Control Strip.
    static func present(_ bar: NSTouchBar, trayIdentifier: NSTouchBarItem.Identifier) {
        guard let presentBar else { return }
        presentBar.call(NSTouchBar.self, presentBar.selector, bar, 1, trayIdentifier.rawValue as NSString)
    }

    static func minimize(_ bar: NSTouchBar) {
        guard let minimizeBar else { return }
        minimizeBar.call(NSTouchBar.self, minimizeBar.selector, bar)
    }

    private static func symbol<T>(_ name: String, as type: T.Type) -> T? {
        guard let framework, let pointer = dlsym(framework, name) else { return nil }
        return unsafeBitCast(pointer, to: type)
    }

    private static func classMethod<T>(
        _ owner: AnyClass, _ name: String, as type: T.Type
    ) -> (call: T, selector: Selector)? {
        let selector = NSSelectorFromString(name)
        guard let method = class_getClassMethod(owner, selector) else { return nil }
        return (unsafeBitCast(method_getImplementation(method), to: type), selector)
    }
}
