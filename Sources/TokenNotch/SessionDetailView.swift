import AppKit
import TouchbarAddonCore

/// La fila de la sesión elegida: selector, actividad animada y cifras de uso.
final class SessionDetailView: NSStackView {
    /// De qué dependen las cifras: se recalculan como mucho una vez por segundo.
    private struct UsageKey: Equatable {
        var usage: SessionUsage?
        var limits: Limits
        var second: Int
        var width: CGFloat
        var picker: String
    }

    static let spritePixel: CGFloat = 2
    private static let activityMinimum: CGFloat = 240
    private static let font = NSFont.monospacedDigitSystemFont(ofSize: 14, weight: .regular)

    let pickerButton = NSButton(title: "", target: nil, action: nil)
    let activityButton = NSButton(title: "", target: nil, action: nil)
    private let contextLabel = NSTextField(labelWithString: "")
    private let fiveHourLabel = NSTextField(labelWithString: "")
    private let weekLabel = NSTextField(labelWithString: "")
    private var shownFrame: SpriteFrame?
    private var shownActivity: String?
    private var shownPicker: (title: String, dot: NSColor)?
    private var shownUsage: UsageKey?

    init() {
        super.init(frame: .zero)
        orientation = .horizontal
        spacing = 12
        activityButton.imagePosition = .imageLeading
        activityButton.imageScaling = .scaleNone
        activityButton.alignment = .left
        // La actividad ocupa lo que sobra y es lo primero que se recorta.
        activityButton.setContentHuggingPriority(NSLayoutConstraint.Priority(1), for: .horizontal)
        activityButton.setContentCompressionResistancePriority(NSLayoutConstraint.Priority(1), for: .horizontal)
        let labels = [contextLabel, fiveHourLabel, weekLabel]
        for view in [pickerButton, activityButton] + labels as [NSView] { addArrangedSubview(view) }
        for view in [pickerButton] + labels as [NSView] {
            view.setContentCompressionResistancePriority(.required, for: .horizontal)
            view.setContentHuggingPriority(.required, for: .horizontal)
        }
    }

    required init?(coder: NSCoder) { fatalError("no se usa desde un nib") }

    /// Cambia solo el dibujo y el texto, y solo si son distintos.
    func update(frame: SpriteFrame, activity: String) {
        if frame != shownFrame {
            shownFrame = frame
            activityButton.image = SpriteRenderer.image(frame, pixel: Self.spritePixel)
        }
        if activity != shownActivity {
            shownActivity = activity
            let style = NSMutableParagraphStyle()
            style.lineBreakMode = .byTruncatingTail
            activityButton.attributedTitle = NSAttributedString(string: " " + activity, attributes: [
                .foregroundColor: NSColor.white, .font: Self.font, .paragraphStyle: style,
            ])
        }
    }

    func updatePicker(_ title: String, dot: NSColor) {
        if let shown = shownPicker, shown == (title, dot) { return }
        shownPicker = (title, dot)
        let text = NSMutableAttributedString(string: "● \(title)", attributes: [
            .foregroundColor: NSColor.white, .font: Self.font,
        ])
        text.addAttribute(.foregroundColor, value: dot, range: NSRange(location: 0, length: 1))
        pickerButton.attributedTitle = text
    }

    func updateUsage(_ usage: SessionUsage?, limits: Limits, now: Date) {
        let key = UsageKey(usage: usage, limits: limits, second: Int(now.timeIntervalSince1970),
                           width: bounds.width, picker: shownPicker?.title ?? "")
        guard key != shownUsage else { return }
        shownUsage = key
        let layout = BarLayout.fit(available: bounds.width > 0 ? Double(bounds.width) : .greatestFiniteMagnitude) {
            let texts = self.usageTexts(usage, limits: limits, now: now, layout: $0)
            let widths = texts.map { Double($0.size().width) + 4 }
            let fixed = Double(self.pickerButton.intrinsicContentSize.width + Self.activityMinimum)
            return fixed + widths.reduce(0, +) + Double(self.spacing) * Double(widths.count + 1)
        }
        let texts = usageTexts(usage, limits: limits, now: now, layout: layout)
        contextLabel.attributedStringValue = texts[0]
        fiveHourLabel.attributedStringValue = texts[1]
        weekLabel.isHidden = !layout.showWeek
        if layout.showWeek { weekLabel.attributedStringValue = texts[2] }
    }

    private func usageTexts(_ usage: SessionUsage?, limits: Limits, now: Date,
                            layout: BarLayout) -> [NSAttributedString] {
        func text(_ string: String, _ color: NSColor) -> NSAttributedString {
            NSAttributedString(string: string, attributes: [.foregroundColor: color, .font: Self.font])
        }
        // Una cifra antigua se atenúa para que no pase por actual.
        func color(_ window: LimitWindow?, fresh: NSColor) -> NSColor {
            window?.isStale(at: now) == true ? .systemGray : fresh
        }
        var texts = [
            text(BarText.context(usage, showSize: layout.showContextSize), .white),
            text(BarText.fiveHour(limits.fiveHour, now: now, showReset: layout.showReset),
                 color(limits.fiveHour, fresh: .white)),
        ]
        if layout.showWeek {
            texts.append(text(BarText.week(limits.sevenDay, now: now),
                              color(limits.sevenDay, fresh: .secondaryLabelColor)))
        }
        return texts
    }
}
