import AppKit
import TouchbarAddonCore

/// El botón fijo de la Control Strip y la barra de la sesión elegida.
final class TouchBarController: NSObject, NSTouchBarDelegate {
    private static let trayIdentifier = NSTouchBarItem.Identifier("local.touchbar-addon.tray")
    private static let closeIdentifier = NSTouchBarItem.Identifier("local.touchbar-addon.close")
    private static let contentIdentifier = NSTouchBarItem.Identifier("local.touchbar-addon.content")
    private static let clearIdentifier = NSTouchBarItem.Identifier("local.touchbar-addon.clear")
    /// Cada cuánto se revisan cifras que envejecen o vencen sin que cambie ningún archivo.
    private static let agingInterval: TimeInterval = 15

    private let store: SessionStore
    private var policy = AttentionPolicy()
    private var selection = SessionSelection()
    private var showingList = false
    private var screensAsleep = false
    private var animationTimer: Timer?
    private var agingTimer: Timer?
    private var visibility: NSKeyValueObservation?
    private var shownTray: String?

    private lazy var trayButton = NSButton(title: "", target: self, action: #selector(tapTray))
    private let detail = SessionDetailView()
    private let listStack = NSStackView()
    private let listScroll = NSScrollView()
    private lazy var listRow: NSStackView = {
        let back = symbolButton("chevron.left", "Volver", #selector(tapBack))
        let row = NSStackView(views: [back, listScroll])
        row.orientation = .horizontal
        row.spacing = 8
        return row
    }()
    private lazy var bar: NSTouchBar = {
        let bar = NSTouchBar()
        bar.delegate = self
        bar.defaultItemIdentifiers = [Self.closeIdentifier, Self.contentIdentifier, Self.clearIdentifier]
        return bar
    }()

    init(store: SessionStore) {
        self.store = store
        super.init()
    }

    func install() {
        detail.pickerButton.target = self
        detail.pickerButton.action = #selector(tapPicker)
        detail.activityButton.target = self
        detail.activityButton.action = #selector(tapActivity)
        setUpList()

        trayButton.imagePosition = .imageOnly
        trayButton.imageScaling = .scaleNone
        let item = NSCustomTouchBarItem(identifier: Self.trayIdentifier)
        item.view = trayButton
        PrivateTouchBarAPI.addToControlStrip(item)

        // Al despertar, macOS a veces olvida el botón de la Control Strip.
        let center = NSWorkspace.shared.notificationCenter
        center.addObserver(self, selector: #selector(didWake), name: NSWorkspace.didWakeNotification, object: nil)
        center.addObserver(self, selector: #selector(screensDidSleep),
                           name: NSWorkspace.screensDidSleepNotification, object: nil)
        center.addObserver(self, selector: #selector(screensDidWake),
                           name: NSWorkspace.screensDidWakeNotification, object: nil)

        visibility = bar.observe(\.isVisible) { [weak self] _, _ in
            DispatchQueue.main.async { self?.redraw() }
        }
        agingTimer = Timer.scheduledTimer(withTimeInterval: Self.agingInterval, repeats: true) { [weak self] _ in
            self?.redraw()
        }
        store.observe { [weak self] in self?.storeChanged() }
        storeChanged()
    }

    private func setUpList() {
        listStack.orientation = .horizontal
        listStack.spacing = 8
        listScroll.documentView = listStack
        // Auto Layout calcula el ancho: los botones miden distinto dentro de la Touch Bar.
        listStack.translatesAutoresizingMaskIntoConstraints = false
        let visibleArea = listScroll.contentView
        NSLayoutConstraint.activate([
            listStack.leadingAnchor.constraint(equalTo: visibleArea.leadingAnchor),
            listStack.topAnchor.constraint(equalTo: visibleArea.topAnchor),
            listStack.bottomAnchor.constraint(equalTo: visibleArea.bottomAnchor),
        ])
    }

    // MARK: - Dibujo

    private func storeChanged() {
        if showingList { rebuildList() }
        redraw()
        switch policy.update(sessions: store.sessions,
                             autoExpand: store.config.autoExpandOnAttention,
                             barVisible: bar.isVisible) {
        case .expand: show()
        case .collapse: hide()
        case .none: break
        }
    }

    private func redraw() {
        let now = Date()
        let tray = updateTray(now: now)
        let shown = bar.isVisible ? updateDetail(now: now) : nil
        schedule(trayAnimating: tray.isAnimating, shown: shown)
    }

    private func frame(for session: Session?, now: Date) -> SpriteFrame {
        SpriteClock.frame(for: session, now: now, animate: store.config.animate)
    }

    /// El botón refleja la sesión más urgente.
    private func updateTray(now: Date) -> SpriteFrame {
        let urgent = store.sessions.first
        let frame = frame(for: urgent, now: now)
        let percent = TrayText.percent(store.config.trayMetric, limits: store.limits,
                                       usage: urgent.flatMap { store.usage[$0.id] }, now: now)
        let waiting = urgent?.state == .waiting
        let color: NSColor = percent?.isStale == true ? .systemGray : .white
        let key = "\(frame.pose)-\(frame.index)-\(percent?.text ?? "")-\(percent?.isStale == true)-\(waiting)"
        if key != shownTray {
            shownTray = key
            trayButton.image = TrayImage.make(frame, percent: percent?.text, color: color)
            trayButton.bezelColor = waiting
                ? NSColor.systemOrange.blended(withFraction: 0.35, of: .black) : nil
        }
        return frame
    }

    /// Devuelve la sesión mostrada y su cuadro, para saber si hace falta seguir animando.
    private func updateDetail(now: Date) -> (session: Session?, frame: SpriteFrame) {
        let session = selection.current(store.sessions)
        let frame = frame(for: session, now: now)
        detail.update(frame: frame, activity: BarText.activity(session, now: now,
                                                               showToolName: store.config.showToolName))
        if let session {
            let others = SessionSelection.otherWaiting(store.sessions, selected: session.id)
            detail.updatePicker(BarText.picker(session, sessionCount: store.sessions.count, otherWaiting: others),
                                dot: color(for: session.state))
        }
        detail.pickerButton.isHidden = session == nil
        detail.updateUsage(session.flatMap { store.usage[$0.id] }, limits: store.limits, now: now)
        return (session, frame)
    }

    /// Un solo temporizador, y solo mientras algo en pantalla cambia.
    private func schedule(trayAnimating: Bool, shown: (session: Session?, frame: SpriteFrame)?) {
        let interval: TimeInterval?
        if screensAsleep {
            interval = nil
        } else if shown?.frame.isAnimating == true || (shown == nil && trayAnimating) {
            interval = 1 / SpriteClock.framesPerSecond
        } else if shown?.session?.state == .working {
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

    private func rebuildList() {
        listStack.arrangedSubviews.forEach { $0.removeFromSuperview() }
        for session in store.sessions {
            let title = NSMutableAttributedString(
                string: "● \(SessionLabel.title(for: session, showToolName: false))",
                attributes: [.foregroundColor: NSColor.white, .font: NSFont.systemFont(ofSize: 15)])
            title.addAttribute(.foregroundColor, value: color(for: session.state),
                               range: NSRange(location: 0, length: 1))
            let button = NSButton(title: "", target: self, action: #selector(tapSession))
            button.attributedTitle = title
            button.identifier = NSUserInterfaceItemIdentifier(session.id)
            if session.id == selection.selected { button.bezelColor = .darkGray }
            button.setContentCompressionResistancePriority(.required, for: .horizontal)
            listStack.addArrangedSubview(button)
        }
        if store.sessions.isEmpty {
            listStack.addArrangedSubview(NSTextField(labelWithString: "Sin sesiones de Claude Code"))
        }
    }

    private func showList(_ show: Bool) {
        showingList = show
        if show { rebuildList() }
        listRow.isHidden = !show
        detail.isHidden = show
    }

    private func color(for state: SessionState) -> NSColor {
        switch state {
        case .waiting: return .systemOrange
        case .working: return .systemBlue
        case .done: return .systemGreen
        case .idle: return .systemGray
        }
    }

    // MARK: - Barra

    func touchBar(_ touchBar: NSTouchBar, makeItemForIdentifier identifier: NSTouchBarItem.Identifier) -> NSTouchBarItem? {
        let item = NSCustomTouchBarItem(identifier: identifier)
        switch identifier {
        case Self.closeIdentifier:
            item.view = symbolButton("xmark", "Cerrar", #selector(tapClose))
        case Self.contentIdentifier:
            item.view = contentView()
        case Self.clearIdentifier:
            item.view = symbolButton("trash", "Limpiar terminadas", #selector(tapClear))
        default:
            return nil
        }
        return item
    }

    /// La fila de detalle y la lista ocupan el mismo sitio; se muestra una a la vez.
    private func contentView() -> NSView {
        let container = NSView()
        container.translatesAutoresizingMaskIntoConstraints = false
        container.heightAnchor.constraint(equalToConstant: 30).isActive = true
        for view in [detail, listRow] {
            view.translatesAutoresizingMaskIntoConstraints = false
            container.addSubview(view)
            NSLayoutConstraint.activate([
                view.leadingAnchor.constraint(equalTo: container.leadingAnchor),
                view.trailingAnchor.constraint(equalTo: container.trailingAnchor),
                view.topAnchor.constraint(equalTo: container.topAnchor),
                view.bottomAnchor.constraint(equalTo: container.bottomAnchor),
            ])
        }
        listRow.isHidden = !showingList
        detail.isHidden = showingList
        return container
    }

    private func symbolButton(_ symbol: String, _ label: String, _ action: Selector) -> NSButton {
        guard let image = NSImage(systemSymbolName: symbol, accessibilityDescription: label) else {
            return NSButton(title: label, target: self, action: action)
        }
        return NSButton(image: image, target: self, action: action)
    }

    private func show() {
        _ = selection.opening(store.sessions)
        showList(false)
        _ = updateDetail(now: Date())
        PrivateTouchBarAPI.hideSystemCloseBox()
        PrivateTouchBarAPI.present(bar, trayIdentifier: Self.trayIdentifier)
        // El ancho real se conoce después de presentar la barra.
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.1) { [weak self] in self?.redraw() }
    }

    private func hide() {
        PrivateTouchBarAPI.minimize(bar)
        PrivateTouchBarAPI.showInControlStrip(Self.trayIdentifier)
        DispatchQueue.main.async { [weak self] in self?.redraw() }
    }

    // MARK: - Toques

    @objc private func tapTray() {
        policy.userChangedBar()
        show()
    }

    @objc private func tapClose() {
        policy.userChangedBar()
        hide()
    }

    @objc private func tapClear() {
        store.removeFinished()
    }

    @objc private func tapPicker() {
        guard store.sessions.count > 1 else { return }
        policy.userChangedBar()
        showList(true)
    }

    @objc private func tapBack() {
        showList(false)
        redraw()
    }

    @objc private func tapSession(_ sender: NSButton) {
        guard let id = sender.identifier?.rawValue else { return }
        policy.userChangedBar()
        selection.choose(id)
        showList(false)
        redraw()
    }

    /// Lleva a la terminal de la sesión mostrada.
    @objc private func tapActivity() {
        guard let session = selection.current(store.sessions) else { return }
        policy.userChangedBar()
        hide()
        if let application = TerminalResolver.application(configured: store.config.terminalApp, session: session) {
            TerminalActivator.activate(application)
        }
    }

    @objc private func didWake() {
        PrivateTouchBarAPI.showInControlStrip(Self.trayIdentifier)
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
