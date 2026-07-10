import AppKit
import Carbon

enum ClipboardBackgroundStyle: String, CaseIterable {
    case clear
    case tinted
    case solid
    case frostedGlass

    var title: String {
        switch self {
        case .clear:
            return "Clear"
        case .tinted:
            return "Tinted"
        case .solid:
            return "Solid"
        case .frostedGlass:
            return "Frosted Glass"
        }
    }
}

enum ClipboardPreferenceID: Hashable {
    case maxClipboardAge
    case persistsHistoryAfterRestart
    case searchShortcutEnabled
    case searchShortcut
    case panelWidth
    case maxHistoryItemCount
    case showsMenuBarIcon
    case backgroundStyle
    case backgroundColor
    case backgroundOpacity
    case onlyAppearsWhenTyping
    case quickPasteEnabled
    case quickPasteModifiers
}

final class ClipboardPreferences {
    static let shared = ClipboardPreferences()
    static let didChangeNotification = Notification.Name("ClipboardPreferencesDidChange")

    private enum Key {
        static let maxClipboardAgeSeconds = "clipboard.maxClipboardAgeSeconds"
        static let persistsHistoryAfterRestart = "clipboard.persistsHistoryAfterRestart"
        static let searchShortcutEnabled = "clipboard.searchShortcutEnabled"
        static let panelWidth = "clipboard.panelWidth"
        static let maxHistoryItemCount = "clipboard.maxHistoryItemCount"
        static let showsMenuBarIcon = "clipboard.showsMenuBarIcon"
        static let searchShortcutKeyCode = "clipboard.searchShortcutKeyCode"
        static let searchShortcutModifiers = "clipboard.searchShortcutModifiers"
        static let backgroundStyle = "clipboard.backgroundStyle"
        static let backgroundRed = "clipboard.backgroundRed"
        static let backgroundGreen = "clipboard.backgroundGreen"
        static let backgroundBlue = "clipboard.backgroundBlue"
        static let backgroundOpacity = "clipboard.backgroundOpacity"
        static let onlyAppearsWhenTyping = "clipboard.onlyAppearsWhenTyping"
        static let quickPasteEnabled = "clipboard.quickPasteEnabled"
        static let quickPasteModifiers = "clipboard.quickPasteModifiers"
        static let migratedQuickPasteDefault = "clipboard.migratedQuickPasteDefault.v2"
        static let configuredLaunchAtLogin = "clipboard.configuredLaunchAtLogin"
    }

    private let defaults: UserDefaults

    var maxClipboardAge: TimeInterval? {
        get {
            let value = defaults.double(forKey: Key.maxClipboardAgeSeconds)
            return value > 0 ? value : nil
        }
        set {
            defaults.set(newValue ?? 0, forKey: Key.maxClipboardAgeSeconds)
            notifyChanged()
        }
    }

    var persistsHistoryAfterRestart: Bool {
        get {
            defaults.bool(forKey: Key.persistsHistoryAfterRestart)
        }
        set {
            defaults.set(newValue, forKey: Key.persistsHistoryAfterRestart)
            notifyChanged()
        }
    }

    var searchShortcutEnabled: Bool {
        get {
            defaults.bool(forKey: Key.searchShortcutEnabled) && searchShortcut != nil
        }
        set {
            if newValue && searchShortcut == nil {
                searchShortcut = Self.defaultSearchShortcut
            }
            defaults.set(newValue, forKey: Key.searchShortcutEnabled)
            notifyChanged()
        }
    }

    var panelWidth: Double {
        get {
            let storedWidth = defaults.double(forKey: Key.panelWidth)
            return Self.clampedPanelWidth(storedWidth > 0 ? storedWidth : Self.defaultPanelWidth)
        }
        set {
            defaults.set(Self.clampedPanelWidth(newValue), forKey: Key.panelWidth)
            notifyChanged()
        }
    }

    var maxHistoryItemCount: Int {
        get {
            let value = defaults.integer(forKey: Key.maxHistoryItemCount)
            return Self.clampedHistoryItemCount(value > 0 ? value : Self.defaultHistoryItemCount)
        }
        set {
            defaults.set(Self.clampedHistoryItemCount(newValue), forKey: Key.maxHistoryItemCount)
            notifyChanged()
        }
    }

    var showsMenuBarIcon: Bool {
        get {
            defaults.bool(forKey: Key.showsMenuBarIcon)
        }
        set {
            defaults.set(newValue, forKey: Key.showsMenuBarIcon)
            notifyChanged()
        }
    }

