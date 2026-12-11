import AppKit
import Carbon.HIToolbox

/// A key plus modifiers, stored in Carbon's form so it can be registered as a system-wide hotkey.
struct Shortcut: Codable, Equatable {
    var keyCode: UInt32
    var modifiers: UInt32
    /// What the key looks like on the keyboard, e.g. "↑" or "O".
    var key: String

    var display: String {
        var s = ""
        if modifiers & UInt32(controlKey) != 0 { s += "⌃" }
        if modifiers & UInt32(optionKey) != 0 { s += "⌥" }
        if modifiers & UInt32(shiftKey) != 0 { s += "⇧" }
        if modifiers & UInt32(cmdKey) != 0 { s += "⌘" }
        return s + key
    }

    private static let base = UInt32(controlKey | optionKey | cmdKey)

    /// Read a shortcut from a key press. Returns nil for keys that can't be a shortcut on their own.
    init?(event: NSEvent) {
        let flags = event.modifierFlags.intersection(.deviceIndependentFlagsMask)
        var mods: UInt32 = 0
        if flags.contains(.control) { mods |= UInt32(controlKey) }
        if flags.contains(.option) { mods |= UInt32(optionKey) }
        if flags.contains(.shift) { mods |= UInt32(shiftKey) }
        if flags.contains(.command) { mods |= UInt32(cmdKey) }
        let code = UInt32(event.keyCode)
        let named = Self.keyNames[Int(code)]
        let isFunctionKey = named?.hasPrefix("F") ?? false
        // Plain letters would fire while typing, so ask for ⌃, ⌥ or ⌘ unless it is an F-key.
        guard mods & ~UInt32(shiftKey) != 0 || isFunctionKey else { return nil }
        guard let key = named ?? event.charactersIgnoringModifiers?.uppercased(), !key.isEmpty else { return nil }
        self.init(keyCode: code, modifiers: mods, key: key)
    }

    init(keyCode: UInt32, modifiers: UInt32, key: String) {
        self.keyCode = keyCode
        self.modifiers = modifiers
        self.key = key
    }

    static let keyNames: [Int: String] = [
        kVK_UpArrow: "↑", kVK_DownArrow: "↓", kVK_LeftArrow: "←", kVK_RightArrow: "→",
        kVK_Return: "↩", kVK_Space: "Space", kVK_Tab: "⇥", kVK_Delete: "⌫", kVK_ForwardDelete: "⌦",
        kVK_Home: "↖", kVK_End: "↘", kVK_PageUp: "⇞", kVK_PageDown: "⇟",
        kVK_F1: "F1", kVK_F2: "F2", kVK_F3: "F3", kVK_F4: "F4", kVK_F5: "F5", kVK_F6: "F6",
        kVK_F7: "F7", kVK_F8: "F8", kVK_F9: "F9", kVK_F10: "F10", kVK_F11: "F11", kVK_F12: "F12",
        kVK_F13: "F13", kVK_F14: "F14", kVK_F15: "F15", kVK_F16: "F16", kVK_F17: "F17", kVK_F18: "F18",
    ]

    static let moreRedDefault = Shortcut(keyCode: UInt32(kVK_UpArrow), modifiers: base, key: "↑")
    static let lessRedDefault = Shortcut(keyCode: UInt32(kVK_DownArrow), modifiers: base, key: "↓")
    static let toggleDefault = Shortcut(keyCode: UInt32(kVK_ANSI_O), modifiers: base, key: "O")
}

enum HotkeyAction: Int, CaseIterable, Identifiable {
    case moreRed = 1, lessRed, toggle

    var id: Int { rawValue }

    var title: String {
        switch self {
        case .moreRed: return "More red"
        case .lessRed: return "Less red"
        case .toggle: return "Turn on or off"
        }
    }

    var defaultShortcut: Shortcut {
        switch self {
        case .moreRed: return .moreRedDefault
        case .lessRed: return .lessRedDefault
        case .toggle: return .toggleDefault
        }
    }

    fileprivate var storageKey: String { "shortcut.\(rawValue)" }
}

/// Registers the shortcuts with macOS so they work while any app is in front.
/// Carbon hotkeys need no Accessibility permission, unlike a global key monitor.
final class Hotkeys: ObservableObject {
    static let shared = Hotkeys()

    @Published private(set) var shortcuts: [HotkeyAction: Shortcut] = [:]
    var onPress: (HotkeyAction) -> Void = { _ in }

    private var refs: [HotkeyAction: EventHotKeyRef] = [:]
    private var handler: EventHandlerRef?
    private var suspended = false

    private init() {
        for action in HotkeyAction.allCases {
            if let data = UserDefaults.standard.data(forKey: action.storageKey) {
                // An empty value means the user removed the shortcut.
                shortcuts[action] = data.isEmpty ? nil : try? JSONDecoder().decode(Shortcut.self, from: data)
            } else {
                shortcuts[action] = action.defaultShortcut
            }
        }
    }

    func start() {
        var spec = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
        InstallEventHandler(GetApplicationEventTarget(), { _, event, _ in
            var id = EventHotKeyID()
            GetEventParameter(event, EventParamName(kEventParamDirectObject), EventParamType(typeEventHotKeyID),
                              nil, MemoryLayout<EventHotKeyID>.size, nil, &id)
            if let action = HotkeyAction(rawValue: Int(id.id)) {
                DispatchQueue.main.async { Hotkeys.shared.onPress(action) }
            }
            return noErr
        }, 1, &spec, nil, &handler)
        registerAll()
    }

    func set(_ shortcut: Shortcut?, for action: HotkeyAction) {
        // One shortcut can only do one thing: take it off any other action first.
        if let shortcut {
            for (other, existing) in shortcuts where other != action && existing == shortcut {
                store(nil, for: other)
            }
        }
        store(shortcut, for: action)
        registerAll()
    }

    func restoreDefaults() {
        for action in HotkeyAction.allCases { store(action.defaultShortcut, for: action) }
        registerAll()
    }

    /// While the user records a new shortcut, the old ones must not fire.
    func suspend(_ on: Bool) {
        suspended = on
        registerAll()
    }

    private func store(_ shortcut: Shortcut?, for action: HotkeyAction) {
        shortcuts[action] = shortcut
        let data = shortcut.flatMap { try? JSONEncoder().encode($0) } ?? Data()
        UserDefaults.standard.set(data, forKey: action.storageKey)
    }

    private func registerAll() {
        for ref in refs.values { UnregisterEventHotKey(ref) }
        refs.removeAll()
        guard !suspended else { return }
        for (action, shortcut) in shortcuts {
            var ref: EventHotKeyRef?
            let id = EventHotKeyID(signature: OSType(0x534D5354), id: UInt32(action.rawValue)) // "SMST"
            let status = RegisterEventHotKey(shortcut.keyCode, shortcut.modifiers, id,
                                             GetApplicationEventTarget(), 0, &ref)
            if status == noErr, let ref { refs[action] = ref }
            else { NSLog("Summerset: could not register \(shortcut.display) (\(status))") }
        }
    }
}
