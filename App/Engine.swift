import Foundation

enum DurationChoice: String, CaseIterable {
    case halfHour, hour, manual

    var title: String {
        switch self {
        case .halfHour: return "30 Minuten"
        case .hour: return "60 Minuten"
        case .manual: return "Bis ich fortsetze"
        }
    }
    var minutes: Int? {
        switch self {
        case .halfHour: return 30
        case .hour: return 60
        case .manual: return nil
        }
    }
}

struct Plan: Equatable {
    let duration: DurationChoice
    let until: Date?
    func expired(_ now: Date) -> Bool { until.map { now >= $0 } ?? false }
}

final class PauseEngine {
    let drive: DriveControl
    private let checkpoint: (Set<ServiceID>) throws -> Void
    private(set) var held = Set<ServiceID>()
    private(set) var plan: Plan?

    init(drive: DriveControl, checkpoint: @escaping (Set<ServiceID>) throws -> Void) {
        self.drive = drive
        self.checkpoint = checkpoint
    }

    func restoreAndRelease(_ owned: Set<ServiceID>) throws {
        held = owned
        try resume()
    }

    func start(_ duration: DurationChoice, now: Date) throws {
        if plan == nil && !held.isEmpty { try resume() }
        plan = Plan(duration: duration, until: duration.minutes.map { now.addingTimeInterval(Double($0 * 60)) })
        try refresh(now: now)
    }

    func refresh(now: Date) throws {
        guard let plan, !plan.expired(now) else {
            if !held.isEmpty || self.plan != nil { try resume() }
            return
        }
        do {
            try reconcile()
        } catch {
            // If we can't confirm the whole pause, undo our own changes.
            let initial = error
            try resume()
            throw initial
        }
    }

    private func reconcile() throws {
        var seen = Dictionary(uniqueKeysWithValues: try drive.services().map { ($0.id, $0) })
        for id in held {
            if let live = try drive.current(id) { seen[id] = live }
            else { seen[id] = nil; held.remove(id) }
        }
        guard !seen.isEmpty else { throw PauseError("Kein aktiver iCloud-Drive-Dienst gefunden. Ist iCloud Drive eingeschaltet?") }
        let targets = seen.values.sorted { $0.id.pid < $1.id.pid }
        for item in targets where !held.contains(item.id) {
            guard !item.stopped else { throw PauseError("Ein Drive-Dienst wurde bereits außerhalb von CloudPause angehalten.") }
            try drive.preflight(item.id)
        }
        for item in targets where !item.stopped {
            let id = item.id
            if !held.contains(id) {
                guard let current = try drive.current(id), !current.stopped else {
                    throw PauseError("Der Status eines Drive-Dienstes hat sich gerade geändert.")
                }
                var pending = held
                pending.insert(id)
                try checkpoint(pending) // Write ahead of SIGSTOP to cover abrupt termination.
                held = pending
            }
            try drive.stop(id)
            guard try drive.current(id)?.stopped == true else {
                throw PauseError("Die Pause konnte nicht bestätigt werden.")
            }
        }
    }

    func resume() throws {
        plan = nil
        var issue: Error?
        for id in held {
            do {
                if try drive.current(id)?.stopped == true { try drive.release(id) }
                if try drive.current(id)?.stopped == true {
                    throw PauseError("Ein Dienst konnte noch nicht fortgesetzt werden.")
                }
                held.remove(id)
            } catch { issue = error }
        }
        try checkpoint(held)
        if let issue { throw issue }
    }
}
