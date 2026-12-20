import AppKit
import Carbon
import ServiceManagement

final class ClipboardHistory: NSObject {
    private struct Shortcut: Codable {
        let key: UInt32
        let modifiers: UInt32
        let label: String
    }

    private let defaults = UserDefaults.standard
    private var shortcut = Shortcut(key: UInt32(kVK_ANSI_V),
                                    modifiers: UInt32(controlKey | optionKey), label: "⌃⌥V")
    private var handler: EventHandlerRef?
    private var hotKey: EventHotKeyRef?
    private var recording: Any?
    private var timer: Timer?
    private var lastChange = 0
    private var entries: [String] = []
    private lazy var enabled = NSButton(checkboxWithTitle: "Keep clipboard history",
                                        target: self, action: #selector(toggle))
    private lazy var login = NSButton(checkboxWithTitle: "Open at Login",
                                      target: self, action: #selector(toggleLogin))
    private lazy var record = NSButton(title: "", target: self, action: #selector(recordShortcut))
    private let hint = NSTextField(labelWithString: "")
    private let openItem = NSMenuItem(title: "Clipboard History", action: #selector(show), keyEquivalent: "")
    private lazy var shortcutRow = NSStackView(views: [NSTextField(labelWithString: "Shortcut"), record])
    lazy var controls: NSStackView = {
        let stack = NSStackView(views: [enabled, shortcutRow, hint, login])
        stack.orientation = .vertical
        stack.alignment = .leading
        stack.spacing = 8
        hint.font = .systemFont(ofSize: 12)
        hint.textColor = .secondaryLabelColor
        return stack
    }()

    func start(in menu: NSMenu) {
        if let data = defaults.data(forKey: "ClipboardShortcut"),
           let saved = try? JSONDecoder().decode(Shortcut.self, from: data) {
            shortcut = saved
        }
        openItem.target = self
        menu.addItem(openItem)
        login.state = SMAppService.mainApp.status == .enabled ? .on : .off
        enabled.state = defaults.bool(forKey: "ClipboardEnabled") ? .on : .off

        var event = EventTypeSpec(eventClass: OSType(kEventClassKeyboard),
                                  eventKind: UInt32(kEventHotKeyPressed))
        InstallEventHandler(GetApplicationEventTarget(), { _, _, context in
            guard let context else { return OSStatus(eventNotHandledErr) }
            Unmanaged<ClipboardHistory>.fromOpaque(context).takeUnretainedValue().show()
            return noErr
        }, 1, &event, Unmanaged.passUnretained(self).toOpaque(), &handler)
        NotificationCenter.default.addObserver(self, selector: #selector(windowResigned(_:)),
            name: NSWindow.didResignKeyNotification, object: nil)
        toggle()
    }

    func stop() {
        cancelRecording()
        timer?.invalidate()
        timer = nil
        if let hotKey { UnregisterEventHotKey(hotKey) }
        hotKey = nil
        entries.removeAll()
    }

    @objc private func toggle() {
        let active = enabled.state == .on
        defaults.set(active, forKey: "ClipboardEnabled")
        openItem.isEnabled = active
        record.isEnabled = active
        record.title = shortcut.label
        guard active else {
            stop()
            hint.stringValue = "Enable to remember the last 25 text copies in memory."
            return
        }
        if !bind(shortcut) { hint.stringValue = "Shortcut unavailable. Click it to choose another." }
        lastChange = NSPasteboard.general.changeCount
        let poll = Timer(timeInterval: 0.4, repeats: true) { [weak self] _ in self?.capture() }
        RunLoop.main.add(poll, forMode: .common)
        timer = poll
    }

    @objc private func toggleLogin() {
        let service = SMAppService.mainApp
        do {
            if login.state == .on {
                try service.register()
                if service.status == .requiresApproval { SMAppService.openSystemSettingsLoginItems() }
            } else {
                try service.unregister()
            }
        } catch {
            hint.stringValue = "Check Login Items in System Settings."
        }
        login.state = service.status == .enabled ? .on : .off
    }

    private func bind(_ next: Shortcut) -> Bool {
        var newKey: EventHotKeyRef?
        let id = EventHotKeyID(signature: 0x434C4950, id: 1)
        guard handler != nil,
              RegisterEventHotKey(next.key, next.modifiers, id, GetApplicationEventTarget(),
                                  0, &newKey) == noErr else { return false }
        if let hotKey { UnregisterEventHotKey(hotKey) }
        hotKey = newKey
        shortcut = next
        defaults.set(try? JSONEncoder().encode(next), forKey: "ClipboardShortcut")
        record.title = next.label
        openItem.title = "Clipboard History    " + next.label
        hint.stringValue = "Click the shortcut to change it. History clears on quit."
        return true
    }

    @objc private func windowResigned(_ notification: Notification) {
        cancelRecording()
    }

    private func cancelRecording() {
        guard let recording else { return }
        NSEvent.removeMonitor(recording)
        self.recording = nil
        record.title = shortcut.label
        hint.stringValue = "Click the shortcut to change it. History clears on quit."
    }

    @objc private func recordShortcut() {
        if recording != nil { cancelRecording(); return }
        record.title = "Press keys…"
        hint.stringValue = "Use ⌃, ⌥ or ⌘ with a letter or digit. Esc cancels."
        recording = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
            guard let self else { return event }
            if event.keyCode == kVK_Escape { self.cancelRecording(); return nil }
            let flags = event.modifierFlags
            guard !flags.intersection([.control, .option, .command]).isEmpty,
                  let key = event.charactersIgnoringModifiers?.uppercased(), key.count == 1,
                  key.allSatisfy({ $0.isLetter || $0.isNumber }) else { NSSound.beep(); return nil }
            var mask: UInt32 = 0
            var label = ""
            if flags.contains(.control) { mask |= UInt32(controlKey); label += "⌃" }
            if flags.contains(.option) { mask |= UInt32(optionKey); label += "⌥" }
            if flags.contains(.shift) { mask |= UInt32(shiftKey); label += "⇧" }
            if flags.contains(.command) { mask |= UInt32(cmdKey); label += "⌘" }
            self.cancelRecording()
            if !self.bind(Shortcut(key: UInt32(event.keyCode), modifiers: mask, label: label + key)) {
                self.hint.stringValue = "Shortcut unavailable. Choose another."
            }
            return nil
        }
    }

    private func capture() {
        let board = NSPasteboard.general
        let change = board.changeCount
        guard change != lastChange else { return }
        lastChange = change
        let excluded = ["org.nspasteboard.ConcealedType", "org.nspasteboard.TransientType",
                        "org.nspasteboard.AutoGeneratedType", "com.agilebits.onepassword"]
        guard let types = board.types, !types.contains(where: { excluded.contains($0.rawValue) }),
              let text = board.string(forType: .string), text.utf8.count <= 1_000_000,
              !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
              board.changeCount == change else { return }
        remember(text)
    }

    private func remember(_ text: String) {
        entries.removeAll { $0 == text }
        entries.insert(text, at: 0)
        if entries.count > 25 { entries.removeLast() }
    }

    @objc private func show() {
        guard timer != nil else { return }
        if recording != nil { cancelRecording(); return }
        capture()
        let menu = NSMenu()
        menu.addItem(withTitle: entries.isEmpty ? "Copy text to start a history" : "Choose text to copy",
                     action: nil, keyEquivalent: "")
        for text in entries {
            let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
            let preview = trimmed.prefix(100).split(whereSeparator: { $0.isWhitespace }).joined(separator: " ")
            let title = String(preview.prefix(60)) + (preview.count > 60 || !trimmed.dropFirst(100).isEmpty ? "…" : "")
            let item = menu.addItem(withTitle: title, action: #selector(selectEntry(_:)), keyEquivalent: "")
            item.representedObject = text
            item.target = self
        }
        if !entries.isEmpty {
            menu.addItem(.separator())
            menu.addItem(withTitle: "Clear History", action: #selector(clear), keyEquivalent: "").target = self
        }
        menu.popUp(positioning: nil, at: NSEvent.mouseLocation, in: nil)
    }

    @objc private func selectEntry(_ sender: NSMenuItem) {
        guard let text = sender.representedObject as? String else { return }
        let board = NSPasteboard.general
        board.clearContents()
        guard board.setString(text, forType: .string) else { NSSound.beep(); return }
        lastChange = board.changeCount
        remember(text)
    }

    @objc private func clear() {
        entries.removeAll()
        lastChange = NSPasteboard.general.changeCount
    }
}
