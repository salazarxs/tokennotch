import AppKit
import TouchbarAddonCore

/// El ítem de la barra de menú y su panel.
final class MenuBarController: NSObject, NSPopoverDelegate {
    private static let spritePixel: CGFloat = 1.5 // 21 pt de alto
    /// Menos que en la Touch Bar: macOS redibuja el ícono en cada pantalla y gasta más.
    private static let framesPerSecond = 4.0
    /// Cada cuánto se revisan cifras que envejecen o vencen sin que cambie ningún archivo.
    private static let agingInterval: TimeInterval = 15

    private let store: SessionStore
    private var pin = PinnedSession()
    private var statusItem: NSStatusItem?
    private var screensAsleep = false
    private var animationTimer: Timer?
    private var agingTimer: Timer?
    private var appearance: NSKeyValueObservation?
    private var shownImage: NSImage?
    private var shownState: MenuBarState?

    private let panel = SessionPanelView()
    private lazy var popover: NSPopover = {
        let controller = NSViewController()
        controller.view = panel
        let popover = NSPopover()
        popover.contentViewController = controller
        popover.behavior = .transient
        popover.delegate = self
        return popover
    }()

    init(store: SessionStore) {
        self.store = store
        super.init()
    }

    func install() {
        let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        statusItem = item
        item.button?.target = self
        item.button?.action = #selector(togglePanel)
        item.button?.toolTip = "Claude Code"
        // El tema de la barra de menú cambia con el fondo de pantalla.
        appearance = item.button?.observe(\.effectiveAppearance) { [weak self] _, _ in
            DispatchQueue.main.async { self?.redraw() }
        }

        panel.onSelect = { [weak self] id in self?.open(id) }
        panel.onPin = { [weak self] id in
            self?.pin.toggle(id)
            self?.redraw()
        }
        panel.onClear = { [weak self] in self?.store.removeFinished() }
        panel.onQuit = { NSApp.terminate(nil) }

        let center = NSWorkspace.shared.notificationCenter
        center.addObserver(self, selector: #selector(screensDidSleep),
                           name: NSWorkspace.screensDidSleepNotification, object: nil)
        center.addObserver(self, selector: #selector(screensDidWake),
                           name: NSWorkspace.screensDidWakeNotification, object: nil)
        agingTimer = Timer.scheduledTimer(withTimeInterval: Self.agingInterval, repeats: true) { [weak self] _ in
            self?.redraw()
        }
        store.observe { [weak self] in self?.redraw() }
        redraw()
    }

    // MARK: - Dibujo

    private func redraw() {
        let now = Date()
        let button = updateButton(now: now)
        let rows = popover.isShown ? updatePanel(now: now) : []
        schedule(animating: button.isAnimating || rows.contains { $0.isAnimating },
                 counting: popover.isShown && store.sessions.contains { $0.state == .working })
    }

    private func updateButton(now: Date) -> SpriteFrame {
        let shown = pin.shown(store.sessions)
        let frame = frame(for: shown, now: now)
        guard let button = statusItem?.button else { return frame }
        let light = button.effectiveAppearance.bestMatch(from: [.aqua, .darkAqua]) != .darkAqua
        let image = SpriteRenderer.image(frame, pixel: Self.spritePixel, light: light)
        if image !== shownImage {
            shownImage = image
            button.image = image
        }
        let state = MenuBarState.make(shown: shown, visible: store.sessions, limits: store.limits,
                                      usage: store.usage, metric: store.config.trayMetric, now: now)
        if state != shownState {
            shownState = state
            let color: NSColor = state.isWaiting ? .systemOrange
                : state.isStale ? .secondaryLabelColor : .labelColor
            button.attributedTitle = NSAttributedString(
                string: state.title.isEmpty ? "" : " \(state.title)",
                attributes: [.foregroundColor: color,
                             .font: NSFont.monospacedDigitSystemFont(ofSize: 12, weight: .regular)])
            button.imagePosition = state.title.isEmpty ? .imageOnly : .imageLeading
            button.setAccessibilityLabel("Claude Code \(state.title)")
        }
        return frame
    }

    private func updatePanel(now: Date) -> [SpriteFrame] {
        let rows = PanelModel.rows(store.sessions, usage: store.usage, pinned: pin.id,
                                   showToolName: store.config.showToolName, now: now)
        let frames = rows.map { row in frame(for: store.sessions.first { $0.id == row.id }, now: now) }
        let resized = panel.update(sessions: rows, frames: frames,
                                   limits: PanelModel.limits(store.limits, now: now),
                                   note: PanelModel.note(store.limits, now: now))
        if resized { fitPopover() }
        return frames
    }

    private func fitPopover() {
        panel.layoutSubtreeIfNeeded()
        popover.contentSize = panel.fittingSize
    }

    private func frame(for session: Session?, now: Date) -> SpriteFrame {
        SpriteClock.frame(for: session, now: now, animate: store.config.animate,
                          framesPerSecond: Self.framesPerSecond)
    }

    /// Un solo temporizador, y solo mientras algo en pantalla cambia.
    private func schedule(animating: Bool, counting: Bool) {
        let interval: TimeInterval?
        if screensAsleep {
            interval = nil
        } else if animating {
            interval = 1 / Self.framesPerSecond
        } else if counting {
            interval = 1 // sin animación, pero el tiempo transcurrido avanza
        } else {
            interval = nil
        }
        guard interval != animationTimer?.timeInterval else { return }
        animationTimer?.invalidate()
        animationTimer = interval.map { interval in
            let timer = Timer(timeInterval: interval, repeats: true) { [weak self] _ in self?.redraw() }
            timer.tolerance = interval / 5
            RunLoop.main.add(timer, forMode: .common)
            return timer
        }
    }

    // MARK: - Acciones

    @objc private func togglePanel() {
        guard let button = statusItem?.button else { return }
        if popover.isShown {
            popover.performClose(nil)
            return
        }
        _ = updatePanel(now: Date())
        fitPopover()
        popover.show(relativeTo: button.bounds, of: button, preferredEdge: .minY)
        // Sin activar la app, el panel no se cierra al hacer clic fuera.
        NSApp.activate(ignoringOtherApps: true)
        redraw()
    }

    /// Lleva a la terminal de la sesión elegida.
    private func open(_ id: String) {
        popover.performClose(nil)
        guard let session = store.sessions.first(where: { $0.id == id }),
              let application = TerminalResolver.application(configured: store.config.terminalApp, session: session)
        else { return }
        TerminalActivator.activate(application)
    }

    func popoverDidClose(_ notification: Notification) {
        redraw()
    }

    @objc private func screensDidSleep() {
        screensAsleep = true
        redraw()
    }

    @objc private func screensDidWake() {
        screensAsleep = false
        redraw()
    }
}
