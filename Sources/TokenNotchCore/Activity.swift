import Foundation

/// Una línea corta que dice qué está haciendo una herramienta.
public enum ActivitySummary {
    public static let maxLength = 40

    /// `nil` sin nombre de herramienta. El resultado puede contener parte de un comando.
    public static func summarize(tool: String?, input: [String: Any]) -> String? {
        guard let tool, !tool.isEmpty else { return nil }
        if tool.hasPrefix("mcp__") {
            let parts = tool.dropFirst("mcp__".count).components(separatedBy: "__")
            if parts.count >= 2 {
                return shorten("\(parts[0]): \(parts.dropFirst().joined(separator: "__"))")
            }
        }
        let argument = oneLine(detail(tool: tool, input: input) ?? "")
        return shorten(argument.isEmpty ? tool : "\(tool): \(argument)")
    }

    private static func detail(tool: String, input: [String: Any]) -> String? {
        func text(_ key: String) -> String? { input[key] as? String }
        switch tool {
        case "Bash": return text("command")
        case "Edit", "Write", "Read", "MultiEdit", "NotebookEdit":
            return (text("file_path") ?? text("notebook_path")).map { ($0 as NSString).lastPathComponent }
        case "Grep", "Glob": return text("pattern")
        case "Agent", "Task": return text("description")
        case "WebFetch": return text("url").flatMap { URL(string: $0)?.host }
        default: return nil
        }
    }

    private static func oneLine(_ text: String) -> String {
        text.split(whereSeparator: { $0.isWhitespace }).joined(separator: " ")
    }

    private static func shorten(_ text: String) -> String {
        text.count <= maxLength ? text : text.prefix(maxLength - 1) + "…"
    }
}

/// Los verbos que acompañan a Claude mientras piensa.
public enum Whimsy {
    public static let verbs = [
        "Cocinando", "Horneando", "Cavilando", "Rumiando", "Tramando", "Amasando",
        "Destilando", "Sazonando", "Maquinando", "Hirviendo", "Batiendo", "Meditando",
    ]
    private static let secondsPerVerb = 4.0

    /// Cada sesión recorre la lista en un orden fijo que sale de su id
    /// (`hashValue` cambiaría en cada arranque).
    public static func verb(seed: String, at date: Date) -> String {
        let offset = seed.unicodeScalars.reduce(0) { $0 + Int($1.value) }
        let step = Int(max(0, date.timeIntervalSince1970) / secondsPerVerb)
        return verbs[(offset + step) % verbs.count]
    }
}

public enum Elapsed {
    /// `45s`, `1m12s`, `1h03m`.
    public static func format(_ interval: TimeInterval) -> String {
        let seconds = Int(max(0, interval))
        if seconds < 60 { return "\(seconds)s" }
        if seconds < 3600 { return String(format: "%dm%02ds", seconds / 60, seconds % 60) }
        return String(format: "%dh%02dm", seconds / 3600, seconds % 3600 / 60)
    }
}
