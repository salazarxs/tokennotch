import AppKit
import TouchbarAddonCore

/// El panel que se abre desde la barra de menú: sesiones, límites y acciones.
final class SessionPanelView: NSView {
    static let spritePixel: CGFloat = 1.5
    private static let width: CGFloat = 360
    private static let visibleRows = 6

    var onSelect: (String) -> Void = { _ in }
    var onPin: (String) -> Void = { _ in }
    var onClear: () -> Void = {}
    var onQuit: () -> Void = {}

    private let rowsStack = FlippedStackView()
    private let rowsScroll = NSScrollView()
    private lazy var rowsHeight = rowsScroll.heightAnchor.constraint(equalToConstant: SessionRowView.height)
    private let emptyLabel = NSTextField(labelWithString: "Sin sesiones de Claude Code")
    private var rows: [SessionRowView] = []
    private let limitViews = [LimitRowView(), LimitRowView()]
    private let noteLabel = NSTextField(labelWithString: "")

    init() {
        super.init(frame: .zero)
        rowsStack.orientation = .vertical
        rowsStack.spacing = 0
        rowsStack.translatesAutoresizingMaskIntoConstraints = false
        rowsScroll.documentView = rowsStack
        rowsScroll.drawsBackground = false
        rowsScroll.hasVerticalScroller = true
        rowsScroll.autohidesScrollers = true
        let visible = rowsScroll.contentView
        NSLayoutConstraint.activate([
            rowsStack.leadingAnchor.constraint(equalTo: visible.leadingAnchor),
            rowsStack.trailingAnchor.constraint(equalTo: visible.trailingAnchor),
            rowsStack.topAnchor.constraint(equalTo: visible.topAnchor),
            rowsHeight,
        ])
        for label in [emptyLabel, noteLabel] {
            label.textColor = .secondaryLabelColor
            label.font = .systemFont(ofSize: 12)
        }

        let clear = NSButton(title: "Limpiar terminadas", target: self, action: #selector(tapClear))
        let quit = NSButton(title: "Salir", target: self, action: #selector(tapQuit))
        [clear, quit].forEach { $0.controlSize = .small }
        let footer = NSStackView(views: [clear, NSView(), quit])

        let column = NSStackView(views: [emptyLabel, rowsScroll, separator()] + limitViews
                                 + [noteLabel, separator(), footer])
        column.orientation = .vertical
        column.alignment = .leading
        column.spacing = 8
        column.edgeInsets = NSEdgeInsets(top: 10, left: 12, bottom: 10, right: 12)
        column.translatesAutoresizingMaskIntoConstraints = false
        addSubview(column)
        NSLayoutConstraint.activate([
            column.leadingAnchor.constraint(equalTo: leadingAnchor),
            column.trailingAnchor.constraint(equalTo: trailingAnchor),
            column.topAnchor.constraint(equalTo: topAnchor),
            column.bottomAnchor.constraint(equalTo: bottomAnchor),
            widthAnchor.constraint(equalToConstant: Self.width),
        ])
        for view in column.arrangedSubviews where view !== emptyLabel && view !== noteLabel {
            view.widthAnchor.constraint(equalTo: column.widthAnchor, constant: -24).isActive = true
        }
    }

    required init?(coder: NSCoder) { fatalError("no se usa desde un nib") }

    /// `frames` va en el mismo orden que `sessions`. Devuelve `true` si cambió el tamaño.
    @discardableResult
    func update(sessions: [PanelRow], frames: [SpriteFrame], limits: [LimitRow], note: String?) -> Bool {
        let before = (rows.map(\.id), emptyLabel.isHidden, noteLabel.isHidden)
        // Solo se rehacen las filas si cambian las sesiones o su orden.
        if rows.map(\.id) != sessions.map(\.id) {
            rows.forEach { $0.removeFromSuperview() }
            rows = sessions.map { row in
                let view = SessionRowView(id: row.id)
                view.onClick = { [weak self] in self?.onSelect(row.id) }
                view.onPin = { [weak self] in self?.onPin(row.id) }
                return view
            }
            for view in rows {
                rowsStack.addArrangedSubview(view)
                view.widthAnchor.constraint(equalTo: rowsStack.widthAnchor).isActive = true
            }
            rowsHeight.constant = CGFloat(min(rows.count, Self.visibleRows)) * SessionRowView.height
        }
        for (index, view) in rows.enumerated() {
            view.update(sessions[index], frame: frames[index])
        }
        emptyLabel.isHidden = !sessions.isEmpty
        rowsScroll.isHidden = sessions.isEmpty
        for (view, row) in zip(limitViews, limits) { view.update(row) }
        noteLabel.stringValue = note ?? ""
        noteLabel.isHidden = note == nil
        return before != (rows.map(\.id), emptyLabel.isHidden, noteLabel.isHidden)
    }

    private func separator() -> NSBox {
        let box = NSBox()
        box.boxType = .separator
        return box
    }

    @objc private func tapClear() { onClear() }
    @objc private func tapQuit() { onQuit() }
}

/// Con el origen arriba, la lista empieza por la primera fila al desplazarse.
private final class FlippedStackView: NSStackView {
    override var isFlipped: Bool { true }
}

/// Una sesión: personaje, proyecto, contexto, actividad y el botón de fijar.
final class SessionRowView: NSView {
    static let height: CGFloat = 44

    let id: String
    var onClick: () -> Void = {}
    var onPin: () -> Void = {}

    private let spriteView = NSImageView()
    private let projectLabel = NSTextField(labelWithString: "")
    private let contextLabel = NSTextField(labelWithString: "")
    private let activityLabel = NSTextField(labelWithString: "")
    private lazy var pinButton = NSButton(title: "", target: self, action: #selector(tapPin))
    private var shownRow: PanelRow?
    private var shownImage: NSImage?

    init(id: String) {
        self.id = id
        super.init(frame: .zero)
        wantsLayer = true
        layer?.cornerRadius = 6
        projectLabel.font = .systemFont(ofSize: 13, weight: .semibold)
        contextLabel.font = .monospacedDigitSystemFont(ofSize: 11, weight: .regular)
        contextLabel.textColor = .secondaryLabelColor
        activityLabel.font = .monospacedDigitSystemFont(ofSize: 12, weight: .regular)
        for label in [projectLabel, activityLabel] {
            label.lineBreakMode = .byTruncatingTail
            label.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        }
        contextLabel.setContentCompressionResistancePriority(.required, for: .horizontal)
        pinButton.isBordered = false
        pinButton.imagePosition = .imageOnly

        let sprite = SpriteRenderer.size(pixel: SessionPanelView.spritePixel)
        for view in [spriteView, projectLabel, contextLabel, activityLabel, pinButton] as [NSView] {
            view.translatesAutoresizingMaskIntoConstraints = false
            addSubview(view)
        }
        NSLayoutConstraint.activate([
            heightAnchor.constraint(equalToConstant: Self.height),
            spriteView.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 4),
            spriteView.centerYAnchor.constraint(equalTo: centerYAnchor),
            spriteView.widthAnchor.constraint(equalToConstant: sprite.width),
            spriteView.heightAnchor.constraint(equalToConstant: sprite.height),
            pinButton.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -4),
            pinButton.centerYAnchor.constraint(equalTo: centerYAnchor),
            pinButton.widthAnchor.constraint(equalToConstant: 22),
            projectLabel.leadingAnchor.constraint(equalTo: spriteView.trailingAnchor, constant: 10),
            projectLabel.topAnchor.constraint(equalTo: topAnchor, constant: 5),
            contextLabel.firstBaselineAnchor.constraint(equalTo: projectLabel.firstBaselineAnchor),
            contextLabel.trailingAnchor.constraint(equalTo: pinButton.leadingAnchor, constant: -6),
            projectLabel.trailingAnchor.constraint(lessThanOrEqualTo: contextLabel.leadingAnchor, constant: -8),
            activityLabel.leadingAnchor.constraint(equalTo: projectLabel.leadingAnchor),
            activityLabel.topAnchor.constraint(equalTo: projectLabel.bottomAnchor, constant: 2),
            activityLabel.trailingAnchor.constraint(lessThanOrEqualTo: pinButton.leadingAnchor, constant: -6),
        ])
        setAccessibilityElement(true)
        setAccessibilityRole(.button)
    }

    required init?(coder: NSCoder) { fatalError("no se usa desde un nib") }

    /// Cambia solo lo que es distinto: se llama en cada cuadro de la animación.
    func update(_ row: PanelRow, frame: SpriteFrame) {
        let light = effectiveAppearance.bestMatch(from: [.aqua, .darkAqua]) != .darkAqua
        let image = SpriteRenderer.image(frame, pixel: SessionPanelView.spritePixel, light: light)
        if image !== shownImage {
            shownImage = image
            spriteView.image = image
        }
        guard row != shownRow else { return }
        shownRow = row
        projectLabel.stringValue = row.project
        contextLabel.stringValue = row.context
        activityLabel.stringValue = row.activity
        activityLabel.textColor = row.state == .waiting ? .systemOrange : .secondaryLabelColor
        let label = row.isPinned ? "Dejar de fijar" : "Mostrar esta sesión en la barra de menú"
        pinButton.image = NSImage(systemSymbolName: row.isPinned ? "pin.fill" : "pin",
                                  accessibilityDescription: label)
        pinButton.contentTintColor = row.isPinned ? .controlAccentColor : .secondaryLabelColor
        pinButton.toolTip = label
        toolTip = "Ir a la terminal"
        setAccessibilityLabel("\(row.project), \(row.activity)")
    }

    // Toda la fila es pulsable, salvo el botón de fijar.
    override func hitTest(_ point: NSPoint) -> NSView? {
        guard let hit = super.hitTest(point) else { return nil }
        return hit.isDescendant(of: pinButton) ? hit : self
    }

    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
    override func mouseDown(with event: NSEvent) {}

    override func mouseUp(with event: NSEvent) {
        if bounds.contains(convert(event.locationInWindow, from: nil)) { onClick() }
    }

    override func accessibilityPerformPress() -> Bool {
        onClick()
        return true
    }

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        trackingAreas.forEach(removeTrackingArea)
        addTrackingArea(NSTrackingArea(rect: bounds, options: [.mouseEnteredAndExited, .activeAlways],
                                       owner: self))
    }

