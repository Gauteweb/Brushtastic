import AppKit

/// Én strek eller figur, lagret i globale skjermkoordinater (Cocoa: origo nede til venstre
/// på hovedskjermen), slik at den kan krysse flere skjermer.
final class Stroke {
    let tool: Tool
    /// Frihånd: alle punktene. Figurer: [startpunkt, sluttpunkt].
    var points: [CGPoint] { didSet { resetCache() } }
    let color: NSColor
    let width: CGFloat
    /// Dekkevne valgt da streken ble startet (1 = helt dekkende).
    let opacity: CGFloat
    /// Shift holdt inne: sirkel/kvadrat med like sider, rett strek låst til 45°-vinkler.
    var constrained = false { didSet { if constrained != oldValue { resetCache() } } }
    /// Settes når musknappen slippes; uttoningen starter først etter dette.
    var finishedAt: CFTimeInterval?

    init(tool: Tool, start: CGPoint, color: NSColor, width: CGFloat, opacity: CGFloat) {
        self.tool = tool
        self.points = tool == .freehand ? [start] : [start, start]
        self.color = color
        self.width = width
        self.opacity = opacity
    }

    private var cachedPath: NSBezierPath?
    private var cachedBounds: CGRect?

    private func resetCache() {
        cachedPath = nil
        cachedBounds = nil
    }

    /// `bounds`, computed once per change.
    var drawnBounds: CGRect {
        if let cachedBounds { return cachedBounds }
        let b = bounds
        cachedBounds = b
        return b
    }

    /// The path in global coordinates, built once per change and used on every screen.
    func path(_ build: (Stroke) -> NSBezierPath) -> NSBezierPath {
        if let cachedPath { return cachedPath }
        let p = build(self)
        cachedPath = p
        return p
    }

    var bounds: CGRect {
        guard let first = points.first else { return .null }
        var minX = first.x, maxX = first.x, minY = first.y, maxY = first.y
        for p in points {
            minX = min(minX, p.x); maxX = max(maxX, p.x)
            minY = min(minY, p.y); maxY = max(maxY, p.y)
        }
        var r = CGRect(x: minX, y: minY, width: maxX - minX, height: maxY - minY)
        // The arrowhead extends past the end point.
        if tool == .arrow { r = r.insetBy(dx: -Self.arrowHeadLength(width: width), dy: -Self.arrowHeadLength(width: width)) }
        if constrained, tool != .freehand {
            // Låst figur kan gå litt utenfor punktene; ta med hele kvadratet rundt startpunktet.
            // Only these two get equal sides. A snapped line keeps its length, which can exceed both sides.
            let square = tool == .ellipse || tool == .rectangle
            let side = square ? max(r.width, r.height) : hypot(r.width, r.height)
            r = CGRect(x: first.x - side, y: first.y - side, width: side * 2, height: side * 2)
        }
        return r.insetBy(dx: -width, dy: -width)
    }

    static func arrowHeadLength(width: CGFloat) -> CGFloat { max(14, width * 3.5) }

    /// Er figuren så liten at den bare var et klikk? (Gjelder ikke frihånd, der et klikk gir en prikk.)
    var isNegligibleShape: Bool {
        guard tool != .freehand, points.count == 2 else { return false }
        return hypot(points[1].x - points[0].x, points[1].y - points[0].y) < 3
    }

    func alpha(at now: CFTimeInterval, delay: Double, duration: Double) -> CGFloat {
        guard let finishedAt else { return 1 }
        let elapsed = now - finishedAt - delay
        if elapsed <= 0 { return 1 }
        return CGFloat(max(0, 1 - elapsed / duration))
    }
}

/// Felles lager for alle streker. Driver animasjonen og varsler overlay-vinduene.
final class StrokeStore {
    private(set) var strokes: [Stroke] = []
    private(set) var current: Stroke?
    private var timer: Timer?
    /// Satt mens uttoningen er satt på pause (f.eks. mens et skjermbilde tas).
    private var pausedAt: CFTimeInterval?

    /// Tidspunktet uttoningen regnes fra. Står stille mens uttoningen er på pause.
    var now: CFTimeInterval { pausedAt ?? CACurrentMediaTime() }

    /// Kalles når noe må tegnes på nytt.
    var onChange: (() -> Void)?
    /// Called when only part of the screen must be redrawn (global coordinates).
    var onPartialChange: ((CGRect) -> Void)?

