import AppKit
import Sparkle

final class MenuBarApp: NSObject, NSApplicationDelegate, NSMenuDelegate {
    private enum PanelChange: Equatable {
        case none
        case turningOff(until: TimeInterval)
        case off
        case restoring(until: TimeInterval)
    }

    private let displays = DisplayControl()
    private let clipboard = ClipboardHistory()
    private let scanner = ScreenScanner()
    private var updater: SPUStandardUpdaterController?
    private lazy var checkUpdates = NSMenuItem(title: "Check for Updates…",
                                               action: #selector(checkForUpdates), keyEquivalent: "")
    private lazy var statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
    private let status = NSMenuItem(title: "", action: nil, keyEquivalent: "")
    private let toggle = NSMenuItem(title: "", action: #selector(toggleBuiltIn), keyEquivalent: "")
    private let statusLabel = NSTextField(wrappingLabelWithString: "")
    private lazy var toggleButton = NSButton(title: "", target: self, action: #selector(toggleBuiltIn))
    private lazy var automaticCheckbox = NSButton(
        checkboxWithTitle: "Turn Off Automatically",
        target: self,
        action: #selector(toggleAutomatic)
    )
    private lazy var controlsWindow = makeControlsWindow()
    private let automatic = NSMenuItem(
        title: "Turn Off Automatically",
        action: #selector(toggleAutomatic),
        keyEquivalent: ""
    )
    private let automaticPreference = "AutomaticDisplayOff"

    private var panelChange = PanelChange.none
    private var triedAutomaticOff = false
    private var message: String?
    private var timer: Timer?
    private var pendingRefresh: DispatchWorkItem?

    private var automaticEnabled: Bool {
        UserDefaults.standard.bool(forKey: automaticPreference)
    }

    private var now: TimeInterval { ProcessInfo.processInfo.systemUptime }

    func applicationDidFinishLaunching(_ notification: Notification) {
        let menu = NSMenu()
        menu.autoenablesItems = false
        menu.delegate = self
        status.isEnabled = false
        toggle.target = self
        automatic.target = self
        menu.addItem(status)
        menu.addItem(.separator())
        menu.addItem(toggle)
        menu.addItem(automatic)
        menu.addItem(.separator())
        clipboard.start(in: menu)
        scanner.start(in: menu)
        menu.addItem(.separator())
        let controls = NSMenuItem(title: "Show Controls", action: #selector(showControls), keyEquivalent: "")
        controls.target = self
        menu.addItem(controls)
        if Bundle.main.object(forInfoDictionaryKey: "SUPublicEDKey") != nil {
            updater = SPUStandardUpdaterController(startingUpdater: true, updaterDelegate: nil,
                                                   userDriverDelegate: nil)
        } else {
            checkUpdates.title = "View Releases on GitHub…"
        }
        checkUpdates.target = self
        menu.addItem(checkUpdates)
        let quit = NSMenuItem(title: "Quit MacPocket", action: #selector(quitApp), keyEquivalent: "q")
        quit.target = self
        menu.addItem(quit)
        statusItem.menu = menu
        if let button = statusItem.button {
            let logo = NSApp.applicationIconImage.copy() as? NSImage
            logo?.size = NSSize(width: 18, height: 18)
            button.image = logo
            button.title = logo == nil ? "◧" : ""
            button.setAccessibilityLabel("MacPocket")
        }

        refreshDisplays()
        showControls()
        guard displays.isAvailable else { return }

        NotificationCenter.default.addObserver(
            self, selector: #selector(screensChanged(_:)),
            name: NSApplication.didChangeScreenParametersNotification, object: nil
        )
        NSWorkspace.shared.notificationCenter.addObserver(
            self, selector: #selector(screensChanged(_:)),
            name: NSWorkspace.screensDidWakeNotification, object: nil
        )

        // A periodic check also catches missed disconnect and wake notifications.
        let timer = Timer(timeInterval: 2, target: self, selector: #selector(poll(_:)),
                          userInfo: nil, repeats: true)
        timer.tolerance = 0.25
        RunLoop.main.add(timer, forMode: .common)
        self.timer = timer
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows: Bool) -> Bool {
        showControls()
        return false
    }

    func menuWillOpen(_ menu: NSMenu) {
        checkUpdates.isEnabled = updater?.updater.canCheckForUpdates ?? true
        render(try? displays.snapshot())
    }

    @objc private func checkForUpdates() {
        if let updater {
            updater.checkForUpdates(nil)
        } else if let url = URL(string: "https://github.com/Jeremytran188/MacPocket/releases") {
            NSWorkspace.shared.open(url)
        }
    }

    func applicationWillTerminate(_ notification: Notification) {
        scanner.stop()
        clipboard.stop()
        timer?.invalidate()
        pendingRefresh?.cancel()
        NotificationCenter.default.removeObserver(self)
        NSWorkspace.shared.notificationCenter.removeObserver(self)
        if panelChange != .none {
            try? displays.setBuiltInEnabled(true)
        }
    }

    @objc private func poll(_ timer: Timer) {
        refreshDisplays()
    }

    @objc private func screensChanged(_ notification: Notification) {
        DispatchQueue.main.async { [weak self] in
            guard let self else { return }
            self.pendingRefresh?.cancel()
            let refresh = DispatchWorkItem { [weak self] in self?.refreshDisplays() }
            self.pendingRefresh = refresh
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.35, execute: refresh)
        }
    }

    @objc private func toggleBuiltIn() {
        triedAutomaticOff = true
        if panelChange == .off {
            restorePanel()
        } else if panelChange == .none {
            turnOffPanel()
        }
        render(try? displays.snapshot())
    }

    @objc private func toggleAutomatic() {
        let enabled = !automaticEnabled
        UserDefaults.standard.set(enabled, forKey: automaticPreference)
        triedAutomaticOff = false
        message = nil
        if !enabled && panelChange != .none {
            restorePanel()
        }
        refreshDisplays()
    }

    @objc private func quitApp() {
        NSApp.terminate(nil)
    }

    @objc private func showControls() {
        NSApp.activate(ignoringOtherApps: true)
        controlsWindow.makeKeyAndOrderFront(nil)
        controlsWindow.orderFrontRegardless()
    }

    private func makeControlsWindow() -> NSWindow {
        let window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 430, height: 415),
            styleMask: [.titled, .closable],
            backing: .buffered,
            defer: false
        )
        window.title = "MacPocket"
        window.isReleasedWhenClosed = false

        let buttons = NSStackView(views: [
            toggleButton,
            NSButton(title: "Quit", target: self, action: #selector(quitApp))
        ])
        buttons.orientation = .horizontal
        buttons.spacing = 8

        let content = NSStackView(views: [
            statusLabel, buttons, automaticCheckbox, scanner.controls, clipboard.controls
        ])
        content.orientation = .vertical
        content.alignment = .leading
        content.spacing = 12
        content.translatesAutoresizingMaskIntoConstraints = false

        let view = NSView()
        view.addSubview(content)
        window.contentView = view
        NSLayoutConstraint.activate([
            content.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 20),
            content.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -20),
            content.topAnchor.constraint(equalTo: view.topAnchor, constant: 20),
            content.bottomAnchor.constraint(lessThanOrEqualTo: view.bottomAnchor, constant: -20),
            statusLabel.widthAnchor.constraint(equalTo: content.widthAnchor)
        ])
        window.center()
        return window
    }

    private func refreshDisplays() {
        guard let current = try? displays.snapshot() else {
            render(nil)
            return
        }
        if !current.hasExtendedDisplay {
            triedAutomaticOff = false
        }

        switch panelChange {
        case .turningOff(let deadline):
            if !current.hasExtendedDisplay {
                restorePanel()
            } else if current.builtIn == nil {
                panelChange = .off
            } else if now >= deadline {
                panelChange = .none
                message = "The built-in display stayed on."
            }
        case .off:
            if current.builtIn != nil {
                panelChange = .none
                message = nil
            } else if !current.hasExtendedDisplay {
                restorePanel()
            }
        case .restoring(let deadline):
            if current.builtIn != nil {
                panelChange = .none
                message = nil
            } else if now >= deadline {
                panelChange = .off
                if message == nil { message = "The display is still off. Try turning it on again." }
            }
        case .none:
            if displays.isAvailable && automaticEnabled && !triedAutomaticOff && current.canTurnOffBuiltIn {
                triedAutomaticOff = true
                turnOffPanel()
            }
        }

        render(current)
    }

    private func turnOffPanel() {
        message = nil
        do {
            try displays.setBuiltInEnabled(false)
            panelChange = .turningOff(until: now + 2)
        } catch {
            message = error.localizedDescription
        }
    }

    private func restorePanel() {
        message = nil
        panelChange = .restoring(until: now + 2)
        do {
            try displays.setBuiltInEnabled(true)
        } catch {
            message = error.localizedDescription
        }
    }

    private func render(_ current: DisplaySnapshot?) {
        let available = displays.isAvailable
        automatic.isEnabled = available
        automatic.state = automaticEnabled ? .on : .off
        toggle.title = panelChange == .off ? "Turn On Built-in Display" : "Turn Off Built-in Display"
        toggle.isEnabled = available && (
            panelChange == .off || (panelChange == .none && current?.canTurnOffBuiltIn == true)
        )

        if !available {
            status.title = DisplayError.unavailable.localizedDescription
        } else if let message {
            status.title = message
        } else {
            switch panelChange {
            case .turningOff: status.title = "Turning off built-in display…"
            case .off: status.title = "Built-in display is off"
            case .restoring: status.title = "Restoring built-in display…"
            case .none:
                if let current {
                    if current.builtIn == nil {
                        status.title = "Built-in display is unavailable"
                    } else if current.canTurnOffBuiltIn {
                        status.title = "Built-in display is on"
                    } else if current.externalDisplays.isEmpty {
                        status.title = "Connect an external monitor"
                    } else {
                        status.title = "Use an active extended display"
                    }
                } else {
                    status.title = "Couldn't read current displays"
                }
            }
        }

        statusLabel.stringValue = status.title
        toggleButton.title = toggle.title
        toggleButton.isEnabled = toggle.isEnabled
        automaticCheckbox.isEnabled = automatic.isEnabled
        automaticCheckbox.state = automatic.state

        let symbol = panelChange == .off ? "display" : "macbook"
        status.image = NSImage(systemSymbolName: symbol, accessibilityDescription: nil)
        statusItem.button?.toolTip = status.title
    }
}

@main
enum MacPocketApp {
    @MainActor
    static func main() {
        let app = NSApplication.shared
        let delegate = MenuBarApp()
        app.setActivationPolicy(.accessory)
        app.delegate = delegate
        withExtendedLifetime(delegate) {
            app.run()
        }
    }
}
