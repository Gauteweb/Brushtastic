import Foundation

/// Alle tekster brukeren ser, på norsk og engelsk.
/// Norsk brukes når systemets foretrukne språk er norsk (bokmål, nynorsk eller «norsk»),
/// ellers engelsk. Språket velges én gang ved oppstart.
struct L10n {
    let startDrawing: String
    let stopDrawing: String
    let clearAll: String
    let takeScreenshot: String
    let screenshotError: String
    let toolScreenshot: String
    let screenAccessTitle: String
    let screenAccessText: String
    let openSystemSettings: String
    let cancel: String
    let fadeNever: String
    let fadeAfter: (String) -> String
    let tool: String
    let color: String
    let lineWidth: String
    let transparency: String
    let launchAtLogin: String
    let launchAtLoginPending: String
    let launchAtLoginError: String
    let hintExit: (String) -> String
    let hintShift: String
    let quit: String
    let settings: String
    let settingsTitle: String
    let shortcutLabel: String
    let shortcutRecording: String
    let shortcutHint: String
    let shortcutNeedsModifier: String
    let shortcutRejected: String
    let reset: String
    let moreOptions: String

    let toolFreehand: String
    let toolEllipse: String
    let toolRectangle: String
    let toolLine: String
    let toolArrow: String
    let toolUndo: String
    let undoLast: String

    let colorRed: String
    let colorYellow: String
    let colorGreen: String
    let colorBlue: String
    let colorPink: String
    let colorWhite: String
    let colorBlack: String

    let widthThin: String
    let widthMedium: String
    let widthThick: String

    /// Locale for tallformat (desimalkomma på norsk, punktum på engelsk).
    let numberLocale: Locale

    static let norwegian = L10n(
        startDrawing: "Start tegning",
        stopDrawing: "Stopp tegning",
        clearAll: "Visk ut alt",
        takeScreenshot: "Ta skjermbilde av utsnitt…",
        screenshotError: "Kunne ikke ta skjermbilde",
        toolScreenshot: "Skjermbilde",
        screenAccessTitle: "Brushtastic trenger tilgang til skjermopptak",
        screenAccessText: "Skru på Brushtastic under Personvern og sikkerhet → Skjerm- og systemlydopptak i Systeminnstillinger. Avslutt og åpne Brushtastic igjen etterpå.",
        openSystemSettings: "Åpne Systeminnstillinger",
        cancel: "Avbryt",
        fadeNever: "Fader aldri ut",
        fadeAfter: { "Fader ut etter \($0) s" },
        tool: "Verktøy",
        color: "Farge",
        lineWidth: "Strektykkelse",
        transparency: "Gjennomsiktighet",
        launchAtLogin: "Start ved innlogging",
        launchAtLoginPending: "Start ved innlogging (venter på godkjenning)",
        launchAtLoginError: "Kunne ikke endre oppstart ved innlogging",
        hintExit: { "Esc eller \($0) avslutter · høyreklikk visker" },
        hintShift: "Hold ⇧ for perfekt sirkel/kvadrat og 45° strek/pil",
        quit: "Avslutt Brushtastic",
        settings: "Innstillinger…",
        settingsTitle: "Brushtastic-innstillinger",
        shortcutLabel: "Start/stopp tegning:",
        shortcutRecording: "Trykk hurtigtast…",
        shortcutHint: "Klikk på hurtigtasten og trykk den nye kombinasjonen. Esc avbryter. Åpne Brushtastic på nytt for å vise dette vinduet når menylinjeikonet er skjult.",
        shortcutNeedsModifier: "Bruk minst én av ⌘, ⌃ eller ⌥ (eller en funksjonstast).",
        shortcutRejected: "macOS avviste hurtigtasten. Den kan være i bruk av systemet.",
        reset: "Tilbakestill",
        moreOptions: "Flere valg…",
        toolFreehand: "Frihånd",
        toolEllipse: "Sirkel",
        toolRectangle: "Firkant",
        toolLine: "Rett strek",
        toolArrow: "Pil",
        toolUndo: "Angre",
        undoLast: "Angre siste strek",
        colorRed: "Rød",
        colorYellow: "Gul",
        colorGreen: "Grønn",
        colorBlue: "Blå",
        colorPink: "Rosa",
        colorWhite: "Hvit",
        colorBlack: "Svart",
        widthThin: "Tynn",
        widthMedium: "Middels",
        widthThick: "Tykk",
        numberLocale: Locale(identifier: "nb_NO")
    )

