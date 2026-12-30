import AppKit

/// Small window for changing the global shortcut. It also opens the full options menu,
/// so every setting stays reachable when the menu bar icon is hidden (for example behind the notch).
final class SettingsWindowController: NSWindowController, NSWindowDelegate {
    /// Registers and saves the shortcut. Returns false when macOS rejects the registration.
    var applyShortcut: (Shortcut) -> Bool = { _ in false }
    /// Called with true when recording starts and false when it ends. The global shortcut must be
    /// unregistered in between, otherwise pressing the current combination never reaches this window.
    var recordingChanged: (Bool) -> Void = { _ in }

    var toggleLaunchAtLogin: () -> Void = {}

    private let optionsMenu: NSMenu
    private let loginButton = NSButton(checkboxWithTitle: L.launchAtLogin, target: nil, action: nil)
    private let shortcutButton = NSButton(title: "", target: nil, action: nil)
    private let hintLabel = NSTextField(wrappingLabelWithString: L.shortcutHint)
    private var keyMonitor: Any?

    init(optionsMenu: NSMenu) {
        self.optionsMenu = optionsMenu
        let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 380, height: 10),
                              styleMask: [.titled, .closable],
                              backing: .buffered, defer: false)
        window.title = L.settingsTitle
        window.isReleasedWhenClosed = false
        super.init(window: window)
        window.delegate = self
        window.contentView = makeContent()
        window.setContentSize(window.contentView!.fittingSize)
        window.center()
    }

    required init?(coder: NSCoder) { fatalError() }

    private func makeContent() -> NSView {
        shortcutButton.target = self
        shortcutButton.action = #selector(toggleRecording)
        shortcutButton.bezelStyle = .rounded
        shortcutButton.widthAnchor.constraint(greaterThanOrEqualToConstant: 130).isActive = true
        showSavedShortcut()

        let reset = NSButton(title: L.reset, target: self, action: #selector(resetShortcut))
        reset.bezelStyle = .rounded

        let row = NSStackView(views: [NSTextField(labelWithString: L.shortcutLabel), shortcutButton, reset])
        row.orientation = .horizontal
        row.spacing = 8

        hintLabel.font = .systemFont(ofSize: NSFont.smallSystemFontSize)
        hintLabel.textColor = .secondaryLabelColor
        hintLabel.preferredMaxLayoutWidth = 340

        let more = NSButton(title: L.moreOptions, target: self, action: #selector(showOptionsMenu(_:)))
        more.bezelStyle = .rounded

        loginButton.target = self
        loginButton.action = #selector(loginClicked)

        let version = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "dev"
        let versionLabel = NSTextField(labelWithString: "Brushtastic \(version)")
        versionLabel.font = .systemFont(ofSize: NSFont.smallSystemFontSize)
        versionLabel.textColor = .secondaryLabelColor
        let footer = NSStackView(views: [more, versionLabel])
        footer.spacing = 12

        let stack = NSStackView(views: [row, hintLabel, loginButton, footer])
        stack.orientation = .vertical
        stack.alignment = .leading
        stack.spacing = 12
        stack.edgeInsets = NSEdgeInsets(top: 20, left: 20, bottom: 20, right: 20)
        // The fitting size leaves out the right inset, so the width is set here: 340 of text plus insets.
        stack.widthAnchor.constraint(equalToConstant: 380).isActive = true
        return stack
    }

    func show() {
        NSApp.activate(ignoringOtherApps: true)
        window?.makeKeyAndOrderFront(nil)
    }

    func showLaunchAtLogin(_ state: NSControl.StateValue, title: String) {
        loginButton.allowsMixedState = state == .mixed
        loginButton.state = state
        loginButton.title = title
    }

    @objc private func loginClicked() {
        toggleLaunchAtLogin()
    }

    private func showSavedShortcut() {
        shortcutButton.title = Settings.shared.shortcut.label
    }

    // MARK: Recording

    @objc private func toggleRecording() {
        if keyMonitor == nil { startRecording() } else { stopRecording() }
    }

    private func startRecording() {
        recordingChanged(true)
        shortcutButton.title = L.shortcutRecording
        hintLabel.stringValue = L.shortcutHint
        keyMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
            self?.record(event)
            return nil
        }
    }

    private func stopRecording() {
        guard let keyMonitor else { return }
        NSEvent.removeMonitor(keyMonitor)
        self.keyMonitor = nil
        recordingChanged(false)
        showSavedShortcut()
    }

    private func record(_ event: NSEvent) {
        let modifiers = event.modifierFlags.intersection([.command, .control, .option, .shift])
        if event.keyCode == 53, modifiers.isEmpty { // Esc
            stopRecording()
            return
        }
        guard let shortcut = Shortcut(event: event) else {
            hintLabel.stringValue = L.shortcutNeedsModifier
            return
        }
        stopRecording()
        save(shortcut)
    }

    @objc private func resetShortcut() {
        stopRecording()
        save(.default)
    }

    private func save(_ shortcut: Shortcut) {
        if shortcut.isReserved {
            hintLabel.stringValue = L.shortcutReserved
            return
        }
        hintLabel.stringValue = applyShortcut(shortcut) ? L.shortcutHint : L.shortcutRejected
        showSavedShortcut()
    }

    @objc private func showOptionsMenu(_ sender: NSButton) {
        stopRecording()
        optionsMenu.popUp(positioning: nil, at: NSPoint(x: 0, y: sender.bounds.maxY + 4), in: sender)
    }

    func windowDidResignKey(_ notification: Notification) {
        stopRecording()
    }

    func windowWillClose(_ notification: Notification) {
        stopRecording()
    }
}
