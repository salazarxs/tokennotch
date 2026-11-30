import AppKit

if let command = CommandLine.arguments.dropFirst().first {
    switch command {
    case "hook": HookCommand.run()
    case "statusline": StatuslineCommand.run()
    default: break // un subcomando desconocido no debe abrir otra instancia de la app
    }
    exit(0)
}

let application = NSApplication.shared
let delegate = AppDelegate()
application.delegate = delegate
application.setActivationPolicy(.accessory)
application.run()
