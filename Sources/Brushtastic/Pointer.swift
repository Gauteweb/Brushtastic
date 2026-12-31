import AppKit

/// Makes the mouse easier to follow for an audience: a laser dot with a trail, or a halo around the
/// pointer. Clicks show an expanding ring. The panel is click-through and needs no permissions.
final class Pointer: NSObject {
    enum Style: Int, CaseIterable {
        case laser = 1
        case halo = 2

        var name: String {
            switch self {
            case .laser: return L.pointerLaser
            case .halo: return L.pointerHalo
            }
        }
    }

    private(set) var isActive = false

    private let effect = PointerView()
    /// Above the loupe, so the effect keeps its size there. The loupe leaves this panel out of its capture.
    private lazy var panel = FollowerPanel(content: effect, levelOffset: 2)
    private var displayLink: CADisplayLink?
    private var clickMonitors: [Any] = []

    func start() {
        guard !isActive, let screen = NSScreen.underMouse else { return }
        isActive = true
        panel.setFrame(screen.frame, display: true)
        panel.orderFrontRegardless()
        let link = effect.displayLink(target: self, selector: #selector(tick))
        link.add(to: .main, forMode: .common)
        displayLink = link

        // The global monitor covers other apps, the local one Brushtastic's own overlay.
        let clicks: NSEvent.EventTypeMask = [.leftMouseDown, .rightMouseDown]
        if let global = NSEvent.addGlobalMonitorForEvents(matching: clicks, handler: { [weak self] _ in self?.clicked() }) {
            clickMonitors.append(global)
        }
        if let local = NSEvent.addLocalMonitorForEvents(matching: clicks, handler: { [weak self] event in
            self?.clicked()
            return event
        }) {
            clickMonitors.append(local)
        }
    }

    func stop() {
        guard isActive else { return }
        isActive = false
        displayLink?.invalidate()
        displayLink = nil
        clickMonitors.forEach(NSEvent.removeMonitor)
        clickMonitors = []
        effect.clear()
        panel.orderOut(nil)
    }

    private var mouse: CGPoint {
        let mouse = NSEvent.mouseLocation
        return CGPoint(x: mouse.x - panel.frame.minX, y: mouse.y - panel.frame.minY)
    }

    @objc private func tick() {
        guard let screen = NSScreen.underMouse else { return }
        if panel.frame != screen.frame {
            effect.clear()
            panel.setFrame(screen.frame, display: true)
        }
        effect.update(at: mouse, time: CACurrentMediaTime(), style: Settings.shared.pointerStyle,
                      size: Settings.shared.pointerSize, color: Settings.shared.color)
    }

    private func clicked() {
        effect.showClick(at: mouse, size: Settings.shared.pointerSize, color: Settings.shared.color)
    }
}

final class PointerView: NSView {
    private static let trailDuration: CFTimeInterval = 0.35

    private let halo = CALayer()
    private let trail = CAShapeLayer()
    private let dot = CALayer()
    private let core = CALayer()
    private var points: [(position: CGPoint, time: CFTimeInterval)] = []
    private var drawn: (position: CGPoint, style: Pointer.Style, dot: CGFloat, color: NSColor)?

    init() {
        super.init(frame: .zero)
        layer = CALayer()
        wantsLayer = true
        for glowing in [trail, dot] {
            glowing.shadowOpacity = 0.9
            glowing.shadowOffset = .zero
        }
        halo.borderWidth = 2
        core.backgroundColor = NSColor.white.withAlphaComponent(0.85).cgColor
        dot.addSublayer(core)
        [halo, trail, dot].forEach { layer?.addSublayer($0) }
    }

    required init?(coder: NSCoder) { fatalError() }

