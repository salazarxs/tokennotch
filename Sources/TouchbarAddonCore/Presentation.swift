import Foundation

public enum SessionLabel {
    private static let maxPartLength = 20

    public static func title(for session: Session, showToolName: Bool) -> String {
        var parts = [shorten(session.project), name(of: session.state)]
        if showToolName, let detail = session.detail, !detail.isEmpty {
            parts.append(shorten(detail))
        }
        return parts.joined(separator: " · ")
    }

    private static func name(of state: SessionState) -> String {
        switch state {
        case .idle: return "inactiva"
        case .working: return "trabajando"
        case .waiting: return "te espera"
        case .done: return "listo"
        }
    }

    private static func shorten(_ text: String) -> String {
        text.count <= maxPartLength ? text : text.prefix(maxPartLength - 1) + "…"
    }
}

public enum TerminalResolver {
    private static let bundleByProgram = [
        "Apple_Terminal": "com.apple.Terminal",
        "iTerm.app": "com.googlecode.iterm2",
        "vscode": "com.microsoft.VSCode",
        "WarpTerminal": "dev.warp.Warp-Stable",
        "ghostty": "com.mitchellh.ghostty",
    ]

    /// Identificador de bundle (o nombre configurado) de la app que hay que activar.
    public static func application(configured: String?, session: Session) -> String? {
        if let configured, !configured.isEmpty { return configured }
        // `__CFBundleIdentifier` distingue editores que comparten TERM_PROGRAM.
        if let bundle = session.bundleId, !bundle.isEmpty { return bundle }
        return session.terminal.flatMap { bundleByProgram[$0] }
    }
}
