import AppKit

/// Brukerinnstillinger lagret i UserDefaults.
/// Diameters for the two pointer styles.
struct PointerSize {
    let name: String
    let dot: CGFloat
    let halo: CGFloat
}

final class Settings {
    static let shared = Settings()

    static let fadeDelayRange: ClosedRange<Double> = 0.5...10.0
    /// Hvor lenge selve uttoningen varer etter at forsinkelsen har gått.
    static let fadeDuration: Double = 0.4

    private let defaults = UserDefaults.standard
    private enum Key {
        static let fadeDelay = "fadeDelay"
        static let colorIndex = "colorIndex"
        static let lineWidth = "lineWidth"
        static let tool = "tool"
        static let transparency = "transparency"
        static let pointerStyle = "pointerStyle"
        static let pointerSize = "pointerSize"
        static let loupeZoom = "loupeZoom"
        static let loupeDiameter = "loupeDiameter"
        static let shortcutKeyCode = "shortcutKeyCode"
        static let shortcutModifiers = "shortcutModifiers"
        static let shortcutKeyEquivalent = "shortcutKeyEquivalent"
    }

    static let colors: [(name: String, color: NSColor)] = [
        (L.colorRed, .systemRed),
        (L.colorYellow, .systemYellow),
        (L.colorGreen, .systemGreen),
        (L.colorBlue, .systemBlue),
        (L.colorPink, .systemPink),
        (L.colorWhite, .white),
        (L.colorBlack, .black),
    ]

    static let lineWidths: [(name: String, width: CGFloat)] = [
        (L.widthThin, 3),
        (L.widthMedium, 6),
        (L.widthThick, 12),
    ]

    /// Valgbare gjennomsiktigheter i prosent (0 = helt dekkende).
    static let transparencies: [Int] = [0, 25, 50, 75]

    static let loupeZooms: [Int] = [2, 3, 4]

    static let loupeSizes: [(name: String, diameter: CGFloat)] = [
        (L.sizeSmall, 260),
        (L.sizeMedium, 400),
        (L.sizeLarge, 600),
    ]

    static let pointerSizes: [PointerSize] = [
        PointerSize(name: L.sizeSmall, dot: 14, halo: 56),
        PointerSize(name: L.sizeMedium, dot: 22, halo: 84),
        PointerSize(name: L.sizeLarge, dot: 34, halo: 124),
    ]

    private init() {
        defaults.register(defaults: [
            Key.fadeDelay: 3.0,
            Key.colorIndex: 0,
            Key.lineWidth: 6.0,
            Key.transparency: 0,
            Key.pointerSize: 1,
            Key.loupeZoom: 2,
            Key.loupeDiameter: 400.0,
        ])
    }

    /// Global shortcut that toggles drawing mode.
    var shortcut: Shortcut {
        get {
            guard let key = defaults.string(forKey: Key.shortcutKeyEquivalent), !key.isEmpty,
                  let keyCode = UInt32(exactly: defaults.integer(forKey: Key.shortcutKeyCode)),
                  let modifiers = UInt32(exactly: defaults.integer(forKey: Key.shortcutModifiers)) else { return .default }
            return Shortcut(keyCode: keyCode, modifiers: modifiers, keyEquivalent: key)
        }
        set {
            defaults.set(Int(newValue.keyCode), forKey: Key.shortcutKeyCode)
            defaults.set(Int(newValue.modifiers), forKey: Key.shortcutModifiers)
            defaults.set(newValue.keyEquivalent, forKey: Key.shortcutKeyEquivalent)
        }
    }

    var pointerStyle: Pointer.Style {
        get { Pointer.Style(rawValue: defaults.integer(forKey: Key.pointerStyle)) ?? .laser }
        set { defaults.set(newValue.rawValue, forKey: Key.pointerStyle) }
    }

    var pointerSizeIndex: Int {
        get {
            let i = defaults.integer(forKey: Key.pointerSize)
            return Self.pointerSizes.indices.contains(i) ? i : 1
        }
        set { defaults.set(newValue, forKey: Key.pointerSize) }
    }

    var pointerSize: PointerSize { Self.pointerSizes[pointerSizeIndex] }

