import AppKit
import Carbon.HIToolbox
import ScreenCaptureKit
import ServiceManagement

final class AppDelegate: NSObject, NSApplicationDelegate, NSMenuDelegate {
    private let store = StrokeStore()
    private var panels: [OverlayPanel] = []
    private var statusItem: NSStatusItem!
    private var hotKey: HotKey?
    private var drawing = false
    private var capturing = false
    /// Incremented when a screenshot ends, so a capture that was cancelled can be discarded.
    private var captureID = 0
    /// Tegnemodus var på da skjermbildet startet, og skal slås på igjen etterpå.
    private var drawingBeforeCapture = false
    /// Har vi allerede bedt macOS om tilgang til skjermopptak i denne økten?
    private var askedForScreenAccess = false
    private let selection = ScreenshotSelection()
    private let loupe = Loupe()
    private let pointer = Pointer()
    private var pointerHotKey: HotKey?
    private var pointerBeforeCapture = false
    private var loupeHotKey: HotKey?
    /// Registered only while the loupe is showing, so the combination is free for other apps otherwise.
    private var loupeZoomHotKey: HotKey?
    private var loupeBeforeCapture = false

    private var toggleItem: NSMenuItem!
    private let toolMenu = NSMenu()
    private let colorMenu = NSMenu()
    private let widthMenu = NSMenu()
    private let transparencyMenu = NSMenu()
    private let loupeMenu = NSMenu()
    private var loupeItem: NSMenuItem!
    private let pointerStyleMenu = NSMenu()
    private var pointerItem: NSMenuItem!
    private var delayLabel: NSTextField!
    private var delaySlider: NSSlider!
    private var exitHintItem: NSMenuItem!
    private var settingsWindow: SettingsWindowController?

    func applicationDidFinishLaunching(_ notification: Notification) {
        store.onChange = { [weak self] in
            self?.panels.forEach { $0.overlayView.needsDisplay = true }
        }
        store.onPartialChange = { [weak self] rect in
            self?.panels.forEach { $0.overlayView.redraw(rect) }
        }
        selection.onChange = { [weak self] in
            self?.panels.forEach { $0.overlayView.needsDisplay = true }
        }
        selection.onFinish = { [weak self] rect, screen in self?.capture(rect, on: screen) }
        selection.onCancel = { [weak self] in self?.finishScreenshot() }

        loupe.onFailure = { [weak self] in self?.loupeFailed($0) }

        setupStatusItem()
        rebuildPanels()

        if !registerHotKey(Settings.shared.shortcut) {
            NSLog("%@", "Brushtastic: could not register \(Settings.shared.shortcut.label) (already in use?)")
        }
        registerLoupeHotKey()
        registerPointerHotKey()

        NotificationCenter.default.addObserver(self, selector: #selector(screensChanged),
                                               name: NSApplication.didChangeScreenParametersNotification,
                                               object: nil)
        NotificationCenter.default.addObserver(self, selector: #selector(exitDrawing),
                                               name: .brushtasticExitDrawing, object: nil)
        NotificationCenter.default.addObserver(self, selector: #selector(takeScreenshot),
                                               name: .brushtasticTakeScreenshot, object: nil)
        NotificationCenter.default.addObserver(self, selector: #selector(toggleLoupe),
                                               name: .brushtasticToggleLoupe, object: nil)
        // Når brukeren bytter Space, sørg for at panelene fortsatt ligger øverst.
        NSWorkspace.shared.notificationCenter.addObserver(self, selector: #selector(spaceChanged),
                                                          name: NSWorkspace.activeSpaceDidChangeNotification,
                                                          object: nil)
    }

