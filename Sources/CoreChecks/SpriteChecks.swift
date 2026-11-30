import Foundation
import TouchbarAddonCore

private let now = Date(timeIntervalSince1970: 2_000_000)

private func frame(_ state: SessionState?, tool: Bool = false, since: Date? = nil,
                   at date: Date = now, animate: Bool = true) -> SpriteFrame {
    SpriteClock.frame(state: state, toolRunning: tool, since: since, now: date, animate: animate)
}

func spriteChecks() {
    check("todos los cuadros miden lo mismo y usan solo colores de la paleta") {
        for pose in Pose.allCases {
            let frames = Sprite.frames(pose)
            expectEqual(frames.isEmpty, false)
            for rows in frames {
                expectEqual(rows.count, Sprite.height)
                expectEqual(rows.map(\.count), Array(repeating: Sprite.width, count: Sprite.height))
                let unknown = Set(rows.joined()).subtracting(Sprite.palette.keys).subtracting(["."])
                expectEqual(unknown, [])
            }
        }
        expectEqual(Sprite.height <= 15, true)
        expectEqual(Sprite.palette["o"], 0xD97757)
    }

    check("las poses animadas se mueven y las quietas tienen un solo cuadro") {
        for pose in [Pose.stir, .walk, .wave, .jump] {
            expectEqual(Set(Sprite.frames(pose)).count > 1, true)
        }
        expectEqual(Sprite.frames(.still).count, 1)
        expectEqual(Sprite.frames(.sleep).count, 1)
    }

    check("cada estado tiene su pose") {
        expectEqual(frame(.working).pose, .stir)
        expectEqual(frame(.working, tool: true).pose, .walk)
        expectEqual(frame(.waiting, tool: true).pose, .wave)
        expectEqual(frame(.idle), SpriteFrame(pose: .sleep, index: 0, isAnimating: false))
        expectEqual(frame(nil), SpriteFrame(pose: .sleep, index: 0, isAnimating: false))
    }

    check("trabajando recorre sus cuadros a 8 por segundo") {
        let count = Sprite.frames(.stir).count
        let indexes = (0..<count).map { frame(.working, at: now + Double($0) / 8).index }
        expectEqual(Set(indexes), Set(0..<count))
        expectEqual(frame(.working).isAnimating, true)
        expectEqual(frame(.working, at: now + 0.01).index, frame(.working).index)
    }

    check("a 4 por segundo sigue recorriendo todos los cuadros, más despacio") {
        func slow(_ date: Date) -> SpriteFrame {
            SpriteClock.frame(for: Session(id: "a", state: .working), now: date, animate: true, framesPerSecond: 4)
        }
        let count = Sprite.frames(.stir).count
        expectEqual(Set((0..<count).map { slow(now + Double($0) / 4).index }), Set(0..<count))
        expectEqual(slow(now + 0.2).index, slow(now).index)
        // El salto dura lo mismo a cualquier ritmo.
        let done = Session(id: "a", state: .done, finishedAt: now)
        expectEqual(SpriteClock.frame(for: done, now: now + 0.75, animate: true, framesPerSecond: 4).index, 6)
    }

    check("al terminar salta una vez y se queda quieto") {
        expectEqual(frame(.done, since: now, at: now), SpriteFrame(pose: .jump, index: 0, isAnimating: true))
        expectEqual(frame(.done, since: now, at: now + 0.5), SpriteFrame(pose: .jump, index: 4, isAnimating: true))
        let end = frame(.done, since: now, at: now + SpriteClock.jumpDuration + 0.001)
        expectEqual(end, SpriteFrame(pose: .still, index: 0, isAnimating: false))
        expectEqual(frame(.done, since: nil), end)
        expectEqual(frame(.done, since: now + 100), end)
    }

    check("sin animación se muestra el primer cuadro") {
        expectEqual(frame(.working, at: now + 0.3, animate: false), SpriteFrame(pose: .stir, index: 0, isAnimating: false))
        expectEqual(frame(.waiting, animate: false), SpriteFrame(pose: .wave, index: 0, isAnimating: false))
        expectEqual(frame(.done, since: now, animate: false).pose, .still)
    }
}
