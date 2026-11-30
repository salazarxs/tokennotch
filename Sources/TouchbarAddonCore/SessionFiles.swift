import Foundation

/// Un archivo JSON por sesión en `sessions/`. Escriben los hooks y lee la app.
public struct SessionFiles {
    public let paths: Paths

    public init(paths: Paths) {
        self.paths = paths
    }

    public func loadAll() -> [Session] {
        let urls = (try? FileManager.default.contentsOfDirectory(at: paths.sessions, includingPropertiesForKeys: nil)) ?? []
        return urls
            .filter { $0.pathExtension == "json" }
            .compactMap(read)
            .sorted { $0.id < $1.id }
    }

    public func apply(_ event: HookEvent, environment: HookEnvironment = HookEnvironment(), now: Date = Date()) throws {
        guard let url = file(for: event.sessionId) else { return }
        try locked {
            let current = read(url)
            if let next = SessionReducer.reduce(current, event, environment: environment, now: now) {
                if next != current { try write(next, to: url) }
            } else if current != nil {
                try FileManager.default.removeItem(at: url)
            }
            if event.name == "SessionEnd" { UsageFiles(paths: paths).remove(event.sessionId) }
        }
    }

    public func removeFinished() throws {
        try locked {
            for session in loadAll() where session.state == .done || session.state == .idle {
                if let url = file(for: session.id) { try FileManager.default.removeItem(at: url) }
                UsageFiles(paths: paths).remove(session.id)
            }
        }
    }

    /// `nil` si el id no sirve como nombre de archivo (evita escribir fuera de la carpeta).
    private func file(for id: String) -> URL? {
        Self.isSafeId(id) ? paths.sessions.appendingPathComponent("\(id).json") : nil
    }

    static func isSafeId(_ id: String) -> Bool {
        let allowed = CharacterSet(charactersIn: "abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789-_.")
        return (1...128).contains(id.count) && !id.hasPrefix(".") && id.unicodeScalars.allSatisfy(allowed.contains)
    }

    private func read(_ url: URL) -> Session? {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .secondsSince1970
        return (try? Data(contentsOf: url)).flatMap { try? decoder.decode(Session.self, from: $0) }
    }

    private func write(_ session: Session, to url: URL) throws {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .secondsSince1970
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        // `.atomic` escribe un temporal y lo renombra: la app nunca lee a medias.
        try encoder.encode(session).write(to: url, options: .atomic)
    }

    /// Varios hooks pueden correr a la vez (herramientas en paralelo, subagentes).
    private func locked(_ body: () throws -> Void) throws {
        try FileManager.default.createDirectory(
            at: paths.sessions, withIntermediateDirectories: true,
            attributes: [.posixPermissions: 0o700])
        let descriptor = open(paths.lock.path, O_CREAT | O_RDWR, 0o600)
        guard descriptor >= 0 else { throw POSIXError(POSIXErrorCode(rawValue: errno) ?? .EIO) }
        defer { close(descriptor) } // cerrar libera el lock
        guard flock(descriptor, LOCK_EX) == 0 else { throw POSIXError(POSIXErrorCode(rawValue: errno) ?? .EIO) }
        try body()
    }
}