    /// Opening the app while it is already running shows the settings window. The menu bar icon
    /// can be hidden behind the notch or by a menu bar manager, and this path does not depend on it.
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        showSettings()
        return false
    }

    // MARK: Global shortcut

    private func registerHotKey(_ shortcut: Shortcut) -> Bool {
        // Release the old registration first; the same combination cannot be registered twice.
        hotKey = nil
        hotKey = HotKey(id: 1, keyCode: shortcut.keyCode, modifiers: shortcut.modifiers) { [weak self] in
            self?.toggleDrawing()
        }
        return hotKey != nil
    }

    private func applyShortcut(_ shortcut: Shortcut) -> Bool {
        guard registerHotKey(shortcut) else {
            _ = registerHotKey(Settings.shared.shortcut)
            return false
        }
        Settings.shared.shortcut = shortcut
        updateShortcutUI()
        return true
    }

    @objc private func showSettings() {
        // The overlay sits above every window and captures the mouse while drawing.
        setDrawing(false)
        if settingsWindow == nil, let menu = statusItem.menu {
            let controller = SettingsWindowController(optionsMenu: menu)
            controller.applyShortcut = { [weak self] in self?.applyShortcut($0) ?? false }
            controller.recordingChanged = { [weak self] recording in
                guard let self else { return }
                if recording {
                    self.hotKey = nil
                    self.loupeHotKey = nil
                    self.pointerHotKey = nil
                    self.loupeZoomHotKey = nil
                } else {
                    _ = self.registerHotKey(Settings.shared.shortcut)
                    self.registerLoupeHotKey()
                    self.registerPointerHotKey()
                    self.updateLoupeUI()
                }
            }
            controller.toggleLaunchAtLogin = { [weak self] in self?.toggleLaunchAtLogin() }
            settingsWindow = controller
        }
        updateLoginItemState()
        settingsWindow?.show()
    }

    // MARK: Loupe

    private func registerLoupeHotKey() {
        let shortcut = Shortcut.loupe
        loupeHotKey = HotKey(id: 2, keyCode: shortcut.keyCode, modifiers: shortcut.modifiers) { [weak self] in
            self?.toggleLoupe()
        }
        if loupeHotKey == nil {
            NSLog("%@", "Brushtastic: could not register \(shortcut.label) (already in use?)")
        }
    }

    @objc private func toggleLoupe() {
        guard !capturing else { return }
        if loupe.isActive {
            setLoupe(false)
        } else if CGPreflightScreenCaptureAccess() {
            setLoupe(true)
        } else {
            requestScreenAccess { [weak self] in self?.toggleLoupe() }
        }
    }

    private func setLoupe(_ on: Bool) {
        if on { loupe.start() } else { loupe.stop() }
        updateLoupeUI()
    }

    private func updateLoupeUI() {
        let active = loupe.isActive
        panels.forEach { $0.overlayView.loupeActive = active }
        if !active {
            loupeZoomHotKey = nil
        } else if loupeZoomHotKey == nil {
            let shortcut = Shortcut.loupeZoom
            loupeZoomHotKey = HotKey(id: 3, keyCode: shortcut.keyCode, modifiers: shortcut.modifiers) {
                Settings.shared.selectNextLoupeZoom()
            }
            if loupeZoomHotKey == nil {
                NSLog("%@", "Brushtastic: could not register \(shortcut.label) (already in use?)")
            }
        }
    }

    private func loupeFailed(_ error: Error) {
        updateLoupeUI()
        // Ended by the user from the screen recording item in the menu bar, or by macOS (-3821).
        let code = (error as NSError).code
        if code == SCStreamError.Code.userStopped.rawValue || code == -3821 { return }
        NSLog("%@", "Brushtastic: loupe capture failed: \(error)")
        let alert = NSAlert()
        alert.messageText = L.loupeError
        // The overlay sits above the alert and captures the mouse while drawing.
        setDrawing(false)
        alert.informativeText = error.localizedDescription
        NSApp.activate(ignoringOtherApps: true)
        alert.runModal()
    }

    @objc private func nextLoupeZoom() {
        Settings.shared.selectNextLoupeZoom()
    }

    @objc private func loupeZoomChosen(_ sender: NSMenuItem) {
        Settings.shared.loupeZoom = sender.tag
    }

    @objc private func loupeSizeChosen(_ sender: NSMenuItem) {
        Settings.shared.loupeDiameter = CGFloat(sender.tag)
    }

    private func makeLoupeMenuItem() -> NSMenuItem {
        let item = makeItem(L.loupeOptions, symbol: "slider.horizontal.3", action: nil)
        for zoom in Settings.loupeZooms {
            let mi = NSMenuItem(title: "\(zoom)×", action: #selector(loupeZoomChosen(_:)), keyEquivalent: "")
            mi.target = self
            mi.tag = zoom
            loupeMenu.addItem(mi)
        }
        let next = NSMenuItem(title: L.nextZoom, action: #selector(nextLoupeZoom), keyEquivalent: Shortcut.loupeZoom.keyEquivalent)
        next.keyEquivalentModifierMask = Shortcut.loupeZoom.modifierFlags
        next.target = self
        loupeMenu.addItem(next)
        loupeMenu.addItem(.separator())
        for size in Settings.loupeSizes {
            let mi = NSMenuItem(title: size.name, action: #selector(loupeSizeChosen(_:)), keyEquivalent: "")
            mi.target = self
            mi.tag = Int(size.diameter)
            loupeMenu.addItem(mi)
        }
        item.submenu = loupeMenu
        return item
    }

    // MARK: Pointer

    private func registerPointerHotKey() {
        let shortcut = Shortcut.pointer
        pointerHotKey = HotKey(id: 4, keyCode: shortcut.keyCode, modifiers: shortcut.modifiers) { [weak self] in
            self?.togglePointer()
        }
        if pointerHotKey == nil {
            NSLog("%@", "Brushtastic: could not register \(shortcut.label) (already in use?)")
        }
    }

    @objc private func togglePointer() {
        guard !capturing else { return }
        setPointer(!pointer.isActive)
    }

    private func setPointer(_ on: Bool) {
        guard on != pointer.isActive else { return }
        if on {
            pointer.start()
            // The loupe selects the windows to leave out when its capture starts.
            loupe.restart()
        } else {
            pointer.stop()
        }
    }

    @objc private func pointerStyleChosen(_ sender: NSMenuItem) {
        if let style = Pointer.Style(rawValue: sender.tag) { Settings.shared.pointerStyle = style }
        setPointer(true)
    }

    @objc private func pointerSizeChosen(_ sender: NSMenuItem) {
        Settings.shared.pointerSizeIndex = sender.tag
    }

    private func makePointerMenuItem() -> NSMenuItem {
        let item = makeItem(L.pointerOptions, symbol: "cursorarrow.rays", action: nil)
        for style in Pointer.Style.allCases {
            let mi = NSMenuItem(title: style.name, action: #selector(pointerStyleChosen(_:)), keyEquivalent: "")
            mi.target = self
            mi.tag = style.rawValue
            pointerStyleMenu.addItem(mi)
        }
        pointerStyleMenu.addItem(.separator())
        for (i, size) in Settings.pointerSizes.enumerated() {
            let mi = NSMenuItem(title: size.name, action: #selector(pointerSizeChosen(_:)), keyEquivalent: "")
            mi.target = self
            mi.tag = i
            pointerStyleMenu.addItem(mi)
        }
        item.submenu = pointerStyleMenu
        return item
    }

    // MARK: Skjermer og Spaces

    @objc private func screensChanged() {
        rebuildPanels()
        loupe.restart()
        updateLoupeUI()
    }

    @objc private func spaceChanged() {
        panels.forEach { $0.pinToScreen(); $0.orderFrontRegardless() }
    }

    private func rebuildPanels() {
        // Skjermoppsettet endret seg midt i valg av utsnitt: avbryt skjermbildet.
        if capturing { finishScreenshot() }
        // The panel that receives the mouse-up is about to be closed.
        store.end()
        panels.forEach { $0.orderOut(nil); $0.close() }
        panels = NSScreen.screens.map { screen in
            let p = OverlayPanel(screen: screen, store: store, selection: selection)
            p.setDrawingMode(drawing)
            p.overlayView.loupeActive = loupe.isActive
            p.orderFrontRegardless()
            return p
        }
        if drawing { focusPanelUnderMouse() }
    }

    // MARK: Tegnemodus

    private func toggleDrawing() {
        // Ikke start tegning midt i et skjermbilde; overlayet ville fanget musa.
        guard !capturing else { return }
        setDrawing(!drawing)
    }

    @objc private func exitDrawing() {
        setDrawing(false)
    }

    @objc private func toggleFromMenu() {
        toggleDrawing()
    }

    private func setDrawing(_ on: Bool) {
        guard on != drawing else { return }
        drawing = on
        if !on, store.current != nil { store.end() }
        panels.forEach { $0.setDrawingMode(on) }
        if on {
            panels.forEach { $0.pinToScreen(); $0.orderFrontRegardless() }
            focusPanelUnderMouse()
        } else {
            panels.forEach { if $0.isKeyWindow { $0.resignKey() } }
        }
        updateStatusUI()
    }

    private func focusPanelUnderMouse() {
        let mouse = NSEvent.mouseLocation
        let target = panels.first { NSMouseInRect(mouse, $0.frame, false) } ?? panels.first
        // Ikke-aktiverende panel: blir key uten å stjele fokus fra appen i forgrunnen.
        target?.makeKey()
    }

    // MARK: Menylinje

    private func setupStatusItem() {
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)

        let menu = NSMenu()
        menu.delegate = self

        toggleItem = makeItem(L.startDrawing, symbol: "pencil.tip", action: #selector(toggleFromMenu))
        loupeItem = makeItem(L.showLoupe, symbol: "magnifyingglass", action: #selector(toggleLoupe))
        loupeItem.keyEquivalent = Shortcut.loupe.keyEquivalent
        loupeItem.keyEquivalentModifierMask = Shortcut.loupe.modifierFlags
        pointerItem = makeItem(L.showPointer, symbol: "cursorarrow.rays", action: #selector(togglePointer))
        pointerItem.keyEquivalent = Shortcut.pointer.keyEquivalent
        pointerItem.keyEquivalentModifierMask = Shortcut.pointer.modifierFlags
        menu.addItem(toggleItem)
        menu.addItem(loupeItem)
        menu.addItem(pointerItem)
        menu.addItem(makeItem(L.takeScreenshot, symbol: "camera.viewfinder", action: #selector(takeScreenshot)))

        menu.addItem(.separator())
        menu.addItem(makeItem(L.undoLast, symbol: "arrow.uturn.backward", action: #selector(undoLast)))
        menu.addItem(makeItem(L.clearAll, symbol: "eraser", action: #selector(clearAll)))

        menu.addItem(.separator())
        menu.addItem(makeDrawingOptionsItem())
        menu.addItem(makeLoupeMenuItem())
        menu.addItem(makePointerMenuItem())

        menu.addItem(.separator())
        let settings = makeItem(L.settings, symbol: "gearshape", action: #selector(showSettings))
        settings.keyEquivalent = ","
        menu.addItem(settings)
        let quit = makeItem(L.quit, symbol: "xmark.rectangle", action: #selector(NSApplication.terminate(_:)))
        quit.target = NSApp
        quit.keyEquivalent = "q"
        menu.addItem(quit)

        statusItem.menu = menu
        updateStatusUI()
        updateShortcutUI()
    }

    private func makeItem(_ title: String, symbol: String, action: Selector?) -> NSMenuItem {
        let item = NSMenuItem(title: title, action: action, keyEquivalent: "")
        item.target = self
        item.image = NSImage(systemSymbolName: symbol, accessibilityDescription: nil)
        return item
    }

    private func makeDrawingOptionsItem() -> NSMenuItem {
        let options = NSMenu()
        options.addItem(makeToolMenuItem())
        options.addItem(makeColorMenuItem())
        options.addItem(makeWidthMenuItem())
        options.addItem(makeTransparencyMenuItem())
        options.addItem(.separator())
        options.addItem(makeDelayItem())
        options.addItem(.separator())
        exitHintItem = NSMenuItem(title: "", action: nil, keyEquivalent: "")
        exitHintItem.isEnabled = false
        options.addItem(exitHintItem)
        let shiftHint = NSMenuItem(title: L.hintShift, action: nil, keyEquivalent: "")
        shiftHint.isEnabled = false
        options.addItem(shiftHint)

        let item = makeItem(L.drawingOptions, symbol: "paintpalette", action: nil)
        item.submenu = options
        return item
    }

    private func updateShortcutUI() {
        let shortcut = Settings.shared.shortcut
        toggleItem.keyEquivalent = shortcut.keyEquivalent
        toggleItem.keyEquivalentModifierMask = shortcut.modifierFlags
        exitHintItem.title = L.hintExit(shortcut.label)
    }

    private func makeDelayItem() -> NSMenuItem {
        let width: CGFloat = 240
        let container = NSView(frame: NSRect(x: 0, y: 0, width: width, height: 52))

        delayLabel = NSTextField(labelWithString: "")
        delayLabel.font = .menuFont(ofSize: 0)
        delayLabel.frame = NSRect(x: 20, y: 28, width: width - 40, height: 18)
        container.addSubview(delayLabel)

        delaySlider = NSSlider(value: Settings.shared.fadeDelaySliderValue,
                               minValue: Settings.sliderRange.lowerBound,
                               maxValue: Settings.sliderRange.upperBound,
                               target: self, action: #selector(delayChanged(_:)))
        delaySlider.isContinuous = true
        delaySlider.frame = NSRect(x: 18, y: 4, width: width - 36, height: 22)
        container.addSubview(delaySlider)

        let item = NSMenuItem()
        item.view = container
        updateDelayLabel()
        return item
    }

    @objc private func delayChanged(_ sender: NSSlider) {
        // Rund av til nærmeste 0,5 s.
        let rounded = (sender.doubleValue * 2).rounded() / 2
        let wasNever = Settings.shared.neverFades
        Settings.shared.fadeDelaySliderValue = rounded
        if wasNever != Settings.shared.neverFades {
            store.fadeModeChanged()
        } else {
            store.fadeDelayChanged()
        }
        updateDelayLabel()
    }

    private func updateDelayLabel() {
        if Settings.shared.neverFades {
            delayLabel.stringValue = L.fadeNever
            return
        }
        let f = NumberFormatter()
        f.locale = L.numberLocale
        f.minimumFractionDigits = 1
        f.maximumFractionDigits = 1
        let s = f.string(from: NSNumber(value: Settings.shared.fadeDelay)) ?? "\(Settings.shared.fadeDelay)"
        delayLabel.stringValue = L.fadeAfter(s)
    }

    private func makeToolMenuItem() -> NSMenuItem {
        let item = NSMenuItem(title: L.tool, action: nil, keyEquivalent: "")
        let sub = toolMenu
        for tool in Tool.allCases {
            let mi = NSMenuItem(title: tool.name, action: #selector(toolChosen(_:)), keyEquivalent: tool.key)
            mi.keyEquivalentModifierMask = []
            mi.target = self
            mi.tag = tool.rawValue
            sub.addItem(mi)
        }
        item.submenu = sub
        return item
    }

    @objc private func toolChosen(_ sender: NSMenuItem) {
        if let tool = Tool(rawValue: sender.tag) { Settings.shared.tool = tool }
    }

    private func makeColorMenuItem() -> NSMenuItem {
        let item = NSMenuItem(title: L.color, action: nil, keyEquivalent: "")
        let sub = colorMenu
        for (i, c) in Settings.colors.enumerated() {
            let mi = NSMenuItem(title: c.name, action: #selector(colorChosen(_:)), keyEquivalent: "")
            mi.target = self
            mi.tag = i
            mi.image = Self.swatch(c.color)
            sub.addItem(mi)
        }
        item.submenu = sub
        return item
    }

    private func makeWidthMenuItem() -> NSMenuItem {
        let item = NSMenuItem(title: L.lineWidth, action: nil, keyEquivalent: "")
        let sub = widthMenu
        for (i, w) in Settings.lineWidths.enumerated() {
            let mi = NSMenuItem(title: w.name, action: #selector(widthChosen(_:)), keyEquivalent: "")
            mi.target = self
            mi.tag = i
            sub.addItem(mi)
        }
        item.submenu = sub
        return item
    }

    private func makeTransparencyMenuItem() -> NSMenuItem {
        let item = NSMenuItem(title: L.transparency, action: nil, keyEquivalent: "")
        for value in Settings.transparencies {
            let mi = NSMenuItem(title: L.percent(value), action: #selector(transparencyChosen(_:)), keyEquivalent: "")
            mi.target = self
            mi.tag = value
            transparencyMenu.addItem(mi)
        }
        item.submenu = transparencyMenu
        return item
    }

    @objc private func transparencyChosen(_ sender: NSMenuItem) {
        Settings.shared.transparency = sender.tag
    }

    @objc private func colorChosen(_ sender: NSMenuItem) {
        Settings.shared.colorIndex = sender.tag
    }

    @objc private func widthChosen(_ sender: NSMenuItem) {
        Settings.shared.lineWidth = Settings.lineWidths[sender.tag].width
    }

    @objc private func clearAll() {
        store.clear()
    }

    @objc private func undoLast() {
        store.undo()
    }

    // MARK: Skjermbilde

    /// Lar brukeren dra ut et utsnitt av skjermen og legger bildet på utklippstavla.
    /// Strekene er med i bildet og står stille (uttoningen er på pause) mens utsnittet velges.
    @objc private func takeScreenshot() {
        guard !capturing else { return }
        guard CGPreflightScreenCaptureAccess() else {
            requestScreenAccess { [weak self] in self?.takeScreenshot() }
            return
        }
        capturing = true
        // The lens follows the mouse and would cover the area being selected.
        loupeBeforeCapture = loupe.isActive
        setLoupe(false)
        pointerBeforeCapture = pointer.isActive
        setPointer(false)
        drawingBeforeCapture = drawing
        store.pauseFading()
        // Tegnemodus av: tonet bakgrunn, ramme og verktøylinje skal ikke med i bildet.
        setDrawing(false)
        selection.reset()
        panels.forEach { $0.pinToScreen(); $0.setSelecting(true) }
        focusPanelUnderMouse()
    }

    /// Første gang viser macOS sin egen forespørsel; senere forklarer vi hva som må gjøres.
    private func requestScreenAccess(then action: () -> Void) {
        // The overlay sits above the prompts and captures the mouse while drawing.
        setDrawing(false)
        if !askedForScreenAccess {
            askedForScreenAccess = true
            if CGRequestScreenCaptureAccess() { action() }
            return
        }
        let alert = NSAlert()
        alert.messageText = L.screenAccessTitle
        alert.informativeText = L.screenAccessText
        alert.addButton(withTitle: L.openSystemSettings)
        alert.addButton(withTitle: L.cancel)
        NSApp.activate(ignoringOtherApps: true)
        if alert.runModal() == .alertFirstButtonReturn,
           let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_ScreenCapture") {
            // Adds the app to the list in System Settings if the entry was removed.
            _ = CGRequestScreenCaptureAccess()
            NSWorkspace.shared.open(url)
        }
    }

    private func capture(_ rect: CGRect, on screen: NSScreen) {
        // Fjern demping og ramme fra skjermen før bildet tas.
        panels.forEach { $0.setSelecting(false); $0.overlayView.display() }
        selection.reset()
        let id = captureID
        Task { @MainActor in
            // La vindusserveren rekke å vise skjermen uten utsnittsrammen.
            try? await Task.sleep(nanoseconds: 100_000_000)
            do {
                let image = try await Screenshotter.capture(rect, on: screen)
                let data = await Screenshotter.encode(image)
                guard self.captureID == id else { return }
                Screenshotter.copyToClipboard(data)
            } catch {
                guard self.captureID == id else { return }
                NSLog("%@", "Brushtastic: kunne ikke ta skjermbilde: \(error)")
                let alert = NSAlert()
                alert.messageText = L.screenshotError
                alert.informativeText = error.localizedDescription
                NSApp.activate(ignoringOtherApps: true)
                alert.runModal()
            }
            self.finishScreenshot()
        }
    }

    private func finishScreenshot() {
        guard capturing else { return }
        capturing = false
        captureID += 1
        panels.forEach { $0.setSelecting(false) }
        selection.reset()
        store.resumeFading()
        if drawingBeforeCapture { setDrawing(true) }
        if pointerBeforeCapture { setPointer(true) }
        if loupeBeforeCapture { setLoupe(true) }
    }

    // MARK: Start ved innlogging

    private func toggleLaunchAtLogin() {
        let service = SMAppService.mainApp
        do {
            if service.status == .enabled || service.status == .requiresApproval {
                try service.unregister()
            } else {
                try service.register()
            }
        } catch {
            NSLog("%@", "Brushtastic: kunne ikke endre innloggingsobjekt: \(error)")
            let alert = NSAlert()
            alert.messageText = L.launchAtLoginError
            alert.informativeText = error.localizedDescription
            NSApp.activate(ignoringOtherApps: true)
            alert.runModal()
        }
        // macOS kan kreve at brukeren godkjenner i Systeminnstillinger.
        if service.status == .requiresApproval {
            SMAppService.openSystemSettingsLoginItems()
        }
        updateLoginItemState()
    }

    private func updateLoginItemState() {
        switch SMAppService.mainApp.status {
        case .enabled: settingsWindow?.showLaunchAtLogin(.on, title: L.launchAtLogin)
        case .requiresApproval: settingsWindow?.showLaunchAtLogin(.mixed, title: L.launchAtLoginPending)
        default: settingsWindow?.showLaunchAtLogin(.off, title: L.launchAtLogin)
        }
    }

    func menuNeedsUpdate(_ menu: NSMenu) {
        loupeItem.state = loupe.isActive ? .on : .off
        pointerItem.state = pointer.isActive ? .on : .off
        pointerStyleMenu.items.forEach {
            if $0.action == #selector(pointerStyleChosen(_:)) {
                $0.state = $0.tag == Settings.shared.pointerStyle.rawValue ? .on : .off
            } else if $0.action == #selector(pointerSizeChosen(_:)) {
                $0.state = $0.tag == Settings.shared.pointerSizeIndex ? .on : .off
            }
        }
        loupeMenu.items.forEach {
            guard $0.tag != 0 else { return }
            $0.state = [Settings.shared.loupeZoom, Int(Settings.shared.loupeDiameter)].contains($0.tag) ? .on : .off
        }
        delaySlider.doubleValue = Settings.shared.fadeDelaySliderValue
        updateDelayLabel()
        toolMenu.items.forEach { $0.state = $0.tag == Settings.shared.tool.rawValue ? .on : .off }
        colorMenu.items.forEach { $0.state = $0.tag == Settings.shared.colorIndex ? .on : .off }
        transparencyMenu.items.forEach { $0.state = $0.tag == Settings.shared.transparency ? .on : .off }
        widthMenu.items.forEach {
            $0.state = Settings.lineWidths[$0.tag].width == Settings.shared.lineWidth ? .on : .off
        }
    }

    private func updateStatusUI() {
        toggleItem?.title = drawing ? L.stopDrawing : L.startDrawing
        statusItem.button?.image = StatusIcon.image(active: drawing)
    }

    private static func swatch(_ color: NSColor) -> NSImage {
        NSImage(size: NSSize(width: 12, height: 12), flipped: false) { rect in
            let path = NSBezierPath(ovalIn: rect.insetBy(dx: 0.5, dy: 0.5))
            color.setFill()
            path.fill()
            NSColor.separatorColor.setStroke()
            path.lineWidth = 1
            path.stroke()
            return true
        }
    }
}
