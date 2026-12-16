import Foundation
import Darwin

signal(SIGPIPE, SIG_IGN)
if CommandLine.arguments.count == 4 && CommandLine.arguments[1] == "--watch" {
    SafetyMonitor.run(token: CommandLine.arguments[2],
                      journal: Journal(folder: URL(fileURLWithPath: CommandLine.arguments[3])))
    exit(0)
}

func verify(_ success: Bool, _ why: String) throws {
    if !success { throw PauseError(why) }
}

func fixture() throws -> Process {
    let child = Process()
    child.executableURL = URL(fileURLWithPath: "/bin/sleep")
    child.arguments = ["20"]
    try child.run()
    return child
}

func integration() throws {
    let a = try fixture(), b = try fixture()
    defer {
        for p in [a, b] where p.isRunning {
            kill(p.processIdentifier, SIGCONT)
            p.terminate()
            p.waitUntilExit()
        }
    }
    let folder = FileManager.default.temporaryDirectory.appendingPathComponent("CloudPauseTest-" + UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: folder) }
    let journal = Journal(folder: folder)
    try journal.prepare()
    let drive = LocalDrive(testPIDs: [a.processIdentifier, b.processIdentifier])
    let test = try drive.services()
    try verify(test.count == 2, "Fixture is missing")
    let backup = SafetyMonitor(journal: journal)
    let e = PauseEngine(drive: drive) { try journal.write($0, token: backup.token) }
    try verify(try journal.read() == nil, "Journal must begin empty")
    for choice in DurationChoice.allCases {
        try backup.start()
        let now = Date()
        try e.start(choice, now: now)
        try backup.check()
        try verify(try drive.services().filter(\.stopped).count == 2, "Stopped state missing")
        try verify(try journal.read()?.held == Set(test.map(\.id)), "Lost checkpoint")
        if let end = e.plan?.until { try e.refresh(now: end.addingTimeInterval(10)) }
        else { try e.resume() }
        backup.finish()
        try verify(try drive.services().filter(\.stopped).isEmpty, "Not all resumed")
        try verify(try journal.read() == nil, "Journal leaked")
    }
    print("PASS  Real STOP/CONT on two private test processes, all three choices, simulated wake")
    // Loss of the host closes the pipe. Let the independent helper do the entire release.
    try backup.start()
    try e.start(.manual, now: Date())
    backup.finish()
    for _ in 0..<100 {
        if try drive.services().allSatisfy({ !$0.stopped }) { break }
        usleep(20_000)
    }
    try verify(try drive.services().filter(\.stopped).isEmpty, "Watchdog failed")
    print("PASS  Independent recovery on host pipe loss")
    try e.resume()
    try e.start(.manual, now: Date())
    let fresh = PauseEngine(drive: drive) { try journal.write($0, token: "next") }
    try fresh.restoreAndRelease(journal.read()!.held)
    try verify(try drive.services().filter(\.stopped).isEmpty, "Startup recovery failed")
    print("PASS  Startup recovery from journal")
}

do {
    try runEngineTests()
    print("PASS  Deadlines, manual mode, rollback, external stops, restart, PID reuse, retry and checkpoint errors")
    try integration()
} catch {
    print("FAIL  \(error)")
    exit(1)
}
