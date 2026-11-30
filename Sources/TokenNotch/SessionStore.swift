import AppKit
import TouchbarAddonCore

/// Mantiene al día las sesiones visibles, su uso, los límites y la configuración.
final class SessionStore {
    private(set) var sessions: [Session] = []
    private(set) var usage: [String: SessionUsage] = [:]
    private(set) var limits = Limits()
    private(set) var config = Config()
    private var observers: [() -> Void] = []

    private let files: SessionFiles
    private let usageFiles: UsageFiles
    private var watchers: [URL: DispatchSourceFileSystemObject] = [:]
    private var timer: Timer?

    init(paths: Paths) {
        files = SessionFiles(paths: paths)
        usageFiles = UsageFiles(paths: paths)
    }

    func observe(_ observer: @escaping () -> Void) {
        observers.append(observer)
    }

    func start() {
        // Respaldo de los vigilantes: recarga config.json, vence sesiones viejas
        // y vuelve a vigilar las carpetas si las borraron.
        timer = Timer.scheduledTimer(withTimeInterval: 2, repeats: true) { [weak self] _ in
            self?.refresh()
        }
        refresh()
    }

    func removeFinished() {
        do {
            try files.removeFinished()
        } catch {
            NSLog("TouchbarAddon: no se pudieron limpiar las sesiones: \(error)")
        }
        refresh()
    }

    private func refresh() {
        // La raíz recibe los cambios de limits.json y config.json.
        [files.paths.root, files.paths.sessions, files.paths.usage].forEach(watch)
        // Un config.json a medio editar conserva la configuración anterior.
        let newConfig = Config.load(from: files.paths.config) ?? config
        let visible = Aggregate.visible(files.loadAll(), hideAfterMinutes: newConfig.hideIdleAfterMinutes)
        usageFiles.prune(hideAfterMinutes: newConfig.hideIdleAfterMinutes)
        let newUsage = usageFiles.loadUsage()
        let newLimits = usageFiles.loadLimits()
        guard visible != sessions || newConfig != config || newUsage != usage || newLimits != limits
        else { return }
        config = newConfig
        sessions = visible
        usage = newUsage
        limits = newLimits
        observers.forEach { $0() }
    }

    private func watch(_ folder: URL) {
        guard watchers[folder] == nil else { return }
        try? FileManager.default.createDirectory(
            at: folder, withIntermediateDirectories: true,
            attributes: [.posixPermissions: 0o700])
        let descriptor = open(folder.path, O_EVTONLY)
        guard descriptor >= 0 else { return }

        let source = DispatchSource.makeFileSystemObjectSource(
            fileDescriptor: descriptor, eventMask: [.write, .delete, .rename], queue: .main)
        source.setEventHandler { [weak self] in
            guard let self, let current = self.watchers[folder] else { return }
            if !current.data.isDisjoint(with: [.delete, .rename]) {
                current.cancel()
                self.watchers[folder] = nil
            }
            self.refresh()
        }
        source.setCancelHandler { close(descriptor) }
        source.resume()
        watchers[folder] = source
    }
}
