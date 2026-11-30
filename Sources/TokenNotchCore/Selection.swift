import Foundation

/// Cuál de las sesiones muestra la barra.
public struct SessionSelection {
    public private(set) var selected: String?
    private var chosenByUser = false
    private var seenWaiting: Set<String> = []

    public init() {}

    public mutating func choose(_ id: String) {
        selected = id
        chosenByUser = true
    }

    /// Al abrir la barra: una espera nueva gana; si no, la elegida o la más urgente.
    /// `visible` viene ordenada por urgencia.
    public mutating func opening(_ visible: [Session]) -> Session? {
        let waiting = visible.filter { $0.state == .waiting }.map(\.id)
        let fresh = waiting.filter { !seenWaiting.contains($0) }
        if let first = fresh.first, !fresh.contains(selected ?? "") {
            selected = first
            chosenByUser = false
        } else if !chosenByUser {
            selected = nil
        }
        seenWaiting = Set(waiting)
        return current(visible)
    }

    /// Con la barra abierta no salta de sesión mientras la elegida exista.
    public mutating func current(_ visible: [Session]) -> Session? {
        seenWaiting.formIntersection(visible.filter { $0.state == .waiting }.map(\.id))
        if let session = visible.first(where: { $0.id == selected }) { return session }
        selected = visible.first?.id
        chosenByUser = false
        return visible.first
    }

    public static func otherWaiting(_ visible: [Session], selected: String?) -> Int {
        visible.filter { $0.state == .waiting && $0.id != selected }.count
    }
}