    var loupeZoom: Int {
        get {
            let v = defaults.integer(forKey: Key.loupeZoom)
            return Self.loupeZooms.contains(v) ? v : Self.loupeZooms[0]
        }
        set { defaults.set(newValue, forKey: Key.loupeZoom) }
    }

    /// Selects the next zoom level, wrapping around.
    func selectNextLoupeZoom() {
        let index = Self.loupeZooms.firstIndex(of: loupeZoom) ?? 0
        loupeZoom = Self.loupeZooms[(index + 1) % Self.loupeZooms.count]
    }

    var loupeDiameter: CGFloat {
        get {
            let v = CGFloat(defaults.double(forKey: Key.loupeDiameter))
            return Self.loupeSizes.contains { $0.diameter == v } ? v : Self.loupeSizes[1].diameter
        }
        set { defaults.set(Double(newValue), forKey: Key.loupeDiameter) }
    }

    /// Gjennomsiktighet for nye streker, i prosent.
    var transparency: Int {
        get {
            let v = defaults.integer(forKey: Key.transparency)
            return Self.transparencies.contains(v) ? v : 0
        }
        set { defaults.set(newValue, forKey: Key.transparency) }
    }

    /// Dekkevne for nye streker (1 = helt dekkende).
    var opacity: CGFloat { 1 - CGFloat(transparency) / 100 }

    /// Glidebryterens ytterste posisjon til høyre: strekene fader aldri.
    static let neverFadeSliderValue: Double = fadeDelayRange.upperBound + 0.5
    static let sliderRange: ClosedRange<Double> = fadeDelayRange.lowerBound...neverFadeSliderValue

    /// Rå verdi fra glidebryteren (0,5–10 s, eller `neverFadeSliderValue` for «aldri»).
    var fadeDelaySliderValue: Double {
        get {
            let v = defaults.double(forKey: Key.fadeDelay)
            return min(max(v, Self.sliderRange.lowerBound), Self.sliderRange.upperBound)
        }
        set {
            let clamped = min(max(newValue, Self.sliderRange.lowerBound), Self.sliderRange.upperBound)
            defaults.set(clamped, forKey: Key.fadeDelay)
        }
    }

    var neverFades: Bool { fadeDelaySliderValue >= Self.neverFadeSliderValue }

    /// Forsinkelse før uttoning, i sekunder. `.infinity` når strekene aldri skal fade.
    var fadeDelay: Double {
        neverFades ? .infinity : fadeDelaySliderValue
    }

    var colorIndex: Int {
        get {
            let i = defaults.integer(forKey: Key.colorIndex)
            return Self.colors.indices.contains(i) ? i : 0
        }
        set { defaults.set(newValue, forKey: Key.colorIndex) }
    }

    var color: NSColor { Self.colors[colorIndex].color }
    var colorName: String { Self.colors[colorIndex].name }

    private var lineWidthIndex: Int { Self.lineWidths.firstIndex { $0.width == lineWidth } ?? 0 }
    var lineWidthName: String { Self.lineWidths[lineWidthIndex].name }

    /// Selects the next color, wrapping around. The toolbar redraws on the notification.
    func selectNextColor() {
        colorIndex = (colorIndex + 1) % Self.colors.count
        NotificationCenter.default.post(name: .brushtasticToolChanged, object: nil)
    }

    func selectNextLineWidth() {
        lineWidth = Self.lineWidths[(lineWidthIndex + 1) % Self.lineWidths.count].width
        NotificationCenter.default.post(name: .brushtasticToolChanged, object: nil)
    }

    var lineWidth: CGFloat {
        get { CGFloat(defaults.double(forKey: Key.lineWidth)) }
        set { defaults.set(Double(newValue), forKey: Key.lineWidth) }
    }

    var tool: Tool {
        get {
            let raw = defaults.integer(forKey: Key.tool)
            // Før 1.1.1 hadde rett strek tast 5; den er nå 4.
            if raw == 5 { return .line }
            return Tool(rawValue: raw) ?? .freehand
        }
        set {
            defaults.set(newValue.rawValue, forKey: Key.tool)
            NotificationCenter.default.post(name: .brushtasticToolChanged, object: nil)
        }
    }
}
