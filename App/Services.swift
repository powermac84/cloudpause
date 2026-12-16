import Foundation
import Darwin

struct PauseError: LocalizedError {
    let message: String
    init(_ text: String) { message = text }
    var errorDescription: String? { message }
}

struct ServiceID: Hashable, Codable {
    let pid: pid_t
    let seconds: UInt64
    let micros: UInt64
    let path: String

    static let provider = "com.apple.CloudDocs.iCloudDriveFileProvider"
    static let allowed: Set<String> = {
        let root = "/System/Library/PrivateFrameworks/"
        var paths = Set<String>()
        for version in ["", "Versions/A/"] {
            for framework in ["iCloudDriveCore", "CloudDocs"] {
                paths.insert(root + framework + ".framework/" + version + "Support/bird")
            }
            paths.insert(root + "CloudDocs.framework/" + version +
                         "PlugIns/\(provider).appex/Contents/MacOS/\(provider)")
        }
        return paths
    }()
    var name: String { path.hasSuffix("/bird") ? "iCloud-Dienst" : "Drive-Erweiterung" }
}

struct Service {
    let id: ServiceID
    let stopped: Bool
}

protocol DriveControl {
    func services() throws -> [Service]
    func current(_ id: ServiceID) throws -> Service?
    func preflight(_ id: ServiceID) throws
    func stop(_ id: ServiceID) throws
    func release(_ id: ServiceID) throws
}

struct LocalDrive: DriveControl {
    #if TESTING
    // Integration tests link a separate executable which can target only test children.
    var testPIDs: Set<pid_t> = []
    #endif

    func inspect(_ pid: pid_t) throws -> Service? {
        guard pid > 1, pid != getpid() else { return nil }
        var meta = proc_bsdinfo()
        let count = Int32(MemoryLayout<proc_bsdinfo>.size)
        let n = proc_pidinfo(pid, PROC_PIDTBSDINFO, 0, &meta, count)
        guard n == count else {
            if errno == ESRCH || errno == ENOENT { return nil }
            throw PauseError("Prozessstatus konnte nicht geprüft werden (\(errno)).")
        }
        guard meta.pbi_pid == UInt32(pid), meta.pbi_uid == getuid(),
              meta.pbi_ruid == getuid(), meta.pbi_status != SZOMB else { return nil }
        #if TESTING
        guard testPIDs.contains(pid) else { return nil }
        #else
        let name = withUnsafeBytes(of: &meta.pbi_name) {
            String(decoding: $0.prefix { $0 != 0 }, as: UTF8.self)
        }
        guard name == "bird" || name.hasPrefix("com.apple.CloudDocs.") ||
              name.hasPrefix("iCloudDriveFileProvider") else { return nil }
        #endif

        var path = [CChar](repeating: 0, count: 4 * Int(MAXPATHLEN))
        let length = proc_pidpath(pid, &path, UInt32(path.count))
        guard length > 0 else {
            if errno == ESRCH || errno == ENOENT { return nil }
            throw PauseError("macOS konnte den Pfad des Drive-Dienstes nicht prüfen.")
        }
        let location = String(cString: path)
        #if TESTING
        guard location == "/bin/sleep" else { return nil }
        #else
        guard ServiceID.allowed.contains(location) else { return nil }
        #endif
        let id = ServiceID(pid: pid, seconds: meta.pbi_start_tvsec, micros: meta.pbi_start_tvusec,
                           path: location)
        return Service(id: id, stopped: meta.pbi_status == SSTOP)
    }

    func services() throws -> [Service] {
        #if TESTING
        return try testPIDs.sorted().compactMap { try inspect($0) }
        #else
        let stride = MemoryLayout<pid_t>.stride
        var capacity = max(512, Int(proc_listpids(UInt32(PROC_UID_ONLY), getuid(), nil, 0)) / stride + 128)
        while capacity < 1_000_000 {
            var pids = [pid_t](repeating: 0, count: capacity)
            let bytes = proc_listpids(UInt32(PROC_UID_ONLY), getuid(), &pids, Int32(stride * capacity))
            guard bytes > 0 else { throw PauseError("macOS erlaubt die Dienstabfrage nicht.") }
            if Int(bytes) == capacity * stride { capacity *= 2; continue }
            var found: [Service] = []
            for pid in pids.prefix(Int(bytes) / stride) {
                // Inaccessible unrelated processes are out of scope. A held PID is
                // always checked again strictly in current(), even if absent here.
                if let service = try? inspect(pid) { found.append(service) }
            }
            return found
        }
        throw PauseError("Die Prozessliste ist nicht vollständig.")
        #endif
    }

    func current(_ id: ServiceID) throws -> Service? {
        guard let s = try inspect(id.pid), s.id == id else { return nil }
        return s
    }

    func preflight(_ id: ServiceID) throws {
        guard try current(id) != nil else { throw PauseError("Ein Drive-Dienst startet gerade neu.") }
        guard kill(id.pid, 0) == 0 else { throw denied(id, errno) }
    }

    private func denied(_ id: ServiceID, _ code: Int32) -> PauseError {
        PauseError("macOS verweigert den Zugriff auf „\(id.name)“ (\(code)).")
    }

    private func change(_ id: ServiceID, pause: Bool) throws {
        guard let s = try current(id) else { return }
        guard s.stopped != pause else { return }
        if kill(id.pid, pause ? SIGSTOP : SIGCONT) != 0 {
            let code = errno
            if code == ESRCH { return }
            throw denied(id, code)
        }
        for _ in 0..<40 {
            guard let updated = try current(id) else { return }
            if updated.stopped == pause { return }
            usleep(5_000)
        }
        throw PauseError("„\(id.name)“ hat das \(pause ? "Anhalten" : "Fortsetzen") nicht bestätigt.")
    }

    func stop(_ id: ServiceID) throws { try change(id, pause: true) }
    func release(_ id: ServiceID) throws { try change(id, pause: false) }
}
