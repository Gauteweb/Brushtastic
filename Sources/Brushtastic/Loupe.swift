import AppKit
import ScreenCaptureKit

/// Round magnifier that follows the mouse. It is click-through, so the app underneath stays usable.
/// The whole display is streamed with ScreenCaptureKit and only the layers move with the mouse,
/// so the lens follows the pointer without waiting for a new frame.
final class Loupe: NSObject, SCStreamOutput, SCStreamDelegate {
    private(set) var isActive = false
    /// Called when the capture fails or macOS ends it. The loupe is already closed at that point.
    var onFailure: ((Error) -> Void)?

    private let lensView = LensView()
    private lazy var panel = FollowerPanel(content: lensView, levelOffset: 1)
    private var screen: NSScreen?
    private var stream: SCStream?
    private var displayLink: CADisplayLink?
    /// Keeps the frame on display out of the stream's buffer pool.
    private var pixelBuffer: CVPixelBuffer?
    /// Incremented on every start and stop, so an outdated asynchronous start can be discarded.
    private var generation = 0
    /// Set while a failed capture is being restarted, until the next frame arrives.
    private var retrying = false

    func start() {
        guard !isActive, let screen = NSScreen.underMouse else { return }
        isActive = true
        attach(to: screen)
    }

    func stop() {
        guard isActive else { return }
        isActive = false
        retrying = false
        detach()
        panel.orderOut(nil)
    }

    /// Starts over after a change in the display configuration.
    func restart() {
        guard isActive else { return }
        stop()
        start()
    }

    private func attach(to screen: NSScreen) {
        detach()
        self.screen = screen
        lensView.isHidden = true
        panel.setFrame(screen.frame, display: true)
        panel.orderFrontRegardless()

        let link = lensView.displayLink(target: self, selector: #selector(tick))
        link.add(to: .main, forMode: .common)
        displayLink = link

        let expected = generation
        Task { @MainActor in
            do {
                let stream = try await self.makeStream(for: screen)
                guard self.generation == expected else { return }
                self.stream = stream
                try await stream.startCapture()
                if self.generation != expected { try? await stream.stopCapture() }
            } catch {
                guard self.generation == expected else { return }
                self.fail(error)
            }
        }
    }

    private func detach() {
        generation += 1
        displayLink?.invalidate()
        displayLink = nil
        if let stream { Task { try? await stream.stopCapture() } }
        stream = nil
        pixelBuffer = nil
        lensView.clear()
    }

    /// Display sleep, lock and unplugging can end the capture, so other errors get one restart.
    private func fail(_ error: Error) {
        let code = (error as NSError).domain == SCStreamErrorDomain ? (error as NSError).code : 0
        let final = [SCStreamError.Code.userDeclined.rawValue, SCStreamError.Code.userStopped.rawValue].contains(code)
        guard !final, !retrying else {
            stop()
            onFailure?(error)
            return
        }
        retrying = true
        detach()
        scheduleRetry()
    }

    private func scheduleRetry() {
        let expected = generation
        DispatchQueue.main.asyncAfter(deadline: .now() + 1) { [weak self] in
            guard let self, self.isActive, self.generation == expected else { return }
            guard let screen = NSScreen.underMouse, let id = screen.displayID, CGDisplayIsAsleep(id) == 0 else {
                self.scheduleRetry()
                return
            }
            self.attach(to: screen)
        }
    }

    @objc private func tick() {
        guard let target = NSScreen.underMouse, let screen else { return }
        if target.displayID != screen.displayID {
            attach(to: target)
            return
        }
        if panel.frame != target.frame { panel.setFrame(target.frame, display: true) }
        let mouse = NSEvent.mouseLocation
        lensView.update(center: CGPoint(x: mouse.x - target.frame.minX, y: mouse.y - target.frame.minY),
                        diameter: Settings.shared.loupeDiameter,
                        zoom: CGFloat(Settings.shared.loupeZoom))
    }

    // MARK: Capture

    @MainActor
    private func makeStream(for screen: NSScreen) async throws -> SCStream {
        let (display, windows) = try await shareableContent(for: screen)
        // Only this filter leaves the lens and the pointer effect out. Screen sharing and recording in other apps include it.
        let filter = SCContentFilter(display: display, excludingWindows: windows)
        let config = SCStreamConfiguration()
        let scale = CGFloat(filter.pointPixelScale)
        config.width = Int((screen.frame.width * scale).rounded())
        config.height = Int((screen.frame.height * scale).rounded())
        config.captureResolution = .best
        config.minimumFrameInterval = CMTime(value: 1, timescale: 60)
        // The default is 8 full-size frames. One is on display, so two are left for the stream.
        config.queueDepth = 3
        // The real pointer is drawn above the lens.
        config.showsCursor = false
        let stream = SCStream(filter: filter, configuration: config, delegate: self)
        try stream.addStreamOutput(self, type: .screen, sampleHandlerQueue: .main)
        return stream
    }

    /// The display and the windows to leave out: the lens and the pointer effect. A window that was just ordered front can be missing
    /// from the list for a moment. Capturing without excluding it would show the lens inside itself.
    @MainActor
    private func shareableContent(for screen: NSScreen) async throws -> (SCDisplay, [SCWindow]) {
        let followers = Set(NSApp.windows.filter { $0 is FollowerPanel && $0.isVisible }.map { CGWindowID($0.windowNumber) })
        for _ in 0..<10 {
            let content = try await SCShareableContent.excludingDesktopWindows(false, onScreenWindowsOnly: false)
            let windows = content.windows.filter { followers.contains($0.windowID) }
            if let display = content.displays.first(where: { $0.displayID == screen.displayID }),
               windows.count == followers.count {
                return (display, windows)
            }
            try await Task.sleep(nanoseconds: 50_000_000)
        }
        throw Screenshotter.Failure(errorDescription: "Display not available for capture")
    }

    func stream(_ stream: SCStream, didOutputSampleBuffer sampleBuffer: CMSampleBuffer, of type: SCStreamOutputType) {
        // Idle and blank frames have no image; the previous one stays on display.
        guard stream === self.stream, let buffer = sampleBuffer.imageBuffer,
              let surface = CVPixelBufferGetIOSurface(buffer)?.takeUnretainedValue() else { return }
        lensView.show(surface)
        retrying = false
        pixelBuffer = buffer
    }

    func stream(_ stream: SCStream, didStopWithError error: Error) {
        DispatchQueue.main.async {
            guard stream === self.stream else { return }
            self.fail(error)
        }
    }
}

extension NSScreen {
    static var underMouse: NSScreen? {
        let mouse = NSEvent.mouseLocation
        return screens.first { NSMouseInRect(mouse, $0.frame, false) } ?? main
    }
}

/// Transparent, click-through panel above the drawing overlay. Covers one screen.
final class FollowerPanel: NSPanel {
    init(content: NSView, levelOffset: Int) {
        super.init(contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel],
                   backing: .buffered, defer: false)
        isOpaque = false
        backgroundColor = .clear
        hasShadow = false
        level = NSWindow.Level(rawValue: NSWindow.Level.screenSaver.rawValue + levelOffset)
        collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle]
        isReleasedWhenClosed = false
        hidesOnDeactivate = false
        isMovable = false
        ignoresMouseEvents = true
        let container = NSView()
        contentView = container
        content.frame = container.bounds
        content.autoresizingMask = [.width, .height]
        container.addSubview(content)
    }

    override var canBecomeKey: Bool { false }
    override var canBecomeMain: Bool { false }

    override func constrainFrameRect(_ frameRect: NSRect, to screen: NSScreen?) -> NSRect {
        frameRect
    }
}