    var searchShortcut: KeyboardShortcut? {
        get {
            let keyCode = defaults.integer(forKey: Key.searchShortcutKeyCode)
            let modifiers = defaults.integer(forKey: Key.searchShortcutModifiers)
            guard keyCode > 0, modifiers > 0 else { return nil }
            return KeyboardShortcut(keyCode: UInt32(keyCode), modifiers: UInt32(modifiers))
        }
        set {
            if let newValue {
                defaults.set(Int(newValue.keyCode), forKey: Key.searchShortcutKeyCode)
                defaults.set(Int(newValue.modifiers), forKey: Key.searchShortcutModifiers)
            } else {
                defaults.set(0, forKey: Key.searchShortcutKeyCode)
                defaults.set(0, forKey: Key.searchShortcutModifiers)
                defaults.set(false, forKey: Key.searchShortcutEnabled)
            }
            notifyChanged()
        }
    }

    var backgroundStyle: ClipboardBackgroundStyle {
        get {
            ClipboardBackgroundStyle(rawValue: defaults.string(forKey: Key.backgroundStyle) ?? "") ?? .frostedGlass
        }
        set {
            defaults.set(newValue.rawValue, forKey: Key.backgroundStyle)
            notifyChanged()
        }
    }

    var backgroundColor: NSColor {
        get {
            NSColor(
                calibratedRed: defaults.double(forKey: Key.backgroundRed),
                green: defaults.double(forKey: Key.backgroundGreen),
                blue: defaults.double(forKey: Key.backgroundBlue),
                alpha: 1
            )
        }
        set {
            let color = newValue.usingColorSpace(.deviceRGB) ?? newValue
            defaults.set(Double(color.redComponent), forKey: Key.backgroundRed)
            defaults.set(Double(color.greenComponent), forKey: Key.backgroundGreen)
            defaults.set(Double(color.blueComponent), forKey: Key.backgroundBlue)
            notifyChanged()
        }
    }

    var backgroundOpacity: Double {
        get {
            Self.clampedOpacity(defaults.double(forKey: Key.backgroundOpacity))
        }
        set {
            defaults.set(Self.clampedOpacity(newValue), forKey: Key.backgroundOpacity)
            notifyChanged()
        }
    }

    var onlyAppearsWhenTyping: Bool {
        get {
            defaults.bool(forKey: Key.onlyAppearsWhenTyping)
        }
        set {
            defaults.set(newValue, forKey: Key.onlyAppearsWhenTyping)
            notifyChanged()
        }
    }

    var quickPasteEnabled: Bool {
        get {
            defaults.bool(forKey: Key.quickPasteEnabled)
        }
        set {
            defaults.set(newValue, forKey: Key.quickPasteEnabled)
            notifyChanged()
        }
    }

    var quickPasteModifiers: UInt32 {
        get {
            let modifiers = defaults.integer(forKey: Key.quickPasteModifiers)
            return UInt32(max(modifiers, 0))
        }
        set {
            defaults.set(Int(newValue), forKey: Key.quickPasteModifiers)
            notifyChanged()
        }
    }

    var doublePressSearchEnabled: Bool {
        get { !searchShortcutEnabled }
        set { searchShortcutEnabled = !newValue }
    }

    var hasConfiguredLaunchAtLogin: Bool {
        defaults.bool(forKey: Key.configuredLaunchAtLogin)
    }

    func markLaunchAtLoginConfigured() {
        defaults.set(true, forKey: Key.configuredLaunchAtLogin)
    }

    private init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        defaults.register(defaults: [
            Key.maxClipboardAgeSeconds: 0,
            Key.persistsHistoryAfterRestart: true,
            Key.searchShortcutEnabled: false,
            Key.panelWidth: Self.defaultPanelWidth,
            Key.maxHistoryItemCount: Self.defaultHistoryItemCount,
            Key.showsMenuBarIcon: true,
            Key.searchShortcutKeyCode: Int(Self.defaultSearchShortcut.keyCode),
            Key.searchShortcutModifiers: Int(Self.defaultSearchShortcut.modifiers),
            Key.backgroundStyle: ClipboardBackgroundStyle.frostedGlass.rawValue,
            Key.backgroundRed: 0.12,
            Key.backgroundGreen: 0.12,
            Key.backgroundBlue: 0.14,
            Key.backgroundOpacity: 0.86,
            Key.onlyAppearsWhenTyping: true,
            Key.quickPasteEnabled: true,
            Key.quickPasteModifiers: Self.defaultQuickPasteModifiers
        ])

