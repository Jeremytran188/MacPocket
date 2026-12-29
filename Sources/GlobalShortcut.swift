import AppKit
import Carbon

final class GlobalShortcut: NSObject {
    private struct Shortcut: Codable {
        let key: UInt32
        let modifiers: UInt32
        let label: String
    }

    // Carbon sends all app hotkeys to the same event target.
    private static var active: [UInt32: GlobalShortcut] = [:]
    private static weak var recorder: GlobalShortcut?
    private static let signature: OSType = 0x4D504B54 // MPKT
    private static let installed: Bool = {
        var spec = EventTypeSpec(eventClass: OSType(kEventClassKeyboard),
                                 eventKind: UInt32(kEventHotKeyPressed))
        return InstallEventHandler(GetApplicationEventTarget(), { _, event, _ in
            var id = EventHotKeyID()
            guard GetEventParameter(event, EventParamName(kEventParamDirectObject),
                                    EventParamType(typeEventHotKeyID), nil,
                                    MemoryLayout<EventHotKeyID>.size, nil, &id) == noErr,
                  id.signature == GlobalShortcut.signature,
                  let shortcut = GlobalShortcut.active[id.id] else {
                return OSStatus(eventNotHandledErr)
            }
            shortcut.invoke()
            return noErr
        }, 1, &spec, nil, nil) == noErr
    }()

    private let id: UInt32
    private let preference: String
    private let title: String
    private let help: String
    private let action: () -> Void
    private let defaultShortcut: Shortcut
    private var shortcut: Shortcut
    private var hotKey: EventHotKeyRef?
    private var recording: Any?
    private lazy var item = NSMenuItem(title: title, action: #selector(invoke), keyEquivalent: "")
    private lazy var record = NSButton(title: shortcut.label, target: self, action: #selector(recordShortcut))
    private lazy var reset = NSButton(title: "Reset", target: self, action: #selector(resetShortcut))
    let hint = NSTextField(labelWithString: "")
    lazy var controls: NSStackView = {
        record.toolTip = "Click to change the shortcut for " + title
        record.setAccessibilityLabel("Change shortcut for " + title)
        reset.toolTip = "Restore " + defaultShortcut.label
        let row = NSStackView(views: [NSTextField(labelWithString: title), record, reset])
        let stack = NSStackView(views: [row, hint])
        stack.orientation = .vertical
        stack.alignment = .leading
        stack.spacing = 6
        hint.font = .systemFont(ofSize: 12)
        hint.textColor = .secondaryLabelColor
        return stack
    }()

    init(id: UInt32, preference: String, title: String, key: Int, label: String,
         help: String, action: @escaping () -> Void) {
        self.id = id
        self.preference = preference
        self.title = title
        self.help = help
        self.action = action
        defaultShortcut = Shortcut(key: UInt32(key), modifiers: UInt32(controlKey | optionKey), label: label)
        if let data = UserDefaults.standard.data(forKey: preference),
           let saved = try? JSONDecoder().decode(Shortcut.self, from: data) {
            shortcut = saved
        } else {
            shortcut = defaultShortcut
        }
        super.init()
        item.target = self
        NotificationCenter.default.addObserver(self, selector: #selector(windowResigned(_:)),
            name: NSWindow.didResignKeyNotification, object: nil)
    }

    func add(to menu: NSMenu) {
        menu.addItem(item)
    }

    func enable() {
        item.isEnabled = true
        record.isEnabled = true
        reset.isEnabled = true
        updateResetButton()
        if !bind(shortcut) { hint.stringValue = "Shortcut unavailable. Click it to choose another." }
    }

    func disable() {
        cancelRecording()
        if let hotKey { UnregisterEventHotKey(hotKey) }
        hotKey = nil
        Self.active[id] = nil
        item.isEnabled = false
        item.title = title
        record.isEnabled = false
        reset.isEnabled = false
        updateResetButton()
    }

    @objc private func invoke() {
        if let recorder = Self.recorder {
            recorder.cancelRecording()
            if recorder !== self { recorder.hint.stringValue = "Shortcut already in use. Choose another." }
            return
        }
        action()
    }

    private func bind(_ next: Shortcut) -> Bool {
        if hotKey != nil, next.key == shortcut.key, next.modifiers == shortcut.modifiers {
            hint.stringValue = help
            return true
        }
        var newKey: EventHotKeyRef?
        let eventID = EventHotKeyID(signature: Self.signature, id: id)
        guard Self.installed,
              RegisterEventHotKey(next.key, next.modifiers, eventID, GetApplicationEventTarget(),
                                  0, &newKey) == noErr else { return false }
        if let hotKey { UnregisterEventHotKey(hotKey) }
        hotKey = newKey
        Self.active[id] = self
        shortcut = next
        UserDefaults.standard.set(try? JSONEncoder().encode(next), forKey: preference)
        record.title = next.label
        updateResetButton()
        item.title = title + "    " + next.label
        hint.stringValue = help
        return true
    }

    private func updateResetButton() {
        reset.isHidden = shortcut.key == defaultShortcut.key && shortcut.modifiers == defaultShortcut.modifiers
    }

    @objc private func resetShortcut() {
        Self.recorder?.cancelRecording()
        if !bind(defaultShortcut) {
            hint.stringValue = "Default shortcut unavailable. Your shortcut is unchanged."
        }
    }

    @objc private func windowResigned(_ notification: Notification) {
        cancelRecording()
    }

    private func cancelRecording() {
        guard let recording else { return }
        NSEvent.removeMonitor(recording)
        self.recording = nil
        Self.recorder = nil
        record.title = shortcut.label
        hint.stringValue = hotKey == nil ? "Shortcut unavailable. Click it to choose another." : help
    }

    @objc private func recordShortcut() {
        if recording != nil { cancelRecording(); return }
        Self.recorder?.cancelRecording()
        Self.recorder = self
        record.title = "Press keys…"
        hint.stringValue = "Use ⌃, ⌥ or ⌘ with a key. Esc cancels."
        recording = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
            guard let self else { return event }
            if event.keyCode == kVK_Escape { self.cancelRecording(); return nil }
            let flags = event.modifierFlags
            // Remove Shift too, so Shift + 4 is displayed as ⇧4 on a US keyboard.
            guard !flags.intersection([.control, .option, .command]).isEmpty,
                  let character = event.characters(byApplyingModifiers: []), character.count == 1,
                  character == " " || character.allSatisfy({
                      $0.isLetter || $0.isNumber || $0.isPunctuation || $0.isSymbol
                  }) else {
                self.hint.stringValue = "Try ⌃, ⌥ or ⌘ with a letter, digit, symbol or Space."
                NSSound.beep()
                return nil
            }
            let key = character == " " ? "Space" : character.uppercased()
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
}
