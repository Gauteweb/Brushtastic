import AppKit
import Carbon.HIToolbox

/// A global shortcut: the key, its modifiers, and how the menu displays it.
struct Shortcut: Equatable {
    let keyCode: UInt32
    /// Carbon modifier mask (`cmdKey`, `optionKey`, `controlKey`, `shiftKey`).
    let modifiers: UInt32
    /// The key as AppKit reports it without modifiers; doubles as the menu key equivalent.
    let keyEquivalent: String

    static let `default` = Shortcut(keyCode: UInt32(kVK_ANSI_D),
                                    modifiers: UInt32(controlKey | optionKey),
                                    keyEquivalent: "d")
    static let loupe = Shortcut(keyCode: UInt32(kVK_ANSI_L),
                                modifiers: UInt32(controlKey | optionKey),
                                keyEquivalent: "l")
    static let loupeZoom = Shortcut(keyCode: UInt32(kVK_ANSI_Z),
                                    modifiers: UInt32(controlKey | optionKey),
                                    keyEquivalent: "z")

    static let pointer = Shortcut(keyCode: UInt32(kVK_ANSI_P),
                                  modifiers: UInt32(controlKey | optionKey),
                                  keyEquivalent: "p")

    /// Fixed shortcuts that cannot be used for drawing.
    static let reserved = [loupe, loupeZoom, pointer]

    var isReserved: Bool {
        Self.reserved.contains { $0.keyCode == keyCode && $0.modifiers == modifiers }
    }

    private static let namedKeys: [Int: String] = [
        kVK_Space: "Space", kVK_Return: "↩", kVK_Tab: "⇥", kVK_Delete: "⌫", kVK_ForwardDelete: "⌦",
        kVK_LeftArrow: "←", kVK_RightArrow: "→", kVK_UpArrow: "↑", kVK_DownArrow: "↓",
        kVK_Home: "↖", kVK_End: "↘", kVK_PageUp: "⇞", kVK_PageDown: "⇟",
        kVK_F1: "F1", kVK_F2: "F2", kVK_F3: "F3", kVK_F4: "F4", kVK_F5: "F5", kVK_F6: "F6",
        kVK_F7: "F7", kVK_F8: "F8", kVK_F9: "F9", kVK_F10: "F10", kVK_F11: "F11", kVK_F12: "F12",
        kVK_F13: "F13", kVK_F14: "F14", kVK_F15: "F15", kVK_F16: "F16", kVK_F17: "F17",
        kVK_F18: "F18", kVK_F19: "F19", kVK_F20: "F20",
    ]

    private static let functionKeys: Set<Int> = [
        kVK_F1, kVK_F2, kVK_F3, kVK_F4, kVK_F5, kVK_F6, kVK_F7, kVK_F8, kVK_F9, kVK_F10,
        kVK_F11, kVK_F12, kVK_F13, kVK_F14, kVK_F15, kVK_F16, kVK_F17, kVK_F18, kVK_F19, kVK_F20,
    ]

    init(keyCode: UInt32, modifiers: UInt32, keyEquivalent: String) {
        self.keyCode = keyCode
        self.modifiers = modifiers
        self.keyEquivalent = keyEquivalent
    }

    /// Nil when the key press cannot serve as a global shortcut: a plain key without
    /// ⌘, ⌃ or ⌥ would be taken away from every other app. Function keys are exempt.
    init?(event: NSEvent) {
        let flags = event.modifierFlags.intersection(.deviceIndependentFlagsMask)
        var carbon = 0
        if flags.contains(.command) { carbon |= cmdKey }
        if flags.contains(.option) { carbon |= optionKey }
        if flags.contains(.control) { carbon |= controlKey }
        if flags.contains(.shift) { carbon |= shiftKey }
        let code = Int(event.keyCode)
        let strongModifier = carbon & (cmdKey | optionKey | controlKey) != 0
        // `charactersIgnoringModifiers` still applies Shift, which gives "!" for Shift-1.
        guard strongModifier || Self.functionKeys.contains(code),
              let chars = event.characters(byApplyingModifiers: [])?.lowercased(), !chars.isEmpty else { return nil }
        self.init(keyCode: UInt32(code), modifiers: UInt32(carbon), keyEquivalent: chars)
    }

    var modifierFlags: NSEvent.ModifierFlags {
        var flags: NSEvent.ModifierFlags = []
        if modifiers & UInt32(cmdKey) != 0 { flags.insert(.command) }
        if modifiers & UInt32(optionKey) != 0 { flags.insert(.option) }
        if modifiers & UInt32(controlKey) != 0 { flags.insert(.control) }
        if modifiers & UInt32(shiftKey) != 0 { flags.insert(.shift) }
        return flags
    }

    /// For display, e.g. "⌃⌥D".
    var label: String {
        var s = ""
        if modifiers & UInt32(controlKey) != 0 { s += "⌃" }
        if modifiers & UInt32(optionKey) != 0 { s += "⌥" }
        if modifiers & UInt32(shiftKey) != 0 { s += "⇧" }
        if modifiers & UInt32(cmdKey) != 0 { s += "⌘" }
        return s + (Self.namedKeys[Int(keyCode)] ?? keyEquivalent.uppercased())
    }
}
