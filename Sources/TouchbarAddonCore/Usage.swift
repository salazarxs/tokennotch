import Foundation

/// Una ventana de uso de la cuenta (5 horas o semanal).
public struct LimitWindow: Codable, Equatable {
    private static let staleAfter: TimeInterval = 15 * 60

    public var usedPercentage: Double
    public var resetsAt: Date?
    /// Cuándo se supo esta cifra.
    public var updatedAt: Date

    public init(usedPercentage: Double, resetsAt: Date?, updatedAt: Date) {
        self.usedPercentage = usedPercentage
        self.resetsAt = resetsAt
        self.updatedAt = updatedAt
    }

    /// Ya se reinició: la cifra no vale.
    public func isExpired(at now: Date) -> Bool {
        resetsAt.map { $0 <= now } ?? false
    }

    /// Cifra antigua: se muestra atenuada.
    public func isStale(at now: Date) -> Bool {
        now.timeIntervalSince(updatedAt) > Self.staleAfter
    }
}

public struct Limits: Codable, Equatable {
    public var fiveHour: LimitWindow?
    public var sevenDay: LimitWindow?

    public init(fiveHour: LimitWindow? = nil, sevenDay: LimitWindow? = nil) {
        self.fiveHour = fiveHour
        self.sevenDay = sevenDay
    }

    /// Varias sesiones informan los mismos límites y alguna puede ir atrasada.
    public func merged(with new: Limits) -> Limits {
        Limits(fiveHour: Self.merge(fiveHour, new.fiveHour), sevenDay: Self.merge(sevenDay, new.sevenDay))
    }

    private static func merge(_ old: LimitWindow?, _ new: LimitWindow?) -> LimitWindow? {
        guard let old else { return new }
        guard let new else { return old }
        if let oldReset = old.resetsAt, let newReset = new.resetsAt {
            if newReset != oldReset { return newReset > oldReset ? new : old }
            // Dentro de una ventana el uso solo sube.
            return new.usedPercentage >= old.usedPercentage ? new : old
        }
        return new
    }
}

/// Contexto de una sesión según su línea de estado.
public struct SessionUsage: Codable, Equatable {
    public var sessionId: String
    public var contextTokens: Int?
    public var contextSize: Int?
    public var contextPercentage: Double?
    public var updatedAt: Date

    public init(sessionId: String, contextTokens: Int?, contextSize: Int?,
                contextPercentage: Double?, updatedAt: Date) {
        self.sessionId = sessionId
        self.contextTokens = contextTokens
        self.contextSize = contextSize
        self.contextPercentage = contextPercentage
        self.updatedAt = updatedAt
    }
}

/// El JSON que Claude Code entrega por stdin al comando `statusLine`.
public struct StatuslineInput: Equatable {
    public var usage: SessionUsage
    public var limits: Limits

    public static func decode(_ data: Data, now: Date = Date()) -> StatuslineInput? {
        guard let object = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any],
              let sessionId = object["session_id"] as? String, !sessionId.isEmpty
        else { return nil }

        let context = object["context_window"] as? [String: Any] ?? [:]
        let size = (context["context_window_size"] as? Int).flatMap { $0 > 0 ? $0 : nil }
        // `current_usage: null` es el inicio o justo después de `/compact`.
        let empty = context["current_usage"] is NSNull
        let tokens = empty ? nil : (context["total_input_tokens"] as? Int).flatMap { $0 > 0 ? $0 : nil }
        var percentage: Double?
        if let tokens {
            percentage = context["used_percentage"] as? Double
                ?? size.map { Double(tokens) * 100 / Double($0) }
        }

        let rates = object["rate_limits"] as? [String: Any] ?? [:]
        func window(_ key: String) -> LimitWindow? {
            guard let values = rates[key] as? [String: Any],
                  let used = values["used_percentage"] as? Double else { return nil }
            return LimitWindow(usedPercentage: used, resetsAt: date(values["resets_at"]), updatedAt: now)
        }

        return StatuslineInput(
            usage: SessionUsage(sessionId: sessionId, contextTokens: tokens, contextSize: size,
                                contextPercentage: percentage, updatedAt: now),
            limits: Limits(fiveHour: window("five_hour"), sevenDay: window("seven_day")))
    }

    /// Segundos desde 1970 o texto ISO 8601.
    private static func date(_ value: Any?) -> Date? {
        if let seconds = value as? Double { return Date(timeIntervalSince1970: seconds) }
        return (value as? String).flatMap { ISO8601DateFormatter().date(from: $0) }
    }
}

public enum StatuslineText {
    /// `ctx 62% · 5h 34% · sem 12%`, sin lo que falte o ya haya vencido.
    public static func line(usage: SessionUsage, limits: Limits, now: Date = Date()) -> String {
        func part(_ name: String, _ value: Double?) -> String? {
            value.map { "\(name) \(PercentText.format($0))" }
        }
        func current(_ window: LimitWindow?) -> Double? {
            window.flatMap { $0.isExpired(at: now) ? nil : $0.usedPercentage }
        }
        return [part("ctx", usage.contextPercentage),
                part("5h", current(limits.fiveHour)),
                part("sem", current(limits.sevenDay))]
            .compactMap { $0 }
            .joined(separator: " · ")
    }
}

public enum PercentText {
    public static func format(_ value: Double?) -> String {
        guard let value, value.isFinite else { return "—" }
        return "\(Int(min(max(value, 0), 999).rounded()))%"
    }
}
