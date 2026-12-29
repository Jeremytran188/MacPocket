import AppKit
import Carbon
import ImageIO
import ServiceManagement

final class ClipboardHistory: NSObject {
    private let defaults = UserDefaults.standard
    private lazy var shortcut = GlobalShortcut(
        id: 1, preference: "ClipboardShortcut", title: "Clipboard History",
        key: Int(kVK_ANSI_V), label: "⌃⌥V", help: "Click the shortcut to change it. History clears on quit."
    ) { [weak self] in self?.show() }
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
    lazy var controls: NSStackView = {
        let stack = NSStackView(views: [enabled, shortcut.controls, login])
        stack.orientation = .vertical
        stack.alignment = .leading
        stack.spacing = 8
        return stack
    }()

    func start(in menu: NSMenu) {
        shortcut.add(to: menu)
        login.state = SMAppService.mainApp.status == .enabled ? .on : .off
        enabled.state = defaults.bool(forKey: "ClipboardEnabled") ? .on : .off

        toggle()
    }

    func stop() {
        shortcut.disable()
        timer?.invalidate()
        timer = nil
        entries.removeAll()
    }

    @objc private func toggle() {
        let active = enabled.state == .on
        defaults.set(active, forKey: "ClipboardEnabled")
        guard active else {
            stop()
            shortcut.hint.stringValue = "Keep up to 25 copied texts and images in memory."
            return
        }
        shortcut.enable()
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
            shortcut.hint.stringValue = "Check Login Items in System Settings."
        }
        login.state = service.status == .enabled ? .on : .off
    }

    private func capture() {
        let board = NSPasteboard.general
        let change = board.changeCount
        guard change != lastChange else { return }
        lastChange = change
        guard let types = board.trackableTypes else { return }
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

    private func show() {
        guard timer != nil else { return }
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
        case .image(let data, let type, _):
            copied = board.setData(data, forType: type)
            if copied { board.setData(Data(), forType: NSPasteboard.restoredImage) }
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