private final class LensView: NSView {
    private let lens = CALayer()
    private let clip = CALayer()
    private let content = CALayer()
    private let ring = CALayer()
    private var placement: (bounds: CGRect, center: CGPoint, diameter: CGFloat, zoom: CGFloat)?

    init() {
        super.init(frame: .zero)
        layer = CALayer()
        wantsLayer = true
        clip.masksToBounds = true
        clip.backgroundColor = NSColor.black.cgColor
        content.contentsGravity = .resize
        ring.borderWidth = 3
        ring.borderColor = NSColor.white.cgColor
        lens.shadowOpacity = 0.5
        lens.shadowRadius = 12
        lens.shadowOffset = CGSize(width: 0, height: -4)
        clip.addSublayer(content)
        lens.addSublayer(clip)
        lens.addSublayer(ring)
        layer?.addSublayer(lens)
    }

    required init?(coder: NSCoder) { fatalError() }

    /// Moves the lens. The point under the mouse is magnified in place, so a click hits what the
    /// lens shows at the pointer, also along the screen edges.
    func update(center: CGPoint, diameter: CGFloat, zoom: CGFloat) {
        let new = (bounds: bounds, center: center, diameter: diameter, zoom: zoom)
        if let placement, placement == new { return }
        placement = new
        withoutAnimation {
            let circle = CGRect(x: 0, y: 0, width: diameter, height: diameter)
            lens.bounds = circle
            lens.position = center
            lens.shadowPath = CGPath(ellipseIn: circle, transform: nil)
            for layer in [clip, ring] {
                layer.frame = circle
                layer.cornerRadius = diameter / 2
            }
            content.frame = CGRect(x: diameter / 2 - center.x * zoom, y: diameter / 2 - center.y * zoom,
                                   width: bounds.width * zoom, height: bounds.height * zoom)
        }
    }

    func show(_ surface: IOSurfaceRef) {
        withoutAnimation { content.contents = surface }
        isHidden = false
    }

    func clear() {
        isHidden = true
        withoutAnimation { content.contents = nil }
    }

    private func withoutAnimation(_ body: () -> Void) {
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        body()
        CATransaction.commit()
    }
}
