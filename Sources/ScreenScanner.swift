import AppKit

final class ScreenScanner: NSObject {
    private let suggestionsPreference = "ScanClipboardScreenshots"
    private var monitor: ScreenshotMonitor?
    private lazy var suggestions = NSButton(
        checkboxWithTitle: "Suggest copying text or QR codes from screenshots",
        target: self, action: #selector(toggleSuggestions)
    )
    lazy var controls: NSStackView = {
        let hint = NSTextField(labelWithString: "Press ⌃⇧⌘4 and drag. Ignore the suggestion to keep the image.")
        hint.font = .systemFont(ofSize: 12)
        hint.textColor = .secondaryLabelColor
        let stack = NSStackView(views: [suggestions, hint])
        stack.orientation = .vertical
        stack.alignment = .leading
        stack.spacing = 8
        return stack
    }()

    private var notice: NSPanel?
    private var suggestion: ScreenshotSuggestion?

    func start() {
        suggestions.state = UserDefaults.standard.bool(forKey: suggestionsPreference) ? .on : .off
        updateMonitor()
    }

    @objc private func toggleSuggestions() {
        UserDefaults.standard.set(suggestions.state == .on, forKey: suggestionsPreference)
        updateMonitor()
    }

    private func updateMonitor() {
        stop()
        guard suggestions.state == .on else { return }
        monitor = ScreenshotMonitor(onClipboardChange: { [weak self] in
            if self?.suggestion != nil { self?.dismissNotice() }
        }) { [weak self] suggestion in
            self?.showNotice("Image copied", suggestion: suggestion)
        }
        monitor?.start()
    }

    func stop() {
        monitor = nil
        dismissNotice()
    }

    @objc private func copySuggestion(_ sender: NSButton) {
        guard let suggestion, sender.window === notice else { return }
        guard suggestion.copyIfCurrent() else {
            showNotice("Couldn’t copy to the clipboard")
            return
        }
        switch suggestion.scan {
        case .qr(let codes):
            showNotice(codes.count == 1 ? "QR code copied" : "\(codes.count) QR codes copied")
        case .text:
            showNotice("Text copied")
        }
    }

    private func dismissNotice() {
        notice?.orderOut(nil)
        notice = nil
        suggestion = nil
    }

    // Keep the source app focused and the recognized content private.
    private func showNotice(_ message: String, suggestion: ScreenshotSuggestion? = nil) {
        dismissNotice()
        let mouse = NSEvent.mouseLocation
        guard let screen = NSScreen.screens.first(where: { $0.frame.contains(mouse) }) ?? NSScreen.main else { return }
        let label = NSTextField(labelWithString: message)
        label.font = .systemFont(ofSize: 14, weight: .medium)
        let row = NSStackView(views: [label])
        row.orientation = .horizontal
        row.alignment = .centerY
        row.spacing = 14
        if let suggestion {
            let button = NSButton(title: suggestion.actionTitle, target: self, action: #selector(copySuggestion(_:)))
            row.addArrangedSubview(button)
        }
        row.frame = NSRect(origin: NSPoint(x: 18, y: 12), size: row.fittingSize)
        let area = screen.visibleFrame
        let width = row.frame.width + 36
        let frame = NSRect(x: area.midX - width / 2, y: area.minY + 48,
                           width: width, height: row.frame.height + 24)
        let panel = NSPanel(contentRect: frame, styleMask: [.borderless, .nonactivatingPanel],
                            backing: .buffered, defer: false)
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.level = .popUpMenu
        panel.hidesOnDeactivate = false
        panel.becomesKeyOnlyIfNeeded = true
        panel.ignoresMouseEvents = suggestion == nil
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        let background = NSVisualEffectView(frame: NSRect(origin: .zero, size: frame.size))
        background.material = .hudWindow
        background.state = .active
        background.wantsLayer = true
        background.layer?.cornerRadius = 12
        background.layer?.masksToBounds = true
        background.addSubview(row)
        panel.contentView = background
        notice = panel
        self.suggestion = suggestion
        panel.orderFrontRegardless()
        let duration = suggestion == nil ? 1.8 : 3.0
        DispatchQueue.main.asyncAfter(deadline: .now() + duration) { [weak self, weak panel] in
            guard let self, let panel, self.notice === panel else { return }
            self.dismissNotice()
        }
    }
}
