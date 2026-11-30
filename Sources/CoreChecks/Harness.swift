import Foundation

// XCTest no viene con las Command Line Tools: este es el mínimo necesario.
var checksRun = 0
var checksFailed: [String] = []
private var currentCheck = ""
private var currentFailures: [String] = []

func check(_ name: String, _ body: () throws -> Void) {
    currentCheck = name
    currentFailures = []
    checksRun += 1
    do {
        try body()
    } catch {
        currentFailures.append("lanzó \(error)")
    }
    if !currentFailures.isEmpty {
        checksFailed.append(name)
        print("FAIL  \(name)")
        currentFailures.forEach { print("      \($0)") }
    }
}

func expectEqual<T: Equatable>(_ actual: T, _ expected: T, file: String = #fileID, line: Int = #line) {
    if actual != expected {
        currentFailures.append("\(file):\(line) esperaba \(expected), obtuve \(actual)")
    }
}

struct MissingValue: Error { let location: String }

func require<T>(_ value: T?, file: String = #fileID, line: Int = #line) throws -> T {
    guard let value else { throw MissingValue(location: "\(file):\(line)") }
    return value
}

func finishChecks() -> Never {
    print("\(checksRun - checksFailed.count)/\(checksRun) checks OK")
    exit(checksFailed.isEmpty ? 0 : 1)
}
