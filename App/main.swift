import AppKit
import Darwin

signal(SIGPIPE, SIG_IGN)
let args = CommandLine.arguments
if args.count == 3 && args[1] == "--watch" {
    SafetyMonitor.run(token: args[2], journal: .local)
    exit(0)
}
if args.contains("--diagnose") {
    // Read-only checks. No file enumeration or pause, even on a live account.
    let drive = LocalDrive()
    do {
        let services = try drive.services()
        print("Drive-Dienste: \(services.count)")
        for service in services {
            try drive.preflight(service.id)
            print("\(service.id.name): Zugriff möglich, angehalten: \(service.stopped)")
        }
        let monitor = SafetyMonitor(journal: .local)
        try monitor.start()
        try monitor.check()
        monitor.finish()
        print("Pausenschutz: bereit")
        exit(services.isEmpty ? 1 : 0)
    } catch { print(error.localizedDescription); exit(1) }
}
let app = NSApplication.shared
let controller = Controller()
app.setActivationPolicy(.accessory)
app.delegate = controller
app.run()
