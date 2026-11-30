import AppKit
import TouchbarAddonCore

/// Convierte las grillas del personaje en imágenes nítidas.
enum SpriteRenderer {
    private static var cache: [String: NSImage] = [:]

    static func size(pixel: CGFloat) -> NSSize {
        NSSize(width: CGFloat(Sprite.width) * pixel, height: CGFloat(Sprite.height) * pixel)
    }

    /// `pixel` es el lado en puntos de cada píxel del dibujo. En la Touch Bar (@2x)
    /// conviene un múltiplo de 0,5 para que no se vea borroso.
    /// `light`: sobre fondo claro el blanco (cuchara y vapor) no se vería.
    static func image(_ frame: SpriteFrame, pixel: CGFloat, light: Bool = false) -> NSImage {
        // Por el dibujo y no por el número de cuadro: dos cuadros iguales no se repintan.
        let key = Sprite.frames(frame.pose)[frame.index].joined() + "-\(pixel)-\(light)"
        if let image = cache[key] { return image }
        let image = NSImage(size: size(pixel: pixel), flipped: true) { _ in
            draw(frame, at: .zero, pixel: pixel, light: light)
            return true
        }
        cache[key] = image
        return image
    }

    /// Dibuja en un contexto con el origen arriba a la izquierda.
    static func draw(_ frame: SpriteFrame, at origin: NSPoint, pixel: CGFloat, light: Bool = false) {
        for (y, row) in Sprite.frames(frame.pose)[frame.index].enumerated() {
            for (x, symbol) in row.enumerated() {
                guard let rgb = Sprite.palette[symbol] else { continue }
                color(light && symbol == "w" ? 0xAEAEB2 : rgb).setFill()
                NSRect(x: origin.x + CGFloat(x) * pixel, y: origin.y + CGFloat(y) * pixel,
                       width: pixel, height: pixel).fill()
            }
        }
    }

    private static func color(_ rgb: UInt32) -> NSColor {
        NSColor(srgbRed: CGFloat(rgb >> 16 & 0xFF) / 255, green: CGFloat(rgb >> 8 & 0xFF) / 255,
                blue: CGFloat(rgb & 0xFF) / 255, alpha: 1)
    }
}

/// El botón de la Control Strip mide unos 56 pt: personaje y número van en una sola imagen.
enum TrayImage {
    private static let size = NSSize(width: 52, height: 30)
    private static let pixel: CGFloat = 1.5
    private static var cache: [String: NSImage] = [:]

    static func make(_ frame: SpriteFrame, percent: String?, color: NSColor) -> NSImage {
        let key = "\(frame.pose)-\(frame.index)-\(percent ?? "")-\(color)"
        if let image = cache[key] { return image }
        // El porcentaje cambia poco; este tope evita que la caché crezca sin fin.
        if cache.count > 200 { cache.removeAll() }
        let image = NSImage(size: size, flipped: true) { _ in
            let sprite = SpriteRenderer.size(pixel: pixel)
            let x = percent == nil ? (size.width - sprite.width) / 2 : 0
            SpriteRenderer.draw(frame, at: NSPoint(x: x, y: (size.height - sprite.height) / 2), pixel: pixel)
            guard let percent else { return true }
            let text = NSAttributedString(string: percent, attributes: [
                .foregroundColor: color,
                .font: NSFont.monospacedDigitSystemFont(ofSize: 11.5, weight: .semibold),
            ])
            let measured = text.size()
            let free = size.width - sprite.width
            text.draw(at: NSPoint(x: sprite.width + max(0, (free - measured.width) / 2),
                                  y: (size.height - measured.height) / 2))
            return true
        }
        cache[key] = image
        return image
    }
}