    override func mouseEntered(with event: NSEvent) {
        layer?.backgroundColor = NSColor.gray.withAlphaComponent(0.18).cgColor
    }

    override func mouseExited(with event: NSEvent) {
        layer?.backgroundColor = nil
    }

    @objc private func tapPin() { onPin() }
}

/// Nombre, barra, porcentaje y hora de reinicio de un límite.
private final class LimitRowView: NSStackView {
    private let nameLabel = NSTextField(labelWithString: "")
    private let bar = LimitBarView()
    private let percentLabel = NSTextField(labelWithString: "")
    private let resetLabel = NSTextField(labelWithString: "")
    private var shown: LimitRow?

    init() {
        super.init(frame: .zero)
        orientation = .horizontal
        spacing = 8
        let widths: [(NSTextField, CGFloat)] = [(nameLabel, 52), (percentLabel, 40), (resetLabel, 78)]
        for (label, width) in widths {
            label.font = .monospacedDigitSystemFont(ofSize: 12, weight: .regular)
            label.widthAnchor.constraint(equalToConstant: width).isActive = true
        }
        percentLabel.alignment = .right
        resetLabel.alignment = .right
        resetLabel.textColor = .secondaryLabelColor
        bar.heightAnchor.constraint(equalToConstant: 8).isActive = true
        [nameLabel, bar, percentLabel, resetLabel].forEach(addArrangedSubview)
    }

