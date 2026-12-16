import Foundation

// No real process queries, timers or signals. Each fixture owns its clock and
// process table, including the process birth time used to distinguish PID reuse.
private final class FakeDrive: DriveControl {
    var live: [ServiceID]
    var stopped: Set<ServiceID> = []
    var stops: [ServiceID] = []
    var releases: [ServiceID] = []
    var failStopNumber: Int?
    var failRelease: ServiceID?
    var checkpoint: Set<ServiceID> = []
    var rejectCheckpoint = false

    init(_ ids: ServiceID...) { live = ids }

    func engine() -> PauseEngine {
        PauseEngine(drive: self) { ids in
            if self.rejectCheckpoint && !ids.isEmpty { throw PauseError("checkpoint failed") }
            self.checkpoint = ids
        }
    }

    func services() -> [Service] {
        live.map { Service(id: $0, stopped: stopped.contains($0)) }
    }

    func current(_ id: ServiceID) -> Service? {
        services().first { $0.id == id }
    }

    func preflight(_ id: ServiceID) throws {
        guard current(id) != nil else { throw PauseError("stale process") }
    }

    func stop(_ id: ServiceID) throws {
        guard current(id)?.stopped == false else { return }
        stops.append(id)
        if stops.count == failStopNumber { throw PauseError("stop failed") }
        stopped.insert(id)
    }

    func release(_ id: ServiceID) throws {
        guard current(id)?.stopped == true else { return }
        releases.append(id)
        if id == failRelease { throw PauseError("resume failed") }
        stopped.remove(id)
    }
}

private func expectEngineFailure(_ operation: () throws -> Void, line: UInt = #line) {
    do { try operation() }
    catch { return }
    preconditionFailure("Expected error in engine test at line \(line)")
}

func runEngineTests() throws {
    let start = Date(timeIntervalSince1970: 1_800_000_000)
    let bird = ServiceID(pid: 100, seconds: 123, micros: 1,
                         path: ServiceID.allowed.first { $0.hasSuffix("/bird") }!)
    let provider = ServiceID(pid: 200, seconds: 456, micros: 1,
                             path: ServiceID.allowed.first { $0.hasSuffix("/" + ServiceID.provider) }!)

    for (duration, seconds) in [(DurationChoice.halfHour, 1800.0), (.hour, 3600.0)] {
        let drive = FakeDrive(bird, provider)
        let engine = drive.engine()
        try engine.start(duration, now: start)
        let deadline = start.addingTimeInterval(seconds)
        precondition(engine.plan?.duration == duration && engine.plan?.until == deadline)
        try engine.refresh(now: deadline.addingTimeInterval(-1))
        precondition(engine.held == [bird, provider] && drive.stopped == engine.held)
        try engine.refresh(now: deadline)
        precondition(engine.plan == nil && engine.held.isEmpty && drive.checkpoint.isEmpty)
        precondition(drive.stopped.isEmpty && drive.releases.count == 2)
    }

    do {
        let drive = FakeDrive(bird)
        let engine = drive.engine()
        try engine.start(.halfHour, now: start)
        try engine.start(.hour, now: start.addingTimeInterval(60))
        try engine.refresh(now: start.addingTimeInterval(1800))
        precondition(engine.plan?.until == start.addingTimeInterval(3660))
        try engine.start(.manual, now: start.addingTimeInterval(2000))
        try engine.refresh(now: start.addingTimeInterval(86400))
        precondition(engine.plan?.duration == .manual && engine.plan?.until == nil)
        precondition(drive.stopped == [bird] && drive.releases.isEmpty)
        try engine.resume()
        try engine.resume()
        precondition(drive.releases == [bird] && engine.plan == nil && engine.held.isEmpty)
    }

    do {
        let drive = FakeDrive(bird, provider)
        drive.stopped.insert(provider)
        let engine = drive.engine()
        // A pre-existing stop may cause a refusal, or be skipped.
        try? engine.start(.manual, now: start)
        precondition(!engine.held.contains(provider) && !drive.checkpoint.contains(provider))
        try engine.resume()
        precondition(drive.stopped == [provider] && !drive.releases.contains(provider))
    }

    do {
        let drive = FakeDrive(bird, provider)
        drive.failStopNumber = 2
        let engine = drive.engine()
        expectEngineFailure { try engine.start(.hour, now: start) }
        precondition(drive.stops.count == 2 && drive.releases == [drive.stops[0]])
        precondition(engine.held.isEmpty && drive.stopped.isEmpty && drive.checkpoint.isEmpty)
        precondition(engine.plan == nil)
    }

    do {
        let drive = FakeDrive(bird)
        let engine = drive.engine()
        try engine.start(.manual, now: start)
        drive.live.append(provider)
        try engine.refresh(now: start.addingTimeInterval(1))
        precondition(engine.held == [bird, provider] && drive.stopped == engine.held)
        precondition(drive.checkpoint == engine.held)
        try engine.resume()
        precondition(drive.stopped.isEmpty && drive.checkpoint.isEmpty)
    }

    do {
        let drive = FakeDrive(bird)
        let engine = drive.engine()
        try engine.start(.hour, now: start)
        drive.live.append(provider)
        drive.failStopNumber = 2
        expectEngineFailure { try engine.refresh(now: start.addingTimeInterval(10)) }
        precondition(engine.held.isEmpty && engine.plan == nil && drive.stopped.isEmpty)
        precondition(drive.releases == [bird] && drive.checkpoint.isEmpty)
    }

    do {
        let drive = FakeDrive()
        let engine = drive.engine()
        expectEngineFailure { try engine.start(.manual, now: start) }
        precondition(engine.plan == nil && engine.held.isEmpty && drive.checkpoint.isEmpty)
    }

    do {
        let drive = FakeDrive(bird)
        let engine = drive.engine()
        try engine.start(.manual, now: start)
        let replacement = ServiceID(pid: bird.pid, seconds: bird.seconds,
                                    micros: bird.micros + 1, path: bird.path)
        drive.live = [replacement]
        drive.stopped = [replacement]
        try engine.resume()
        precondition(drive.stopped == [replacement] && drive.releases.isEmpty)
        precondition(engine.held.isEmpty && drive.checkpoint.isEmpty)
    }

    do {
        let drive = FakeDrive(bird, provider)
        let engine = drive.engine()
        try engine.start(.manual, now: start)
        drive.failRelease = bird
        expectEngineFailure { try engine.resume() }
        precondition(engine.held == [bird] && drive.stopped == [bird])
        precondition(drive.checkpoint.contains(bird))
        drive.failRelease = nil
        try engine.resume()
        precondition(engine.held.isEmpty && drive.stopped.isEmpty && drive.checkpoint.isEmpty)
    }

    do {
        let drive = FakeDrive(bird)
        drive.rejectCheckpoint = true
        let engine = drive.engine()
        expectEngineFailure { try engine.start(.manual, now: start) }
        precondition(drive.stops.isEmpty && engine.held.isEmpty && engine.plan == nil)
    }
}
