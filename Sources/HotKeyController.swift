import Carbon
import Foundation

enum HotKeyAction: UInt32 {
    case showClipboard = 1
    case searchClipboard = 2
    case quickPaste1 = 11
    case quickPaste2 = 12
    case quickPaste3 = 13
    case quickPaste4 = 14
    case quickPaste5 = 15
    case quickPaste6 = 16
    case quickPaste7 = 17
    case quickPaste8 = 18
    case quickPaste9 = 19
    case quickPaste10 = 20

    var quickPasteIndex: Int? {
        switch self {
        case .quickPaste1: return 0
        case .quickPaste2: return 1
        case .quickPaste3: return 2
        case .quickPaste4: return 3
        case .quickPaste5: return 4
        case .quickPaste6: return 5
        case .quickPaste7: return 6
        case .quickPaste8: return 7
        case .quickPaste9: return 8
        case .quickPaste10: return 9
        default: return nil
        }
    }
}

final class HotKeyController {
    private let callback: (HotKeyAction) -> Void
    private var hotKeyRefs: [UInt32: EventHotKeyRef] = [:]
    private var eventHandlerRef: EventHandlerRef?

    init(
        searchShortcutEnabled: Bool,
        searchShortcut: KeyboardShortcut?,
        callback: @escaping (HotKeyAction) -> Void
    ) {
        self.callback = callback
        installHandler()
        registerShowShortcut()
        setSearchShortcut(enabled: searchShortcutEnabled, shortcut: searchShortcut)
    }

    deinit {
        for hotKeyRef in hotKeyRefs.values {
            UnregisterEventHotKey(hotKeyRef)
        }
        if let eventHandlerRef {
            RemoveEventHandler(eventHandlerRef)
        }
    }

    func setSearchShortcut(enabled isEnabled: Bool, shortcut: KeyboardShortcut?) {
        unregister(.searchClipboard)
        if isEnabled, let shortcut {
            registerSearchShortcut(shortcut)
        }
    }

    func setQuickPaste(enabled isEnabled: Bool, modifiers: UInt32) {
        unregisterQuickPaste()
        guard isEnabled else { return }

        register(action: .quickPaste1, keyCode: UInt32(kVK_ANSI_1), modifiers: modifiers, name: "Quick Paste 1")
        register(action: .quickPaste2, keyCode: UInt32(kVK_ANSI_2), modifiers: modifiers, name: "Quick Paste 2")
        register(action: .quickPaste3, keyCode: UInt32(kVK_ANSI_3), modifiers: modifiers, name: "Quick Paste 3")
        register(action: .quickPaste4, keyCode: UInt32(kVK_ANSI_4), modifiers: modifiers, name: "Quick Paste 4")
        register(action: .quickPaste5, keyCode: UInt32(kVK_ANSI_5), modifiers: modifiers, name: "Quick Paste 5")
        register(action: .quickPaste6, keyCode: UInt32(kVK_ANSI_6), modifiers: modifiers, name: "Quick Paste 6")
        register(action: .quickPaste7, keyCode: UInt32(kVK_ANSI_7), modifiers: modifiers, name: "Quick Paste 7")
        register(action: .quickPaste8, keyCode: UInt32(kVK_ANSI_8), modifiers: modifiers, name: "Quick Paste 8")
        register(action: .quickPaste9, keyCode: UInt32(kVK_ANSI_9), modifiers: modifiers, name: "Quick Paste 9")
        register(action: .quickPaste10, keyCode: UInt32(kVK_ANSI_0), modifiers: modifiers, name: "Quick Paste 10")
    }

    fileprivate func trigger(_ action: HotKeyAction) {
        ClipboardLogger.log("Hotkey fired: \(action.logName).")
        callback(action)
    }

