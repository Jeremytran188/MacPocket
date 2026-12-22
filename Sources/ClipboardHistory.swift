import AppKit
import Carbon
import ImageIO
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
    private enum Entry {
        case text(String)
        case image(Data, NSPasteboard.PasteboardType, NSImage)

        var imageBytes: Int {
            if case let .image(data, _, _) = self { return data.count }
            return 0
        }

        func matches(_ other: Entry) -> Bool {
            switch (self, other) {
            case let (.text(a), .text(b)): return a == b
            case let (.image(a, _, _), .image(b, _, _)): return a == b
            default: return false
            }
        }
    }

    private let imageBudget = 128 * 1024 * 1024
    private var entries: [Entry] = []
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
            hint.stringValue = "Keep up to 25 copied texts and images in memory."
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
        guard let types = board.types, !types.contains(where: { excluded.contains($0.rawValue) }) else { return }
        for type in [NSPasteboard.PasteboardType.png, .tiff] where types.contains(type) {
            guard let data = board.data(forType: type), data.count <= imageBudget,
                  let preview = thumbnail(data) else { continue }
            guard board.changeCount == change else { return }
            remember(.image(data, type, preview))
            return
        }
        guard let text = board.string(forType: .string), text.utf8.count <= 1_000_000,
              !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
              board.changeCount == change else { return }
        remember(.text(text))
    }

    private func thumbnail(_ data: Data) -> NSImage? {
        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceThumbnailMaxPixelSize: 256
        ]
        guard let source = CGImageSourceCreateWithData(data as CFData, nil),
              let image = CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary)
        else { return nil }
        let size = NSSize(width: CGFloat(image.width) / 2, height: CGFloat(image.height) / 2)
        return NSImage(cgImage: image, size: size)
    }

    private func remember(_ entry: Entry) {
        entries.removeAll { $0.matches(entry) }
        entries.insert(entry, at: 0)
        if entries.count > 25 { entries.removeLast() }
        var bytes = entries.reduce(0) { $0 + $1.imageBytes }
        while bytes > imageBudget, let index = entries.lastIndex(where: { $0.imageBytes > 0 }) {
            bytes -= entries.remove(at: index).imageBytes
        }
    }

    @objc private func show() {
        guard timer != nil else { return }
        if recording != nil { cancelRecording(); return }
        capture()
        let menu = NSMenu()
        menu.addItem(withTitle: entries.isEmpty ? "Copy text or an image to start" : "Choose an item to copy",
                     action: nil, keyEquivalent: "")
        for entry in entries {
            let item = menu.addItem(withTitle: "", action: #selector(selectEntry(_:)), keyEquivalent: "")
            switch entry {
            case .text(let text):
                let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
                let preview = trimmed.prefix(100).split(whereSeparator: { $0.isWhitespace }).joined(separator: " ")
                item.title = String(preview.prefix(60)) + (preview.count > 60 || !trimmed.dropFirst(100).isEmpty ? "…" : "")
                if item.title != text {
                    item.toolTip = text
                }
            case .image(_, _, let preview):
                item.setAccessibilityLabel("Image")
                item.image = preview
            }
            item.representedObject = entry
            item.target = self
        }
        if !entries.isEmpty {
            menu.addItem(.separator())
            menu.addItem(withTitle: "Clear History", action: #selector(clear), keyEquivalent: "").target = self
        }
        menu.popUp(positioning: nil, at: NSEvent.mouseLocation, in: nil)
    }

    @objc private func selectEntry(_ sender: NSMenuItem) {
        guard let entry = sender.representedObject as? Entry else { return }
        let board = NSPasteboard.general
        board.clearContents()
        let copied: Bool
        switch entry {
        case .text(let text): copied = board.setString(text, forType: .string)
        case .image(let data, let type, _): copied = board.setData(data, forType: type)
        }
        guard copied else { NSSound.beep(); return }
        lastChange = board.changeCount
        remember(entry)
    }

    @objc private func clear() {
        entries.removeAll()
        lastChange = NSPasteboard.general.changeCount
    }
}