    static let english = L10n(
        startDrawing: "Start Drawing",
        stopDrawing: "Stop Drawing",
        clearAll: "Clear All",
        takeScreenshot: "Take Screenshot of Selection…",
        screenshotError: "Could not take screenshot",
        toolScreenshot: "Screenshot",
        screenAccessTitle: "Brushtastic needs Screen Recording access",
        screenAccessText: "Turn on Brushtastic under Privacy & Security → Screen & System Audio Recording in System Settings, then quit and reopen Brushtastic.",
        openSystemSettings: "Open System Settings",
        cancel: "Cancel",
        fadeNever: "Never fade out",
        fadeAfter: { "Fade out after \($0) s" },
        tool: "Tool",
        color: "Color",
        lineWidth: "Line Width",
        transparency: "Transparency",
        launchAtLogin: "Launch at Login",
        launchAtLoginPending: "Launch at Login (awaiting approval)",
        launchAtLoginError: "Could not change Launch at Login",
        hintExit: { "Esc or \($0) exits · right-click clears" },
        hintShift: "Hold ⇧ for perfect circle/square and 45° lines/arrows",
        quit: "Quit Brushtastic",
        settings: "Settings…",
        settingsTitle: "Brushtastic Settings",
        shortcutLabel: "Start / stop drawing:",
        shortcutRecording: "Press shortcut…",
        shortcutHint: "Click the shortcut, then press the new combination. Esc cancels. Open Brushtastic again to show this window when the menu bar icon is hidden.",
        shortcutNeedsModifier: "Use at least one of ⌘, ⌃ or ⌥ (or a function key).",
        shortcutRejected: "macOS rejected the shortcut. The system may already use it.",
        reset: "Reset",
        moreOptions: "More Options…",
        toolFreehand: "Freehand",
        toolEllipse: "Circle",
        toolRectangle: "Rectangle",
        toolLine: "Straight Line",
        toolArrow: "Arrow",
        toolUndo: "Undo",
        undoLast: "Undo Last Stroke",
        colorRed: "Red",
        colorYellow: "Yellow",
        colorGreen: "Green",
        colorBlue: "Blue",
        colorPink: "Pink",
        colorWhite: "White",
        colorBlack: "Black",
        widthThin: "Thin",
        widthMedium: "Medium",
        widthThick: "Thick",
        numberLocale: Locale(identifier: "en_US")
    )

    /// Språkkoder som regnes som norsk: bokmål, nynorsk og den generelle «no».
    private static let norwegianCodes: Set<String> = ["nb", "nn", "no"]

    static let isNorwegian: Bool = {
        // Første foretrukne språk, f.eks. "nb-NO", "nn", "no-NO" eller "en-GB".
        // Respekterer også språk valgt for appen alene i Systeminnstillinger.
        guard let preferred = Locale.preferredLanguages.first else { return false }
        let code = preferred.split(whereSeparator: { $0 == "-" || $0 == "_" }).first.map(String.init) ?? preferred
        return norwegianCodes.contains(code.lowercased())
    }()

    static let current: L10n = isNorwegian ? .norwegian : .english

    /// Prosent i språkets format: «25 %» på norsk, «25%» på engelsk.
    func percent(_ value: Int) -> String {
        let f = NumberFormatter()
        f.numberStyle = .percent
        f.locale = numberLocale
        return f.string(from: NSNumber(value: Double(value) / 100)) ?? "\(value) %"
    }
}

/// Kortform: `L.startDrawing`
let L = L10n.current
