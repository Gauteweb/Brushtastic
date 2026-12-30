import AppKit

/// Tegneverktøy, valgt med tallknappene mens tegnemodus er på.
enum Tool: Int, CaseIterable {
    case freehand = 1
    case ellipse = 2
    case rectangle = 3
    case line = 4
    // 5 is the screenshot key, and a saved value of 5 still means the pre-1.1.1 straight line.
    case arrow = 6

    /// Tasten som tar skjermbilde av et utsnitt mens tegnemodus er på.
    static let screenshotKey = "5"
    /// Keys that switch to the next color or line width, and remove the last stroke, while drawing.
    static let colorKey = "c"
    static let widthKey = "w"
    static let undoKey = "z"
    /// Key that shows or hides the loupe while drawing.
    static let loupeKey = "l"

    /// Tasten som velger verktøyet.
    var key: String { String(rawValue) }

    var name: String {
        switch self {
        case .freehand: return L.toolFreehand
        case .ellipse: return L.toolEllipse
        case .rectangle: return L.toolRectangle
        case .line: return L.toolLine
        case .arrow: return L.toolArrow
        }
    }

    init?(key: String) {
        guard let n = Int(key), let tool = Tool(rawValue: n) else { return nil }
        self = tool
    }
}

extension Notification.Name {
    /// Sendes når valgt verktøy endres, så overlay og meny kan oppdatere seg.
    static let brushtasticToolChanged = Notification.Name("BrushtasticToolChanged")
    /// Sendes når brukeren trykker 5 i tegnemodus.
    static let brushtasticTakeScreenshot = Notification.Name("BrushtasticTakeScreenshot")
    /// Posted when L is pressed in drawing mode.
    static let brushtasticToggleLoupe = Notification.Name("BrushtasticToggleLoupe")
}