        if !defaults.bool(forKey: Key.migratedQuickPasteDefault),
           defaults.integer(forKey: Key.quickPasteModifiers) == cmdKey {
            defaults.set(Int(Self.defaultQuickPasteModifiers), forKey: Key.quickPasteModifiers)
        }
        defaults.set(true, forKey: Key.migratedQuickPasteDefault)
    }

    private func notifyChanged() {
        NotificationCenter.default.post(name: Self.didChangeNotification, object: self)
    }

    func isDefault(_ id: ClipboardPreferenceID) -> Bool {
        switch id {
        case .maxClipboardAge:
            return maxClipboardAge == nil
        case .persistsHistoryAfterRestart:
            return persistsHistoryAfterRestart == Self.defaultPersistsHistoryAfterRestart
        case .searchShortcutEnabled:
            return searchShortcutEnabled == Self.defaultSearchShortcutEnabled
        case .searchShortcut:
            return searchShortcut == Self.defaultSearchShortcut
        case .panelWidth:
            return panelWidth == Self.defaultPanelWidth
        case .maxHistoryItemCount:
            return maxHistoryItemCount == Self.defaultHistoryItemCount
        case .showsMenuBarIcon:
            return showsMenuBarIcon == Self.defaultShowsMenuBarIcon
        case .backgroundStyle:
            return backgroundStyle == Self.defaultBackgroundStyle
        case .backgroundColor:
            return backgroundColor.isClose(to: Self.defaultBackgroundColor)
        case .backgroundOpacity:
            return abs(backgroundOpacity - Self.defaultBackgroundOpacity) < 0.001
        case .onlyAppearsWhenTyping:
            return onlyAppearsWhenTyping == Self.defaultOnlyAppearsWhenTyping
        case .quickPasteEnabled:
            return quickPasteEnabled == Self.defaultQuickPasteEnabled
        case .quickPasteModifiers:
            return quickPasteModifiers == Self.defaultQuickPasteModifiers
        }
    }

    func reset(_ id: ClipboardPreferenceID) {
        switch id {
        case .maxClipboardAge:
            maxClipboardAge = nil
        case .persistsHistoryAfterRestart:
            persistsHistoryAfterRestart = Self.defaultPersistsHistoryAfterRestart
        case .searchShortcutEnabled:
            searchShortcutEnabled = Self.defaultSearchShortcutEnabled
        case .searchShortcut:
            searchShortcut = Self.defaultSearchShortcut
        case .panelWidth:
            panelWidth = Self.defaultPanelWidth
        case .maxHistoryItemCount:
            maxHistoryItemCount = Self.defaultHistoryItemCount
        case .showsMenuBarIcon:
            showsMenuBarIcon = Self.defaultShowsMenuBarIcon
        case .backgroundStyle:
            backgroundStyle = Self.defaultBackgroundStyle
        case .backgroundColor:
            backgroundColor = Self.defaultBackgroundColor
        case .backgroundOpacity:
            backgroundOpacity = Self.defaultBackgroundOpacity
        case .onlyAppearsWhenTyping:
            onlyAppearsWhenTyping = Self.defaultOnlyAppearsWhenTyping
        case .quickPasteEnabled:
            quickPasteEnabled = Self.defaultQuickPasteEnabled
        case .quickPasteModifiers:
            quickPasteModifiers = Self.defaultQuickPasteModifiers
        }
    }

    private static let defaultPanelWidth = 400.0
    static let minPanelWidth = 320.0
    static let maxPanelWidth = 720.0
    private static let defaultHistoryItemCount = 30
    static let minHistoryItemCount = 5
    static let maxHistoryItemCount = 200
    static let defaultSearchShortcut = KeyboardShortcut.defaultSearch
    static let defaultSearchShortcutEnabled = false
    static let defaultQuickPasteModifiers: UInt32 = 0
    static let defaultPersistsHistoryAfterRestart = true
    static let defaultShowsMenuBarIcon = true
    static let defaultBackgroundStyle = ClipboardBackgroundStyle.frostedGlass
    static let defaultBackgroundOpacity = 0.86
    static let defaultBackgroundColor = NSColor(calibratedRed: 0.12, green: 0.12, blue: 0.14, alpha: 1)
    static let defaultOnlyAppearsWhenTyping = true
    static let defaultQuickPasteEnabled = true

    private static func clampedPanelWidth(_ width: Double) -> Double {
        min(max(width, minPanelWidth), maxPanelWidth)
    }

    private static func clampedHistoryItemCount(_ count: Int) -> Int {
        min(max(count, minHistoryItemCount), maxHistoryItemCount)
    }

    private static func clampedOpacity(_ opacity: Double) -> Double {
        min(max(opacity, 0), 1)
    }
}

private extension NSColor {
    func isClose(to other: NSColor) -> Bool {
        let lhs = usingColorSpace(.deviceRGB) ?? self
        let rhs = other.usingColorSpace(.deviceRGB) ?? other
        return abs(lhs.redComponent - rhs.redComponent) < 0.001
            && abs(lhs.greenComponent - rhs.greenComponent) < 0.001
            && abs(lhs.blueComponent - rhs.blueComponent) < 0.001
    }
}
