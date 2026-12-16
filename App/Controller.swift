import AppKit
import ServiceManagement

final class Controller: NSObject, NSApplicationDelegate, NSMenuDelegate {
    private let journal = Journal.local
    private lazy var monitor = SafetyMonitor(journal: journal)
    private lazy var engine = PauseEngine(drive: LocalDrive()) { [unowned self] held in
        try self.journal.write(held, token: self.monitor.token)
    }
    private var statusItem: NSStatusItem!
    private var timer: Timer?
    private var activity: NSObjectProtocol?
    private var issue: String?
    private var lockFD: Int32 = -1
    private var isTracking = false
    private let menu = NSMenu()
    private let header = MenuHeader()
    private var preset: DurationChoice {
        get { DurationChoice(rawValue: UserDefaults.standard.string(forKey: "preset") ?? "") ?? .halfHour }
        set { UserDefaults.standard.set(newValue.rawValue, forKey: "preset") }
    }

    private var pending: Bool { engine.plan != nil || !engine.held.isEmpty }
    private var mark: CloudMark { issue != nil ? .warning : (pending ? .paused : .ready) }
    private var detail: String {
        if issue != nil { return pending ? "Fortsetzen wird erneut versucht" : "Pause nicht verfügbar" }
        guard let plan = engine.plan else {
            return preset == .manual ? "Klick für unbefristete Pause" : "Klick für \(preset.title) Pause"
        }
        guard let until = plan.until else { return "Pausiert bis zum nächsten Klick" }
        let formatter = DateFormatter()
        formatter.dateFormat = "HH:mm"
        let mins = max(1, Int(ceil(until.timeIntervalSinceNow / 60)))
        return "Pausiert bis \(formatter.string(from: until)) · noch \(mins) Min."
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        do {
            try journal.prepare()
            lockFD = open(journal.folder.appendingPathComponent("App.lock").path, O_RDWR | O_CREAT | O_CLOEXEC | O_NOFOLLOW, 0o600)
            guard lockFD >= 0 else { throw PauseError("Der lokale App-Ordner ist nicht verfügbar.") }
            guard flock(lockFD, LOCK_EX | LOCK_NB) == 0 else { NSApp.terminate(nil); return }
            if let record = try journal.read() { try engine.restoreAndRelease(record.held) }
        } catch { issue = error.localizedDescription }

        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        statusItem.autosaveName = "CloudPause"
        menu.delegate = self
        menu.autoenablesItems = false
        if let button = statusItem.button {
            button.target = self
            button.action = #selector(click)
            button.sendAction(on: [.leftMouseUp, .rightMouseUp])
            button.setAccessibilityLabel("CloudPause für iCloud Drive")
            button.setAccessibilityHelp("Klick zum Umschalten. Der Pfeil oder ein Rechtsklick öffnet das Menü.")
            button.setAccessibilityCustomActions([NSAccessibilityCustomAction(name: "Menü öffnen") { [weak self] in
                self?.showMenu()
                return true
            }])
        }
        NSWorkspace.shared.notificationCenter.addObserver(self, selector: #selector(tick),
            name: NSWorkspace.didWakeNotification, object: nil)
        NotificationCenter.default.addObserver(self, selector: #selector(tick), name: .NSSystemClockDidChange, object: nil)
        update()
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        showMenu()
        return false
    }

    @objc private func click() {
        guard let button = statusItem.button else { return }
        if let event = NSApp.currentEvent {
            let pt = button.convert(event.locationInWindow, from: nil)
            let onArrow = pt.x >= button.bounds.midX + 6
            if event.type == .rightMouseUp || event.modifierFlags.contains(.control) ||
                (event.type == .leftMouseUp && onArrow) || event.modifierFlags.contains(.option) {
                showMenu()
                return
            }
        }
        if pending { resumeNow() }
        else { begin(preset) }
    }

    private func showMenu() {
        guard !isTracking, let button = statusItem?.button else { return }
        isTracking = true
        populate()
        button.highlight(true)
        menu.popUp(positioning: nil, at: NSPoint(x: 0, y: button.bounds.minY + (button.isFlipped ? button.bounds.height : 0) + (button.isFlipped ? 4 : -4)), in: button)
        button.highlight(false)
        isTracking = false
    }

    private func begin(_ choice: DurationChoice) {
        do {
            try monitor.start()
            try engine.start(choice, now: Date())
            issue = nil
        } catch {
            fail(error)
        }
        update()
        if let issue { alert("Pause nicht möglich", issue) }
    }

    @objc private func resumeNow() {
        do { try engine.resume(); issue = nil }
        catch { issue = error.localizedDescription }
        update()
        if let issue { alert("Fortsetzen noch nicht möglich", issue) }
    }

    private func fail(_ error: Error) {
        issue = error.localizedDescription
        if pending {
            do { try engine.resume() } catch { issue = error.localizedDescription }
        }
    }

    @objc private func tick() {
        guard pending else { return }
        let previous = engine.plan
        do {
            if engine.plan != nil { try monitor.check() }
            try engine.refresh(now: Date())
            issue = nil
        } catch { fail(error) }
        if isTracking && previous != engine.plan { menu.cancelTracking() }
        update()
    }

    private func update() {
        if pending {
            if activity == nil {
                activity = ProcessInfo.processInfo.beginActivity(options: .userInitiatedAllowingIdleSystemSleep,
                                                                reason: "iCloud Drive zur gewählten Uhrzeit fortsetzen")
            }
            if timer == nil {
                let t = Timer(timeInterval: 2, target: self, selector: #selector(tick), userInfo: nil, repeats: true)
                t.fireDate = Date().addingTimeInterval(2)
                RunLoop.main.add(t, forMode: .common)
                timer = t
            }
        } else {
            timer?.invalidate()
            timer = nil
            monitor.finish()
            if let activity { ProcessInfo.processInfo.endActivity(activity); self.activity = nil }
        }
        let button = statusItem?.button
        button?.image = mark.image()
        let help = issue ?? (pending ? "\(detail)\nKlick zum Fortsetzen" : detail)
        button?.toolTip = "iCloud Drive · \(help)\nPfeil oder Rechtsklick für weitere Optionen"
        button?.setAccessibilityValue(detail)
        header.display(mark: mark, text: detail, plan: engine.plan)
    }

    private func command(_ title: String, _ symbol: String?, _ action: Selector?, in targetMenu: NSMenu? = nil,
                         choice: DurationChoice? = nil, key: String = "") -> NSMenuItem {
        let item = NSMenuItem(title: title, action: action, keyEquivalent: key)
        item.target = self
        if let symbol {
            item.image = NSImage(systemSymbolName: symbol, accessibilityDescription: nil)?
                .withSymbolConfiguration(.init(pointSize: 14, weight: .regular))
        }
        item.representedObject = choice?.rawValue
        (targetMenu ?? menu).addItem(item)
        return item
    }

    private func populate() {
        menu.removeAllItems()
        let info = NSMenuItem()
        info.view = header
        menu.addItem(info)
        header.display(mark: mark, text: detail, plan: engine.plan)
        if issue != nil { _ = command("Hinweis anzeigen …", "exclamationmark.triangle", #selector(explainIssue)) }
        if pending {
            _ = command("Jetzt fortsetzen", "play.fill", #selector(resumeNow))
            menu.addItem(.separator())
        }
        menu.addItem(.sectionHeader(title: pending ? "Pause neu starten" : "Synchronisierung pausieren"))
        for (c, symbol) in zip(DurationChoice.allCases, ["clock", "clock.arrow.circlepath", "infinity"]) {
            let item = command(c.title, symbol, #selector(pick(_:)), choice: c)
            item.toolTip = c.minutes.map { "Für \($0) Minuten ab jetzt pausieren" } ?? "Beim nächsten Klick oder beim Beenden fortsetzen"
        }
        menu.addItem(.separator())
        let set = command("Klick auf die Wolke", "cursorarrow.click", nil)
        let submenu = NSMenu()
        submenu.autoenablesItems = false
        for c in DurationChoice.allCases {
            let item = command(c.title, nil, #selector(changePreset(_:)), in: submenu, choice: c)
            item.state = c == preset ? .on : .off
        }
        set.submenu = submenu
        let login = SMAppService.mainApp.status
        let autostart = command(login == .requiresApproval ? "Anmeldung erlauben …" : "Bei Anmeldung öffnen",
                                "power", #selector(toggleLogin))
        autostart.state = login == .enabled ? .on : .off
        _ = command("So funktioniert CloudPause …", "questionmark.circle", #selector(about))
        menu.addItem(.separator())
        _ = command(pending ? "Fortsetzen und beenden" : "CloudPause beenden", nil, #selector(quit), key: "q")
    }

    @objc private func pick(_ sender: NSMenuItem) {
        if let key = sender.representedObject as? String, let value = DurationChoice(rawValue: key) { begin(value) }
    }
    @objc private func changePreset(_ sender: NSMenuItem) {
        if let key = sender.representedObject as? String, let value = DurationChoice(rawValue: key) {
            preset = value
            update()
        }
    }
    @objc private func toggleLogin() {
        do {
            let service = SMAppService.mainApp
            switch service.status {
            case .enabled: try service.unregister()
            case .requiresApproval: SMAppService.openSystemSettingsLoginItems()
            default:
                try service.register()
                if service.status == .requiresApproval { SMAppService.openSystemSettingsLoginItems() }
            }
        } catch { alert("Anmeldeobjekt konnte nicht geändert werden", error.localizedDescription) }
    }

    private func alert(_ title: String, _ text: String) {
        let panel = NSAlert()
        panel.messageText = title
        panel.informativeText = text
        panel.addButton(withTitle: "OK")
        NSApp.activate()
        panel.runModal()
    }

    @objc private func explainIssue() { if let issue { alert("CloudPause", issue) } }
    @objc private func about() {
        alert("CloudPause für iCloud Drive", """
        Ein Klick auf die Wolke pausiert, der nächste setzt sofort fort. Mit dem Pfeil oder per Rechtsklick wählst du die Dauer.

        CloudPause hält auf diesem Mac die lokalen Drive-Dienste an. Schon übergebene Übertragungen können weiterlaufen. Finder und Apps können beim Zugriff auf iCloud-Dateien bis zum Fortsetzen warten.

        Fotos und andere Cloud-Anbieter bleiben aktiv. Beim Beenden von CloudPause endet die Pause.
        """)
    }

    @objc private func quit() { NSApp.terminate(nil) }

    func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
        if pending {
            do { try engine.resume() } catch {
                issue = error.localizedDescription
                update()
                if !engine.held.isEmpty { return .terminateCancel }
            }
        }
        monitor.finish()
        return .terminateNow
    }

    func applicationWillTerminate(_ notification: Notification) {
        if pending { try? engine.resume() }
        monitor.finish()
        if lockFD >= 0 { close(lockFD) }
    }
}
