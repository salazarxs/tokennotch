import Foundation

/// La línea de estado que la persona ya tenía: se sigue ejecutando y se muestra su salida.
public enum PreviousStatusline {
    /// `nil` si no hay ninguna guardada, no se puede leer o apunta a esta misma app.
    public static func command(at url: URL) -> String? {
        guard let data = try? Data(contentsOf: url),
              let object = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any],
              let command = object["command"] as? String,
              !command.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
              // Llamarse a sí misma (también con su nombre anterior) no terminaría nunca.
              !ownBinaries.contains(where: command.contains)
        else { return nil }
        return command
    }

    private static let ownBinaries = [
        "tokenNotch.app/Contents/MacOS/tokenNotch",
        "TouchbarAddon.app/Contents/MacOS/TouchbarAddon",
    ]

    /// Su salida si terminó bien dentro del plazo; si no, `nil`.
    public static func run(_ command: String, input: Data, timeout: TimeInterval) -> Data? {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/bin/bash")
        process.arguments = ["-c", command]
        let standardInput = Pipe(), standardOutput = Pipe()
        process.standardInput = standardInput
        process.standardOutput = standardOutput
        process.standardError = FileHandle.nullDevice
        do { try process.run() } catch { return nil }

        // En otro hilo: el comando puede no leer su entrada.
        let writer = standardInput.fileHandleForWriting
        _ = fcntl(writer.fileDescriptor, F_SETNOSIGPIPE, 1)
        DispatchQueue.global().async {
            input.withUnsafeBytes { buffer in
                var sent = 0
                while sent < buffer.count, let base = buffer.baseAddress {
                    let written = write(writer.fileDescriptor, base + sent, buffer.count - sent)
                    if written <= 0 { break }
                    sent += written
                }
            }
            try? writer.close()
        }

        var output = Data()
        let finished = DispatchSemaphore(value: 0)
        DispatchQueue.global().async {
            output = standardOutput.fileHandleForReading.readDataToEndOfFile()
            process.waitUntilExit()
            finished.signal()
        }
        guard finished.wait(timeout: .now() + timeout) == .success else {
            process.terminate()
            return nil
        }
        return process.terminationStatus == 0 ? output : nil
    }
}
