import Foundation

/// `usage/<session_id>.json` y `limits.json`. Escribe la línea de estado y lee la app.
public struct UsageFiles {
    public let paths: Paths

    public init(paths: Paths) {
        self.paths = paths
    }

    /// Guarda lo recibido y devuelve los límites vigentes.
    @discardableResult
    public func apply(_ input: StatuslineInput) throws -> Limits {
        for folder in [paths.root, paths.usage] {
            try FileManager.default.createDirectory(
                at: folder, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
        }
        if let url = file(for: input.usage.sessionId) { try write(input.usage, to: url) }
        guard input.limits != Limits() else { return loadLimits() }

        // Nunca bloquear a Claude Code: con el lock ocupado se omite esta escritura.
        let descriptor = open(paths.usageLock.path, O_CREAT | O_RDWR, 0o600)
        guard descriptor >= 0 else { throw POSIXError(POSIXErrorCode(rawValue: errno) ?? .EIO) }
        defer { close(descriptor) }
        var locked = false
        for attempt in 0..<20 {
            if attempt > 0 { usleep(5_000) }
            locked = flock(descriptor, LOCK_EX | LOCK_NB) == 0
            if locked { break }
        }
        let current = loadLimits()
        let merged = current.merged(with: input.limits)
        if locked && merged != current { try write(merged, to: paths.limits) }
        return merged
    }

    public func loadUsage() -> [String: SessionUsage] {
        var result: [String: SessionUsage] = [:]
        for url in usageFiles() {
            if let usage = read(SessionUsage.self, url) { result[usage.sessionId] = usage }
        }
        return result
    }

    public func loadLimits() -> Limits {
        read(Limits.self, paths.limits) ?? Limits()
    }

    public func remove(_ sessionId: String) {
        if let url = file(for: sessionId) { try? FileManager.default.removeItem(at: url) }
    }

    /// Borra el uso de sesiones que ya no se mostrarían. `hideAfterMinutes <= 0` no borra.
    public func prune(hideAfterMinutes: Int, now: Date = Date()) {
        guard hideAfterMinutes > 0 else { return }
        for url in usageFiles() {
            guard let usage = read(SessionUsage.self, url),
                  now.timeIntervalSince(usage.updatedAt) > Double(hideAfterMinutes) * 60 else { continue }
            try? FileManager.default.removeItem(at: url)
        }
    }

    private func usageFiles() -> [URL] {
        let urls = (try? FileManager.default.contentsOfDirectory(at: paths.usage, includingPropertiesForKeys: nil)) ?? []
        return urls.filter { $0.pathExtension == "json" }
    }

    private func file(for id: String) -> URL? {
        SessionFiles.isSafeId(id) ? paths.usage.appendingPathComponent("\(id).json") : nil
    }

    private func read<T: Decodable>(_ type: T.Type, _ url: URL) -> T? {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .secondsSince1970
        return (try? Data(contentsOf: url)).flatMap { try? decoder.decode(type, from: $0) }
    }

    private func write<T: Encodable>(_ value: T, to url: URL) throws {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .secondsSince1970
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        try encoder.encode(value).write(to: url, options: .atomic)
    }
}
