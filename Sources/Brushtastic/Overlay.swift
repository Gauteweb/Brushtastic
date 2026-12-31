import AppKit

/// Gjennomsiktig, kantløst panel som dekker én skjerm.
final class OverlayPanel: NSPanel {
    private let displayID: CGDirectDisplayID?

    init(screen: NSScreen, store: StrokeStore, selection: ScreenshotSelection) {
        displayID = screen.displayID
        super.init(contentRect: screen.frame,
                   styleMask: [.borderless, .nonactivatingPanel],
                   backing: .buffered,
                   defer: false)
        isOpaque = false
        backgroundColor = .clear
        hasShadow = false
        level = .screenSaver
        // Synlig på alle Spaces, også over fullskjermsapper, og ikke med i Exposé/Mission Control.
        collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle]
        isReleasedWhenClosed = false
        hidesOnDeactivate = false
        isMovable = false
        ignoresMouseEvents = true
        acceptsMouseMovedEvents = true

        let view = OverlayView(frame: CGRect(origin: .zero, size: screen.frame.size),
                               store: store, selection: selection)
        view.autoresizingMask = [.width, .height]
        contentView = view
        initialFirstResponder = view
        makeFirstResponder(view)
        setFrame(screen.frame, display: false)

        for name in [NSWindow.didMoveNotification, NSWindow.didResizeNotification, NSWindow.didChangeScreenNotification] {
            NotificationCenter.default.addObserver(self, selector: #selector(pinToScreen), name: name, object: self)
        }
    }

    /// The screen this panel covers, looked up by display ID because `NSWindow.screen`
    /// follows the window when something moves it.
    var targetScreen: NSScreen? {
        NSScreen.screens.first { $0.displayID == displayID }
    }

    /// Restores the full-screen frame. macOS has been seen moving the panel up by the height of
    /// the Dock, which pushed the toolbar behind the menu bar and the notch.
    @objc func pinToScreen() {
        guard let target = targetScreen?.frame, frame != target else { return }
        setFrame(target, display: true)
    }

    /// The panel covers the menu bar and the Dock on purpose, so AppKit must not move it.
    override func constrainFrameRect(_ frameRect: NSRect, to screen: NSScreen?) -> NSRect {
        frameRect
    }

    var overlayView: OverlayView { contentView as! OverlayView }

    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { false }

    override func becomeKey() {
        super.becomeKey()
        // Tastetrykk (1/2/3/5, Esc) skal alltid havne i visningen.
        if firstResponder !== overlayView { makeFirstResponder(overlayView) }
    }

    func setDrawingMode(_ on: Bool) {
        overlayView.drawingMode = on
        ignoresMouseEvents = !overlayView.interactive
    }

    /// Velg utsnitt til skjermbilde: overlayet fanger musa, men tegner ikke.
    func setSelecting(_ on: Bool) {
        overlayView.selecting = on
        ignoresMouseEvents = !overlayView.interactive
    }
}

final class OverlayView: NSView {
    private let store: StrokeStore
    private let selection: ScreenshotSelection
    var drawingMode = false { didSet { modeChanged() } }
    /// The loupe is showing; the toolbar marks its key as selected.
    var loupeActive = false { didSet { needsDisplay = true } }
    /// Brukeren velger utsnitt til skjermbilde.
    var selecting = false { didSet { modeChanged() } }

    /// Tar overlayet imot mus og taster?
    var interactive: Bool { drawingMode || selecting }

    private func modeChanged() {
        needsDisplay = true
        window?.invalidateCursorRects(for: self)
        if interactive { NSCursor.crosshair.set() } else { NSCursor.arrow.set() }
    }

    init(frame: CGRect, store: StrokeStore, selection: ScreenshotSelection) {
        self.store = store
        self.selection = selection
        super.init(frame: frame)
        wantsLayer = true
        NotificationCenter.default.addObserver(forName: .brushtasticToolChanged, object: nil,
                                               queue: .main) { [weak self] _ in
            self?.needsDisplay = true
        }
    }

    required init?(coder: NSCoder) { fatalError() }