    func begin(at point: CGPoint, constrained: Bool) {
        // A mouse-up can be lost, for example when the screens change. Without this the old stroke never fades.
        end()
        let s = Stroke(tool: Settings.shared.tool, start: point,
                       color: Settings.shared.color, width: Settings.shared.lineWidth,
                       opacity: Settings.shared.opacity)
        s.constrained = constrained
        strokes.append(s)
        current = s
        onPartialChange?(s.drawnBounds)
    }

    func append(_ point: CGPoint, constrained: Bool) {
        guard let current else { return }
        let before = current.tool == .freehand ? nil : current.drawnBounds
        current.constrained = constrained
        if current.tool == .freehand {
            if let last = current.points.last, hypot(last.x - point.x, last.y - point.y) < 0.75 { return }
            current.points.append(point)
        } else {
            // Figurer: bare sluttpunktet følger musa.
            current.points[1] = point
        }
        if let before {
            onPartialChange?(before.union(current.drawnBounds))
        } else {
            // A new point changes the smoothed line only from the third last point.
            let tail = current.points.suffix(4)
            let rect = tail.reduce(CGRect.null) { $0.union(CGRect(origin: $1, size: .zero)) }
            onPartialChange?(rect.insetBy(dx: -current.width, dy: -current.width))
        }
    }

    func end() {
        guard let current else { return }
        self.current = nil
        if current.isNegligibleShape {
            strokes.removeAll { $0 === current }
        } else {
            current.finishedAt = now
            startTimerIfNeeded()
        }
        onPartialChange?(current.drawnBounds)
    }

    /// Removes the most recent stroke, including one that is still being drawn.
    func undo() {
        guard let last = strokes.popLast() else { return }
        if last === current { current = nil }
        if strokes.isEmpty { stopTimer() }
        onChange?()
    }

    func clear() {
        strokes.removeAll()
        current = nil
        stopTimer()
        onChange?()
    }

    /// Kalles når brukeren går mellom «fader aldri» og en vanlig forsinkelse.
    /// Ferdige streker får ny starttid, så de ikke forsvinner med en gang
    /// når «aldri» slås av, men fader etter valgt forsinkelse.
    func fadeModeChanged() {
        if Settings.shared.neverFades {
            stopTimer()
        } else {
            let now = self.now
            strokes.forEach { if $0.finishedAt != nil { $0.finishedAt = now } }
            startTimerIfNeeded()
        }
        onChange?()
    }

    /// The delay changed, so the timer that waits for the first stroke must be set again.
    func fadeDelayChanged() {
        stopTimer()
        startTimerIfNeeded()
        onChange?()
    }

    /// Fryser uttoningen: strekene blir stående akkurat som de er til `resumeFading()` kalles.
    func pauseFading() {
        guard pausedAt == nil else { return }
        pausedAt = CACurrentMediaTime()
        stopTimer()
    }

    /// Fortsetter uttoningen der den slapp; tiden på pause teller ikke med.
    func resumeFading() {
        guard let pausedAt else { return }
        let paused = CACurrentMediaTime() - pausedAt
        self.pausedAt = nil
        strokes.forEach { if let f = $0.finishedAt { $0.finishedAt = f + paused } }
        startTimerIfNeeded()
        onChange?()
    }

    private func startTimerIfNeeded() {
        // Ingen animasjon trengs når strekene aldri fader, eller mens uttoningen er på pause.
        guard timer == nil, pausedAt == nil, !Settings.shared.neverFades else { return }
        guard let first = strokes.compactMap(\.finishedAt).min() else { return }
        // One timer until the first stroke starts to fade, then 60 per second while fading.
        let wait = first + Settings.shared.fadeDelay - now
        let t = Timer(timeInterval: wait > 0 ? wait : 1.0 / 60.0, repeats: wait <= 0) { [weak self] _ in self?.tick() }
        // .common slik at animasjonen fortsetter mens menyen er åpen.
        RunLoop.main.add(t, forMode: .common)
        timer = t
    }

    private func stopTimer() {
        timer?.invalidate()
        timer = nil
    }

    private func tick() {
        if Settings.shared.neverFades || pausedAt != nil { stopTimer(); return }
        let now = self.now
        let delay = Settings.shared.fadeDelay
        let duration = Settings.fadeDuration
        let fading = strokes.filter { s in
            guard let f = s.finishedAt else { return false }
            return now - f >= delay
        }
        strokes.removeAll { $0.finishedAt != nil && $0.alpha(at: now, delay: delay, duration: duration) <= 0 }
        fading.forEach { onPartialChange?($0.drawnBounds) }

        let stillFading = fading.contains { $0.alpha(at: now, delay: delay, duration: duration) > 0 }
        let waited = timer?.timeInterval == 0
        if !stillFading || waited {
            stopTimer()
            startTimerIfNeeded()
        }
    }
}