    required init?(coder: NSCoder) { fatalError("no se usa desde un nib") }

    func update(_ row: LimitRow) {
        guard row != shown else { return }
        shown = row
        nameLabel.stringValue = row.name
        percentLabel.stringValue = row.percent
        resetLabel.stringValue = row.reset
        // Una cifra antigua se atenúa para que no pase por actual.
        percentLabel.textColor = row.isStale ? .systemGray : .labelColor
        bar.fraction = row.fraction
        bar.isStale = row.isStale
    }
}

private final class LimitBarView: NSView {
    var fraction: Double? { didSet { needsDisplay = true } }
    var isStale = false { didSet { needsDisplay = true } }

    override func draw(_ dirtyRect: NSRect) {
        let radius = bounds.height / 2
        NSColor.gray.withAlphaComponent(0.3).setFill()
        NSBezierPath(roundedRect: bounds, xRadius: radius, yRadius: radius).fill()
        guard let fraction, fraction > 0 else { return }
        var filled = bounds
        filled.size.width = max(bounds.height, bounds.width * CGFloat(fraction))
        color(fraction).setFill()
        NSBezierPath(roundedRect: filled, xRadius: radius, yRadius: radius).fill()
    }

    private func color(_ fraction: Double) -> NSColor {
        if isStale { return .systemGray }
        if fraction >= 0.9 { return .systemRed }
        if fraction >= 0.75 { return .systemOrange }
        return NSColor(srgbRed: 0.85, green: 0.47, blue: 0.34, alpha: 1) // el color del personaje
    }
}
