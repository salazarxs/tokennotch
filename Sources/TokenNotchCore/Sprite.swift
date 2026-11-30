import Foundation

public enum Pose: CaseIterable {
    case stir, walk, wave, jump, still, sleep
}

/// El personaje: grillas de 16×14 donde cada letra es un color y `.` es transparente.
public enum Sprite {
    public static let width = 16
    public static let height = 14

    /// Colores en RGB.
    public static let palette: [Character: UInt32] = [
        "o": 0xD97757, // cuerpo
        "d": 0xA9573C, // sombra
        "e": 0x2B1A14, // ojos
        "g": 0x8E8E93, // sartén
        "k": 0x55555A,
        "y": 0xFFD60A, // comida y fuego
        "a": 0xFF9F0A, // aviso y fuego
        "w": 0xF5F5F7, // cuchara y vapor
        "z": 0x64D2FF, // sueño
    ]

    public static func frames(_ pose: Pose) -> [[String]] {
        switch pose {
        case .stir: return stirFrames
        case .walk: return walkFrames
        case .wave: return waveFrames
        case .jump: return jumpFrames
        case .still: return [compose([(3, 4, happyBody), (3, 12, legs)])]
        case .sleep: return [compose([(0, 6, sleepingBody), (8, 2, smallZ), (12, 0, bigZ)])]
        }
    }

    // MARK: - Piezas

    private static let head = [
        ".o......o.",
        ".oo....oo.",
        ".oooooooo.",
        "oooooooooo",
    ]
    private static let chin = [
        "oooooooooo",
        "dddddddddd",
    ]
    private static let body = head + ["ooeooooeoo", "ooeooooeoo"] + chin
    private static let happyBody = head + ["ooeooooeoo", "oeoeooeoeo"] + chin
    private static let sleepingBody = head + ["oooooooooo", "oeeooooeeo"] + chin

    private static let legs = [".oo....oo.", ".oo....oo."]
    private static let leftStep = [".oo....oo.", ".......oo."]
    private static let rightStep = [".oo....oo.", ".oo......."]

    private static let bigZ = ["zzzz", "..z.", ".z..", "zzzz"]
    private static let smallZ = ["zzz", "..z", ".z.", "zzz"]
    private static let alert = ["a", "a", "a", ".", "a"]

    // MARK: - Animaciones

    /// Revuelve la sartén sobre el fuego.
    private static let stirFrames: [[String]] = {
        let pan = ["gggggg", ".kkkk."]
        let spoons: [[(Int, Int)]] = [
            [(12, 7), (11, 8), (11, 9)],
            [(12, 7), (12, 8), (12, 9)],
            [(12, 7), (13, 8), (14, 9)],
            [(12, 7), (12, 8), (13, 9)],
        ]
        let steam: [[(Int, Int)]] = [
            [(11, 4), (14, 5)], [(12, 3), (13, 4)], [(11, 2), (14, 3)], [(12, 1), (13, 2)],
        ]
        let food: [[(Int, Int)]] = [[(13, 9)], [(14, 9)], [(11, 8), (12, 9)], [(14, 8)]]
        let fire = [[".a.y.a"], [".y.a.y"]]
        return (0..<4).map { step in
            compose([(0, 4, body), (0, 12, legs), (10, 10, pan), (10, 12, fire[step % 2])],
                    pixels: [("w", steam[step]), ("y", food[step]), ("o", [(10, 7), (11, 7)]),
                             ("w", spoons[step])])
        }
    }()

    /// Camina de un lado al otro, con un rebote en cada paso.
    private static let walkFrames: [[String]] = [1, 2, 3, 4, 5, 4, 3, 2].enumerated().map { step, x in
        let feet = [leftStep, legs, rightStep, legs][step % 4]
        let bob = step % 2 == 0 ? -1 : 0
        return compose([(x, 4 + bob, body), (x, 12 + bob, feet)])
    }

    /// Levanta la mano junto a un signo de aviso.
    private static let waveFrames: [[String]] = {
        let low: [(Int, Int)] = [(13, 8), (14, 7), (14, 6), (14, 5)]
        let high: [(Int, Int)] = [(13, 8), (14, 7), (15, 6), (15, 5)]
        return [low, low, high, high].map { arm in
            compose([(3, 4, body), (3, 12, legs), (1, 3, alert)], pixels: [("o", arm)])
        }
    }()

    /// Toma impulso, salta y aterriza.
    private static let jumpFrames: [[String]] = [5, 3, 1, 0, 1, 3, 4].map { y in
        // Agachado (y = 5) las piernas quedan ocultas bajo el cuerpo.
        compose([(3, y + 8, y > 4 ? [legs[0]] : legs), (3, y, happyBody)])
    }

    /// Superpone piezas (en orden) sobre una grilla vacía; lo que se sale se recorta.
    private static func compose(
        _ layers: [(x: Int, y: Int, rows: [String])],
        pixels: [(Character, [(Int, Int)])] = []
    ) -> [String] {
        var grid = Array(repeating: Array(repeating: Character("."), count: width), count: height)
        func put(_ color: Character, _ x: Int, _ y: Int) {
            guard color != ".", (0..<width).contains(x), (0..<height).contains(y) else { return }
            grid[y][x] = color
        }
        for layer in layers {
            for (dy, row) in layer.rows.enumerated() {
                for (dx, color) in row.enumerated() { put(color, layer.x + dx, layer.y + dy) }
            }
        }
        for (color, points) in pixels {
            points.forEach { put(color, $0.0, $0.1) }
        }
        return grid.map { String($0) }
    }
}

public struct SpriteFrame: Equatable {
    public var pose: Pose
    public var index: Int
    /// `true` si el cuadro va a cambiar solo.
    public var isAnimating: Bool

    public init(pose: Pose, index: Int, isAnimating: Bool) {
        self.pose = pose
        self.index = index
        self.isAnimating = isAnimating
    }
}

/// Qué cuadro toca dibujar.
public enum SpriteClock {
    public static let framesPerSecond = 8.0
    public static let jumpDuration = 0.8

    public static func frame(for session: Session?, now: Date, animate: Bool,
                             framesPerSecond: Double = framesPerSecond) -> SpriteFrame {
        frame(state: session?.state, toolRunning: session?.activity != nil,
              since: session?.finishedAt, now: now, animate: animate, framesPerSecond: framesPerSecond)
    }

    /// `since` es cuándo la sesión llegó a su estado: solo importa para el salto.
    public static func frame(state: SessionState?, toolRunning: Bool, since: Date?, now: Date,
                             animate: Bool, framesPerSecond: Double = framesPerSecond) -> SpriteFrame {
        let pose: Pose
        switch state {
        case .working: pose = toolRunning ? .walk : .stir
        case .waiting: pose = .wave
        case .done:
            let age = since.map { now.timeIntervalSince($0) } ?? jumpDuration
            guard animate, age >= 0, age < jumpDuration else {
                return SpriteFrame(pose: .still, index: 0, isAnimating: false)
            }
            // El salto va siempre a su ritmo: más lento no cabría en su duración.
            let index = min(Int(age * Self.framesPerSecond), Sprite.frames(.jump).count - 1)
            return SpriteFrame(pose: .jump, index: index, isAnimating: true)
        case .idle, nil:
            return SpriteFrame(pose: .sleep, index: 0, isAnimating: false)
        }
        guard animate else { return SpriteFrame(pose: pose, index: 0, isAnimating: false) }
        let tick = Int((now.timeIntervalSince1970 * framesPerSecond).rounded(.down))
        return SpriteFrame(pose: pose, index: tick % Sprite.frames(pose).count, isAnimating: true)
    }
}
