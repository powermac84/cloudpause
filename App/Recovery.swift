import Foundation
import Darwin

struct Record: Codable {
    let token: String
    let held: Set<ServiceID>
}

struct Journal {
    let folder: URL
    var path: URL { folder.appendingPathComponent("Pause.json") }

    static var local: Journal {
        let home = FileManager.default.homeDirectoryForCurrentUser
        return Journal(folder: home.appendingPathComponent("Library/Application Support/de.neuzeit.cloudpause", isDirectory: true))
    }

    func prepare() throws {
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true,
                                                attributes: [.posixPermissions: 0o700])
    }

    func read() throws -> Record? {
        do { return try JSONDecoder().decode(Record.self, from: Data(contentsOf: path)) }
        catch CocoaError.fileReadNoSuchFile { return nil }
    }

    func write(_ held: Set<ServiceID>, token: String) throws {
        if held.isEmpty {
            do { try FileManager.default.removeItem(at: path) }
            catch CocoaError.fileNoSuchFile { }
        } else {
            let data = try JSONEncoder().encode(Record(token: token, held: held))
            try data.write(to: path, options: .atomic)
        }
    }
}

/// A second process can recover a pause even if the status item quits unexpectedly.
/// Its only operation on system services is to resume verified instances.
final class SafetyMonitor {
    let journal: Journal
    private var child: Process?
    private var input: FileHandle?
    private(set) var token = UUID().uuidString

    init(journal: Journal) { self.journal = journal }

    func start() throws {
        guard child == nil else { try check(); return }
        guard let executable = Bundle.main.executableURL else { throw PauseError("App-Pfad fehlt.") }
        token = UUID().uuidString
        let process = Process(), commands = Pipe(), replies = Pipe()
        process.executableURL = executable
        process.arguments = ["--watch", token]
        #if TESTING
        process.arguments?.append(journal.folder.path)
        #endif
        process.standardInput = commands
        process.standardOutput = replies
        try process.run()
        let stream = replies.fileHandleForReading
        var fd = pollfd(fd: stream.fileDescriptor, events: Int16(POLLIN), revents: 0)
        var ready: UInt8 = 0
        guard poll(&fd, 1, 2000) > 0, Darwin.read(fd.fd, &ready, 1) == 1, ready == 1 else {
            try? commands.fileHandleForWriting.close()
            throw PauseError("Der Schutz für das automatische Fortsetzen ist nicht verfügbar.")
        }
        child = process
        input = commands.fileHandleForWriting
    }

    func check() throws {
        guard let input, child?.isRunning == true else { throw PauseError("Der Pausenschutz wurde beendet.") }
        var byte: UInt8 = 1
        guard Darwin.write(input.fileDescriptor, &byte, 1) == 1 else {
            throw PauseError("Der Pausenschutz ist nicht mehr erreichbar.")
        }
    }

    func finish() {
        try? input?.close()
        input = nil
        child = nil
    }
    deinit { finish() }

    static func run(token: String, journal: Journal) {
        var byte: UInt8 = 1
        guard Darwin.write(STDOUT_FILENO, &byte, 1) == 1 else { return }
        var activity = DispatchTime.now()
        while true {
            var fd = pollfd(fd: STDIN_FILENO, events: Int16(POLLIN), revents: 0)
            let result = poll(&fd, 1, 30_000)
            if result < 0 && errno == EINTR { continue }
            if result == 0 && DispatchTime.now().uptimeNanoseconds - activity.uptimeNanoseconds < 29_000_000_000 { continue }
            guard result > 0, Darwin.read(STDIN_FILENO, &byte, 1) == 1 else { break }
            activity = .now()
        }
        for _ in 0..<4 {
            guard let record = try? journal.read(), record.token == token else { return }
            #if TESTING
            let drive = LocalDrive(testPIDs: Set(record.held.map(\.pid)))
            #else
            let drive = LocalDrive()
            #endif
            var retry = false
            for id in record.held {
                do { try drive.release(id) } catch { retry = true }
            }
            if !retry { return }
            usleep(300_000)
        }
    }
}