    override var isFlipped: Bool { false }
    override var acceptsFirstResponder: Bool { true }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        trackingAreas.forEach(removeTrackingArea)
        addTrackingArea(NSTrackingArea(rect: .zero,
                                       options: [.activeAlways, .inVisibleRect, .cursorUpdate, .mouseMoved, .mouseEnteredAndExited],
                                       owner: self))
    }

    override func cursorUpdate(with event: NSEvent) {
        if interactive { NSCursor.crosshair.set() } else { super.cursorUpdate(with: event) }
    }

    override func mouseMoved(with event: NSEvent) {
        if interactive { NSCursor.crosshair.set() }
    }

    override func mouseEntered(with event: NSEvent) {
        if interactive {
            NSCursor.crosshair.set()
            // Gjør panelet under musa til key-vindu, så tastene treffer.
            window?.makeKey()
        }
    }

    // MARK: Tegning med mus

    /// Global musposisjon, så streken fortsetter riktig over andre skjermer.
    private var mousePoint: CGPoint { NSEvent.mouseLocation }

    private func isShift(_ event: NSEvent) -> Bool { event.modifierFlags.contains(.shift) }

    override func mouseDown(with event: NSEvent) {
        if selecting {
            window?.makeKey()
            selection.begin(at: mousePoint)
            return
        }
        guard drawingMode else { return }
        window?.makeKey()
        store.begin(at: mousePoint, constrained: isShift(event))
    }

    override func mouseDragged(with event: NSEvent) {
        if selecting { selection.update(to: mousePoint); return }
        guard drawingMode else { return }
        store.append(mousePoint, constrained: isShift(event))
    }

    override func mouseUp(with event: NSEvent) {
        if selecting { selection.finish(at: mousePoint); return }
        guard drawingMode else { return }
        store.append(mousePoint, constrained: isShift(event))
        store.end()
    }

    override func flagsChanged(with event: NSEvent) {
        // Shift trykket/sluppet midt i en figur: oppdater uten at musa må flyttes.
        if drawingMode, store.current != nil {
            store.append(mousePoint, constrained: isShift(event))
        }
    }

    override func rightMouseDown(with event: NSEvent) {
        // Høyreklikk visker alt, eller avbryter skjermbildet.
        if selecting { selection.cancel(); return }
        if drawingMode { store.clear() }
    }

    override func keyDown(with event: NSEvent) {
        if event.keyCode == 53 { // Esc
            if selecting { selection.cancel(); return }
            NotificationCenter.default.post(name: .brushtasticExitDrawing, object: nil)
            return
        }
        if drawingMode,
           event.modifierFlags.intersection([.command, .control, .option]).isEmpty,
           let chars = event.charactersIgnoringModifiers?.lowercased() {
            if let tool = Tool(key: chars) {
                if store.current != nil { store.end() }
                Settings.shared.tool = tool
                return
            }
            if chars == Tool.screenshotKey {
                if store.current != nil { store.end() }
                NotificationCenter.default.post(name: .brushtasticTakeScreenshot, object: nil)
                return
            }
            switch chars {
            case Tool.colorKey: Settings.shared.selectNextColor(); return
            case Tool.widthKey: Settings.shared.selectNextLineWidth(); return
            case Tool.undoKey: store.undo(); return
            case Tool.loupeKey: NotificationCenter.default.post(name: .brushtasticToggleLoupe, object: nil); return
            default: break
            }
        }
        super.keyDown(with: event)
    }

    /// ⌘Z removes the last stroke, like the plain Z key.
    override func performKeyEquivalent(with event: NSEvent) -> Bool {
        if drawingMode,
           event.modifierFlags.intersection([.command, .control, .option, .shift]) == .command,
           event.charactersIgnoringModifiers?.lowercased() == Tool.undoKey {
            store.undo()
            return true
        }
        return super.performKeyEquivalent(with: event)
    }

    // MARK: Rendering

    override func draw(_ dirtyRect: NSRect) {
        guard let window else { return }
        let dirtyRect = dirtyRect.intersection(bounds)
        // The tint is translucent and must not be added again outside the part being redrawn.
        dirtyRect.clip()
        NSColor.clear.set()
        dirtyRect.fill(using: .copy)

        if drawingMode {
            // Svak indikasjon på at tegnemodus er på.
            NSColor.black.withAlphaComponent(0.04).setFill()
            bounds.fill()
            NSColor.controlAccentColor.withAlphaComponent(0.6).setStroke()
            let border = NSBezierPath(rect: bounds.insetBy(dx: 1.5, dy: 1.5))
            border.lineWidth = 3
            border.stroke()
        }

        if selecting { drawSelection(in: window.frame) }

        let origin = window.frame.origin
        let now = store.now
        let delay = Settings.shared.fadeDelay
        let duration = Settings.fadeDuration
        let dirtyScreenRect = dirtyRect.offsetBy(dx: origin.x, dy: origin.y)

        // The paths are in global coordinates.
        NSGraphicsContext.saveGraphicsState()
        let toLocal = NSAffineTransform()
        toLocal.translateX(by: -origin.x, yBy: -origin.y)
        toLocal.concat()

        for stroke in store.strokes {
            guard stroke.drawnBounds.intersects(dirtyScreenRect) else { continue }
            let alpha = stroke.alpha(at: now, delay: delay, duration: duration)
            guard alpha > 0 else { continue }

            let path = stroke.path {
                let path = Self.path(for: $0.tool, points: $0.points, constrained: $0.constrained)
                if $0.tool == .arrow { Self.appendArrowHead(to: path, length: Stroke.arrowHeadLength(width: $0.width)) }
                return path
            }
            path.lineWidth = stroke.width
            path.lineCapStyle = .round
            path.lineJoinStyle = .round
            // Uttoning ganget med valgt gjennomsiktighet. Hele streken tegnes i én operasjon,
            // så der den krysser seg selv blir den ikke mørkere.
            stroke.color.withAlphaComponent(alpha * stroke.opacity).setStroke()
            path.stroke()
        }

        NSGraphicsContext.restoreGraphicsState()

        if drawingMode, dirtyRect.maxY > bounds.maxY - Self.toolBarZone { drawToolBar() }
    }

    /// Height at the top of the screen that includes the toolbar, also below a notch.
    private static let toolBarZone: CGFloat = 160

    /// Redraws `rect` (global coordinates) if this screen shows any of it.
    func redraw(_ rect: CGRect) {
        guard let window else { return }
        let local = rect.offsetBy(dx: -window.frame.minX, dy: -window.frame.minY).insetBy(dx: -2, dy: -2).integral
        if local.intersects(bounds) { setNeedsDisplay(local.intersection(bounds)) }
    }

    // MARK: Utsnitt til skjermbilde

    /// Demper skjermen utenfor utsnittet og tegner en ramme rundt det.
    private func drawSelection(in screenRect: CGRect) {
        NSColor.black.withAlphaComponent(0.25).setFill()
        bounds.fill()
        guard let rect = selection.rect, rect.intersects(screenRect) else { return }
        let local = rect.offsetBy(dx: -screenRect.minX, dy: -screenRect.minY)
        NSColor.clear.setFill()
        local.fill(using: .copy)
        NSColor.white.setStroke()
        let border = NSBezierPath(rect: local.insetBy(dx: -0.5, dy: -0.5))
        border.lineWidth = 1
        border.stroke()

        // Størrelsen i punkter, under utsnittet (eller inni hvis det ikke er plass).
        let text = NSAttributedString(string: "\(Int(rect.width)) × \(Int(rect.height))", attributes: [
            .font: NSFont.monospacedDigitSystemFont(ofSize: 11, weight: .medium),
            .foregroundColor: NSColor.white,
        ])
        let size = text.size()
        var label = CGRect(x: local.minX, y: local.minY - size.height - 10,
                           width: size.width + 12, height: size.height + 4)
        if label.minY < bounds.minY { label.origin.y = local.minY + 4; label.origin.x += 4 }
        NSColor.black.withAlphaComponent(0.7).setFill()
        NSBezierPath(roundedRect: label, xRadius: 4, yRadius: 4).fill()
        text.draw(at: CGPoint(x: label.minX + 6, y: label.minY + 2))
    }

    // MARK: Verktøylinje

    /// Liten pille øverst på skjermen som viser verktøyene og hvilket som er valgt.
    private func drawToolBar() {
        let current = Settings.shared.tool
        let font = NSFont.systemFont(ofSize: 13, weight: .medium)
        let keyFont = NSFont.monospacedDigitSystemFont(ofSize: 12, weight: .semibold)

        struct Segment {
            let key: NSAttributedString; let label: NSAttributedString; let selected: Bool
            let swatch: NSColor?; let width: CGFloat
        }
        let swatchWidth: CGFloat = 16
        // Verktøyene, pluss skjermbilde på tast 5 (en handling, aldri «valgt»).
        // After them: the current color and line width, undo and the loupe, each with its key.
        let entries: [(key: String, name: String, selected: Bool, swatch: NSColor?)] =
            Tool.allCases.map { (key: $0.key, name: $0.name, selected: $0 == current, swatch: nil) }
            + [(key: Tool.screenshotKey, name: L.toolScreenshot, selected: false, swatch: nil)]
            + [(key: Tool.colorKey, name: Settings.shared.colorName, selected: false, swatch: Settings.shared.color),
               (key: Tool.widthKey, name: Settings.shared.lineWidthName, selected: false, swatch: nil),
               (key: Tool.undoKey, name: L.toolUndo, selected: false, swatch: nil),
               (key: Tool.loupeKey, name: L.loupe, selected: loupeActive, swatch: nil)]
        let segments: [Segment] = entries.sorted { $0.key < $1.key }.map { entry in
            let color: NSColor = entry.selected ? .white : NSColor.white.withAlphaComponent(0.75)
            let key = NSAttributedString(string: entry.key.uppercased(), attributes: [.font: keyFont, .foregroundColor: color])
            let label = NSAttributedString(string: entry.name, attributes: [.font: font, .foregroundColor: color])
            return Segment(key: key, label: label, selected: entry.selected, swatch: entry.swatch,
                           width: 10 + 18 + 6 + (entry.swatch == nil ? 0 : swatchWidth) + ceil(label.size().width) + 12)
        }

        let height: CGFloat = 32
        let padding: CGFloat = 4
        let totalWidth = segments.reduce(0) { $0 + $1.width } + padding * 2

        // Plasser under menylinjen (og en eventuell notch).
        // Measured from the screen, not from the view, so the bar stays below the notch
        // even if the panel is not aligned with the screen.
        guard let window else { return }
        let screen = (window as? OverlayPanel)?.targetScreen ?? window.screen
        let screenFrame = screen?.frame ?? window.frame
        var topInset: CGFloat = 24
        if let screen {
            topInset = max(topInset, screen.frame.maxY - screen.visibleFrame.maxY, screen.safeAreaInsets.top)
        }
        let bar = CGRect(x: screenFrame.midX - window.frame.minX - totalWidth / 2,
                         y: screenFrame.maxY - window.frame.minY - topInset - 12 - height,
                         width: totalWidth, height: height)

        NSColor.black.withAlphaComponent(0.72).setFill()
        NSBezierPath(roundedRect: bar, xRadius: height / 2, yRadius: height / 2).fill()

        var x = bar.minX + padding
        for seg in segments {
            let segRect = CGRect(x: x, y: bar.minY + padding, width: seg.width, height: height - padding * 2)
            if seg.selected {
                NSColor.controlAccentColor.setFill()
                let r = (height - padding * 2) / 2
                NSBezierPath(roundedRect: segRect, xRadius: r, yRadius: r).fill()
            }
            // Tasten i en liten boks
            let keyBox = CGRect(x: segRect.minX + 10, y: segRect.midY - 9, width: 18, height: 18)
            NSColor.white.withAlphaComponent(seg.selected ? 0.3 : 0.18).setFill()
            NSBezierPath(roundedRect: keyBox, xRadius: 4, yRadius: 4).fill()
            let ks = seg.key.size()
            seg.key.draw(at: CGPoint(x: keyBox.midX - ks.width / 2, y: keyBox.midY - ks.height / 2))

            var labelX = keyBox.maxX + 6
            if let swatch = seg.swatch {
                let dot = NSBezierPath(ovalIn: CGRect(x: labelX, y: segRect.midY - 5.5, width: 11, height: 11))
                swatch.setFill()
                dot.fill()
                NSColor.white.withAlphaComponent(0.6).setStroke()
                dot.lineWidth = 1
                dot.stroke()
                labelX += swatchWidth
            }
            let ls = seg.label.size()
            seg.label.draw(at: CGPoint(x: labelX, y: segRect.midY - ls.height / 2))
            x += seg.width
        }
    }

    // MARK: Geometri

    static func path(for tool: Tool, points: [CGPoint], constrained: Bool) -> NSBezierPath {
        switch tool {
        case .freehand:
            return smoothPath(points)
        case .ellipse, .rectangle:
            guard points.count == 2 else { return NSBezierPath() }
            let rect = shapeRect(from: points[0], to: points[1], square: constrained)
            return tool == .ellipse ? NSBezierPath(ovalIn: rect) : NSBezierPath(rect: rect)
        case .line, .arrow:
            guard points.count == 2 else { return NSBezierPath() }
            let end = constrained ? snapped45(from: points[0], to: points[1]) : points[1]
            let path = NSBezierPath()
            path.move(to: points[0])
            path.line(to: end)
            return path
        }
    }

    /// Adds the two head strokes at the end of a line path. They are part of the same path,
    /// so a translucent arrow is stroked in one operation like every other shape.
    private static func appendArrowHead(to path: NSBezierPath, length: CGFloat) {
        guard path.elementCount == 2 else { return }
        var points = [NSPoint](repeating: .zero, count: 3)
        path.element(at: 0, associatedPoints: &points)
        let start = points[0]
        path.element(at: 1, associatedPoints: &points)
        let end = points[0]
        guard hypot(end.x - start.x, end.y - start.y) > 0 else { return }
        let angle = atan2(end.y - start.y, end.x - start.x)
        for side in [-1.0, 1.0] {
            let a = angle + .pi + side * .pi / 7
            path.move(to: CGPoint(x: end.x + cos(a) * length, y: end.y + sin(a) * length))
            path.line(to: end)
        }
    }

    /// Rektangel mellom to hjørner; med `square` blir sidene like lange (sirkel/kvadrat).
    private static func shapeRect(from a: CGPoint, to b: CGPoint, square: Bool) -> CGRect {
        var dx = b.x - a.x, dy = b.y - a.y
        if square {
            let side = max(abs(dx), abs(dy))
            dx = dx < 0 ? -side : side
            dy = dy < 0 ? -side : side
        }
        return CGRect(x: min(a.x, a.x + dx), y: min(a.y, a.y + dy), width: abs(dx), height: abs(dy))
    }

    /// Lås vinkelen til nærmeste 45°.
    private static func snapped45(from a: CGPoint, to b: CGPoint) -> CGPoint {
        let dx = b.x - a.x, dy = b.y - a.y
        let length = hypot(dx, dy)
        let step = CGFloat.pi / 4
        let angle = (atan2(dy, dx) / step).rounded() * step
        return CGPoint(x: a.x + cos(angle) * length, y: a.y + sin(angle) * length)
    }

    /// Glatter streken med kvadratiske kurver gjennom midtpunktene.
    private static func smoothPath(_ pts: [CGPoint]) -> NSBezierPath {
        let path = NSBezierPath()
        guard let first = pts.first else { return path }
        path.move(to: first)
        if pts.count == 1 {
            path.line(to: first) // prikk (round cap gir en sirkel)
            return path
        }
        if pts.count == 2 {
            path.line(to: pts[1])
            return path
        }
        for i in 1..<(pts.count - 1) {
            let mid = CGPoint(x: (pts[i].x + pts[i + 1].x) / 2, y: (pts[i].y + pts[i + 1].y) / 2)
            // NSBezierPath har ikke quadCurve før macOS 14; konverter til kubisk.
            let p0 = path.currentPoint
            let c = pts[i]
            let c1 = CGPoint(x: p0.x + 2.0 / 3.0 * (c.x - p0.x), y: p0.y + 2.0 / 3.0 * (c.y - p0.y))
            let c2 = CGPoint(x: mid.x + 2.0 / 3.0 * (c.x - mid.x), y: mid.y + 2.0 / 3.0 * (c.y - mid.y))
            path.curve(to: mid, controlPoint1: c1, controlPoint2: c2)
        }
        path.line(to: pts[pts.count - 1])
        return path
    }
}

extension NSScreen {
    var displayID: CGDirectDisplayID? {
        deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? CGDirectDisplayID
    }
}

extension Notification.Name {
    static let brushtasticExitDrawing = Notification.Name("BrushtasticExitDrawing")
}