    func update(at position: CGPoint, time: CFTimeInterval, style: Pointer.Style, size: PointerSize, color: NSColor) {
        points.removeAll { time - $0.time > Self.trailDuration }
        let new = (position: position, style: style, dot: size.dot, color: color)
        let hadTrail = trail.path?.isEmpty == false
        if let drawn {
            if points.isEmpty, !hadTrail, drawn == new { return }
            if drawn.position != position {
                // The trail starts where the pointer was resting.
                if points.isEmpty { points.append((drawn.position, time)) }
                points.append((position, time))
            }
        }
        drawn = new

        CATransaction.begin()
        CATransaction.setDisableActions(true)
        halo.isHidden = style != .halo
        dot.isHidden = style != .laser
        trail.isHidden = style != .laser
        switch style {
        case .halo:
            place(halo, at: position, diameter: size.halo)
            halo.backgroundColor = color.withAlphaComponent(0.3).cgColor
            halo.borderColor = color.withAlphaComponent(0.8).cgColor
        case .laser:
            place(dot, at: position, diameter: size.dot)
            place(core, at: CGPoint(x: size.dot / 2, y: size.dot / 2), diameter: size.dot * 0.4)
            dot.backgroundColor = color.cgColor
            trail.fillColor = color.withAlphaComponent(0.7).cgColor
            trail.path = trailPath(width: size.dot * 0.8, time: time)
            for glowing in [trail, dot] {
                glowing.shadowColor = color.cgColor
                glowing.shadowRadius = size.dot * 0.5
            }
        }
        CATransaction.commit()
    }

    func showClick(at position: CGPoint, size: PointerSize, color: NSColor) {
        let duration = 0.45
        let ring = CAShapeLayer()
        let diameter = size.halo * 1.5
        ring.bounds = CGRect(x: 0, y: 0, width: diameter, height: diameter)
        ring.path = CGPath(ellipseIn: ring.bounds, transform: nil)
        ring.fillColor = nil
        ring.strokeColor = color.cgColor
        ring.lineWidth = 4
        ring.position = position
        ring.opacity = 0

        let scale = CABasicAnimation(keyPath: "transform.scale")
        scale.fromValue = 0.2
        scale.toValue = 1
        let fade = CABasicAnimation(keyPath: "opacity")
        fade.fromValue = 1
        fade.toValue = 0
        let group = CAAnimationGroup()
        group.animations = [scale, fade]
        group.duration = duration
        group.timingFunction = CAMediaTimingFunction(name: .easeOut)

        CATransaction.begin()
        CATransaction.setCompletionBlock { ring.removeFromSuperlayer() }
        layer?.addSublayer(ring)
        ring.add(group, forKey: "click")
        CATransaction.commit()
    }

    func clear() {
        points = []
        drawn = nil
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        trail.path = nil
        [halo, trail, dot].forEach { $0.isHidden = true }
        CATransaction.commit()
    }

    private func place(_ layer: CALayer, at position: CGPoint, diameter: CGFloat) {
        layer.bounds = CGRect(x: 0, y: 0, width: diameter, height: diameter)
        layer.position = position
        layer.cornerRadius = diameter / 2
    }

    /// One outline that narrows with age. Every part has the same winding direction, so overlapping
    /// parts are filled once and a translucent trail has an even color.
    private func trailPath(width: CGFloat, time: CFTimeInterval) -> CGPath {
        let path = CGMutablePath()
        func radius(_ t: CFTimeInterval) -> CGFloat { width / 2 * CGFloat(max(0, 1 - (time - t) / Self.trailDuration)) }
        for (a, b) in zip(points, points.dropFirst()) {
            let (p, q) = (a.position, b.position)
            let length = hypot(q.x - p.x, q.y - p.y)
            guard length > 0 else { continue }
            let normal = CGVector(dx: -(q.y - p.y) / length, dy: (q.x - p.x) / length)
            let (r, s) = (radius(a.time), radius(b.time))
            path.move(to: CGPoint(x: p.x - normal.dx * r, y: p.y - normal.dy * r))
            path.addLine(to: CGPoint(x: q.x - normal.dx * s, y: q.y - normal.dy * s))
            path.addLine(to: CGPoint(x: q.x + normal.dx * s, y: q.y + normal.dy * s))
            path.addLine(to: CGPoint(x: p.x + normal.dx * r, y: p.y + normal.dy * r))
            path.closeSubpath()
            path.move(to: CGPoint(x: q.x + s, y: q.y))
            path.addArc(center: q, radius: s, startAngle: 0, endAngle: 2 * .pi, clockwise: false)
            path.closeSubpath()
        }
        return path
    }
}
