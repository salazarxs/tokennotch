import Foundation

public enum TokenFormat {
    /// `950`, `124k`, `1.2M`.
    public static func short(_ tokens: Int) -> String {
        if tokens < 1000 { return "\(tokens)" }
        let thousands = Int((Double(tokens) / 1000).rounded())
        if thousands < 1000 { return "\(thousands)k" }
        let millions = String(format: "%.1f", Double(tokens) / 1_000_000)
        return (millions.hasSuffix(".0") ? String(millions.dropLast(2)) : millions) + "M"
    }
}

/// Los textos de la barra abierta.
public enum BarText {
    private static let maxProjectLength = 20

    public static func context(_ usage: SessionUsage?, showSize: Bool) -> String {
        guard let tokens = usage?.contextTokens else { return "ctx —" }
        var text = "ctx \(TokenFormat.short(tokens))"
        if showSize, let size = usage?.contextSize { text += "/\(TokenFormat.short(size))" }
        return text
    }

    /// El límite de 5 horas, que `/usage` llama "sesión actual".
    public static func fiveHour(_ window: LimitWindow?, now: Date, showReset: Bool,
                                timeZone: TimeZone = .current) -> String {
        guard let window, !window.isExpired(at: now) else { return "sesión —" }
        var text = "sesión \(PercentText.format(window.usedPercentage))"
        if showReset, let reset = window.resetsAt { text += " ↻\(time(reset, timeZone))" }
        return text
    }

    /// `↻17:10` si se reinicia hoy; si no, con el día: `↻mié 03:00`.
    public static func reset(_ date: Date, now: Date, timeZone: TimeZone = .current) -> String {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = timeZone
        if calendar.isDate(date, inSameDayAs: now) { return "↻\(time(date, timeZone))" }
        // Escritos aquí: la abreviatura del sistema cambia entre versiones de macOS.
        let weekdays = ["dom", "lun", "mar", "mié", "jue", "vie", "sáb"]
        return "↻\(weekdays[calendar.component(.weekday, from: date) - 1]) \(time(date, timeZone))"
    }

    private static func time(_ date: Date, _ timeZone: TimeZone) -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = timeZone
        formatter.dateFormat = "HH:mm"
        return formatter.string(from: date)
    }

    public static func week(_ window: LimitWindow?, now: Date) -> String {
        let current = window.flatMap { $0.isExpired(at: now) ? nil : $0.usedPercentage }
        return "sem \(PercentText.format(current))"
    }

    /// Qué está haciendo la sesión. `showToolName: false` oculta herramientas y comandos.
    public static func activity(_ session: Session?, now: Date, showToolName: Bool) -> String {
        guard let session else { return "Sin sesiones de Claude Code" }
        switch session.state {
        case .working:
            var text = Whimsy.verb(seed: session.id, at: now) + "…"
            if let start = session.turnStartedAt { text += " " + Elapsed.format(now.timeIntervalSince(start)) }
            if showToolName, let activity = session.activity { text += " · \(activity)" }
            return text
        case .waiting:
            guard showToolName else { return "Te espera" }
            guard let pending = session.pending else { return session.detail ?? "Te espera" }
            switch pending.tool {
            case "AskUserQuestion": return "Te hace una pregunta"
            case "ExitPlanMode": return "Revisa el plan"
            default:
                let tool = ActivitySummary.summarize(tool: pending.tool, input: [:])
                return tool.map { "Te pide permiso: \($0)" } ?? "Te espera"
            }
        case .done: return "Listo"
        case .idle: return "Inactiva"
        }
    }

    public static func picker(_ session: Session, sessionCount: Int, otherWaiting: Int) -> String {
        let project = session.project
        var text = project.count <= maxProjectLength
            ? project : project.prefix(maxProjectLength - 1) + "…"
        if sessionCount > 1 { text += " ▾" }
        if otherWaiting > 0 { text += " +\(otherWaiting)⚠" }
        return text
    }
}

public struct TrayPercent: Equatable {
    public var text: String
    public var isStale: Bool

    public init(text: String, isStale: Bool) {
        self.text = text
        self.isStale = isStale
    }
}

public enum TrayText {
    /// La métrica preferida; sin ese dato, la otra; sin ninguno, `nil`.
    public static func percent(_ metric: TrayMetric, limits: Limits, usage: SessionUsage?, now: Date) -> TrayPercent? {
        let limit = limits.fiveHour.flatMap { window in
            window.isExpired(at: now) ? nil
                : TrayPercent(text: PercentText.format(window.usedPercentage), isStale: window.isStale(at: now))
        }
        let context = usage?.contextPercentage.map { TrayPercent(text: PercentText.format($0), isStale: false) }
        return metric == .fiveHour ? limit ?? context : context ?? limit
    }
}

/// Qué datos secundarios caben en la fila.
public struct BarLayout: Equatable {
    public var showWeek: Bool
    public var showReset: Bool
    public var showContextSize: Bool

    public init(showWeek: Bool = true, showReset: Bool = true, showContextSize: Bool = true) {
        self.showWeek = showWeek
        self.showReset = showReset
        self.showContextSize = showContextSize
    }

    /// `width` mide la fila con la actividad en su ancho mínimo.
    public static func fit(available: Double, width: (BarLayout) -> Double) -> BarLayout {
        var layout = BarLayout()
        let removals: [WritableKeyPath<BarLayout, Bool>] = [\.showWeek, \.showReset, \.showContextSize]
        for removal in removals where width(layout) > available {
            layout[keyPath: removal] = false
        }
        return layout
    }
}
