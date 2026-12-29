import AppKit
import Carbon

final class ScreenScanner: NSObject {
    private lazy var shortcut = GlobalShortcut(
        id: 2, preference: "ScreenScanShortcut", title: "Copy Text or QR Code",
        key: Int(kVK_ANSI_T), label: "⌃⌥T", help: "Direct capture needs Screen Recording. Click keys to edit."
    ) { [weak self] in self?.scan() }
    private let automaticPreference = "ScanClipboardScreenshots"
    private var monitor: ScreenshotMonitor?
    private lazy var automatic = NSButton(
        checkboxWithTitle: "Scan screenshots copied to the clipboard",
        target: self, action: #selector(toggleAutomatic)
    )
    lazy var controls: NSStackView = {
        let hint = NSTextField(labelWithString: "Press ⌃⇧⌘4 and drag. No Screen Recording access needed.")
        hint.font = .systemFont(ofSize: 12)
        hint.textColor = .secondaryLabelColor
        let stack = NSStackView(views: [automatic, hint, shortcut.controls])
        stack.orientation = .vertical
        stack.alignment = .leading
        stack.spacing = 8
        return stack
    }()

    private var waitingForRelease: Timer?
    private var capture: Process?
    private var directory: URL?
    private var notice: NSPanel?

    func start(in menu: NSMenu) {
        shortcut.add(to: menu)
        shortcut.enable()
        automatic.state = UserDefaults.standard.bool(forKey: automaticPreference) ? .on : .off
        updateMonitor()
    }

    @objc private func toggleAutomatic() {
        UserDefaults.standard.set(automatic.state == .on, forKey: automaticPreference)
        updateMonitor()
    }

    private func updateMonitor() {
        monitor = nil
        guard automatic.state == .on else { return }
        monitor = ScreenshotMonitor { [weak self] result in self?.finish(result) }
        monitor?.start()
    }

    func stop() {
        monitor = nil
        shortcut.disable()
        waitingForRelease?.invalidate()
        waitingForRelease = nil
        if let capture, capture.isRunning { capture.terminate() }
        capture = nil
        if let directory { try? FileManager.default.removeItem(at: directory) }
        directory = nil
    }

    private func scan() {
        guard capture == nil, waitingForRelease == nil else { return }
        notice?.orderOut(nil)
        // Holding Control tells screencapture to put the image on the clipboard.
        guard NSEvent.modifierFlags.contains(.control) else { startCapture(); return }
        waitingForRelease = Timer.scheduledTimer(withTimeInterval: 0.04, repeats: true) { [weak self] timer in
            guard !NSEvent.modifierFlags.contains(.control) else { return }
            timer.invalidate()
            self?.waitingForRelease = nil
            self?.startCapture()
        }
    }

    private func startCapture() {
        guard CGPreflightScreenCaptureAccess() || CGRequestScreenCaptureAccess() else {
            let alert = NSAlert()
            alert.messageText = "Allow MacPocket to read your selection"
            alert.informativeText = "In System Settings → Privacy & Security, allow screen recording for MacPocket. Quit and reopen MacPocket if prompted, then try again."
            alert.addButton(withTitle: "Open System Settings")
            alert.addButton(withTitle: "Cancel")
            NSApp.activate(ignoringOtherApps: true)
            if alert.runModal() == .alertFirstButtonReturn,
               let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_ScreenCapture") {
                NSWorkspace.shared.open(url)
            }
            return
        }

        // Use the system crosshair on any display. Keep the image off the pasteboard.
        let files = FileManager.default
        let folder = files.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        let file = folder.appendingPathComponent("selection.png")
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/sbin/screencapture")
        process.arguments = ["-i", "-s", "-x", "-d", "-t", "png", file.path]
        process.terminationHandler = { [weak self] process in
            // Escape exits without creating a file.
            let result: Result<ScreenRecognition?, Error>?
            if FileManager.default.fileExists(atPath: file.path) {
                result = Result { try ScreenRecognition.read(Data(contentsOf: file)) }
            } else {
                result = nil
            }
            try? FileManager.default.removeItem(at: folder)
            DispatchQueue.main.async { [weak self] in
                guard let self, self.capture === process else { return }
                self.capture = nil
                self.directory = nil
                if let result { self.finish(result) }
            }
        }
        do {
            try files.createDirectory(at: folder, withIntermediateDirectories: false,
                                      attributes: [.posixPermissions: 0o700])
            directory = folder
            capture = process
            try process.run()
        } catch {
            capture = nil
            if let directory { try? files.removeItem(at: directory) }
            directory = nil
            showNotice("Couldn’t start screen capture")
        }
    }

    private func finish(_ result: Result<ScreenRecognition?, Error>) {
        switch result {
        case .failure:
            showNotice("Couldn’t read the selection. Try again.")
        case .success(nil):
            showNotice("No text or QR code found")
        case .success(let scan?):
            let board = NSPasteboard.general
            board.clearContents()
            guard board.setString(scan.content, forType: .string) else {
                showNotice("Couldn’t copy to the clipboard")
                return
            }
            switch scan {
            case .qr(let codes):
                showNotice(codes.count == 1 ? "QR code copied" : "\(codes.count) QR codes copied")
            case .text:
                showNotice("Text copied")
            }
        }
    }

    // Confirm the copy without revealing the content or taking focus from the source app.
    private func showNotice(_ message: String) {
        notice?.orderOut(nil)
        let mouse = NSEvent.mouseLocation
        guard let screen = NSScreen.screens.first(where: { $0.frame.contains(mouse) }) ?? NSScreen.main else { return }
        let label = NSTextField(labelWithString: message)
        label.font = .systemFont(ofSize: 14, weight: .medium)
        label.sizeToFit()
        label.setFrameOrigin(NSPoint(x: 18, y: 12))
        let area = screen.visibleFrame
        let width = label.frame.width + 36
        let frame = NSRect(x: area.midX - width / 2, y: area.minY + 48,
                           width: width, height: label.frame.height + 24)
        let panel = NSPanel(contentRect: frame, styleMask: [.borderless, .nonactivatingPanel],
                            backing: .buffered, defer: false)
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.level = .popUpMenu
        panel.hidesOnDeactivate = false
        panel.ignoresMouseEvents = true
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        let background = NSVisualEffectView(frame: NSRect(origin: .zero, size: frame.size))
        background.material = .hudWindow
        background.state = .active
        background.wantsLayer = true
        background.layer?.cornerRadius = 12
        background.layer?.masksToBounds = true
        background.addSubview(label)
        panel.contentView = background
        notice = panel
        panel.orderFrontRegardless()
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.8) { [weak self, weak panel] in
            panel?.orderOut(nil)
            if self?.notice === panel { self?.notice = nil }
        }
    }
}