    private func installHandler() {
        var eventType = EventTypeSpec(
            eventClass: OSType(kEventClassKeyboard),
            eventKind: UInt32(kEventHotKeyPressed)
        )

        let userData = Unmanaged.passUnretained(self).toOpaque()

        let status = InstallEventHandler(
            GetApplicationEventTarget(),
            hotKeyEventHandler,
            1,
            &eventType,
            userData,
            &eventHandlerRef
        )
        ClipboardLogger.log(
            "Hotkey event handler install \(status == noErr ? "succeeded" : "failed with status \(status)")."
        )
    }

    private func registerShowShortcut() {
        register(
            action: .showClipboard,
            keyCode: UInt32(kVK_ANSI_V),
            modifiers: UInt32(cmdKey | shiftKey),
            name: "Command-Shift-V"
        )
    }

    private func registerSearchShortcut(_ shortcut: KeyboardShortcut) {
        register(
            action: .searchClipboard,
            keyCode: shortcut.keyCode,
            modifiers: shortcut.modifiers,
            name: shortcut.displayName
        )
    }

    private func register(action: HotKeyAction, keyCode: UInt32, modifiers: UInt32, name: String) {
        unregister(action)

        let hotKeyID = EventHotKeyID(signature: "CLPV".fourCharCode, id: action.rawValue)
        var hotKeyRef: EventHotKeyRef?
        let status = RegisterEventHotKey(
            keyCode,
            modifiers,
            hotKeyID,
            GetApplicationEventTarget(),
            0,
            &hotKeyRef
        )

        if status == noErr, let hotKeyRef {
            hotKeyRefs[action.rawValue] = hotKeyRef
            ClipboardLogger.log("Registered \(name) hotkey.")
        } else {
            ClipboardLogger.log("Failed to register \(name) hotkey, status \(status).")
        }
    }

    private func unregister(_ action: HotKeyAction) {
        guard let hotKeyRef = hotKeyRefs.removeValue(forKey: action.rawValue) else { return }
        UnregisterEventHotKey(hotKeyRef)
    }

    private func unregisterQuickPaste() {
        [
            HotKeyAction.quickPaste1,
            .quickPaste2,
            .quickPaste3,
            .quickPaste4,
            .quickPaste5,
            .quickPaste6,
            .quickPaste7,
            .quickPaste8,
            .quickPaste9,
            .quickPaste10
        ].forEach(unregister)
    }
}

private extension HotKeyAction {
    var logName: String {
        switch self {
        case .showClipboard:
            return "show clipboard"
        case .searchClipboard:
            return "search clipboard"
        case .quickPaste1:
            return "quick paste 1"
        case .quickPaste2:
            return "quick paste 2"
        case .quickPaste3:
            return "quick paste 3"
        case .quickPaste4:
            return "quick paste 4"
        case .quickPaste5:
            return "quick paste 5"
        case .quickPaste6:
            return "quick paste 6"
        case .quickPaste7:
            return "quick paste 7"
        case .quickPaste8:
            return "quick paste 8"
        case .quickPaste9:
            return "quick paste 9"
        case .quickPaste10:
            return "quick paste 10"
        }
    }
}

private let hotKeyEventHandler: EventHandlerUPP = { _, event, userData in
    guard let event, let userData else { return noErr }

    var hotKeyID = EventHotKeyID()
    let status = GetEventParameter(
        event,
        EventParamName(kEventParamDirectObject),
        EventParamType(typeEventHotKeyID),
        nil,
        MemoryLayout<EventHotKeyID>.size,
        nil,
        &hotKeyID
    )

    guard status == noErr, let action = HotKeyAction(rawValue: hotKeyID.id) else { return noErr }
    let controller = Unmanaged<HotKeyController>.fromOpaque(userData).takeUnretainedValue()
    controller.trigger(action)
    return noErr
}

private extension String {
    var fourCharCode: FourCharCode {
        var result: FourCharCode = 0
        for scalar in unicodeScalars.prefix(4) {
            result = (result << 8) + FourCharCode(scalar.value)
        }
        return result
    }
}
