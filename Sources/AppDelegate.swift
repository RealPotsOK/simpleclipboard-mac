import AppKit

final class AppDelegate: NSObject, NSApplicationDelegate {
    private let preferences = ClipboardPreferences.shared
    private let store = ClipboardStore()
    private let loginItemManager = LoginItemManager()
    private var hotKeyController: HotKeyController?
    private var panelController: ClipboardPanelController?
    private var settingsWindowController: SettingsWindowController?
    private var statusItem: NSStatusItem?
    private var sourceApplication: NSRunningApplication?
    private var lastTargetApplication: NSRunningApplication?
    private var lastShowShortcutAt: Date?

    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.accessory)
        lastTargetApplication = currentTargetApplication()
        if let lastTargetApplication {
            CaretLocator.prepareAccessibility(for: lastTargetApplication)
        }

        ClipboardLogger.log(
            "App launched: bundle=\(Bundle.main.bundlePath), devLogging=\(ClipboardLogger.isDevLoggingEnabled), accessibilityTrusted=\(Accessibility.isTrusted)."
        )

        Accessibility.requestIfNeeded()
        if !Accessibility.isTrusted {
            ClipboardLogger.log(
                "Accessibility is not trusted for this Clipboard app build. Grant the exact app at \(Bundle.main.bundlePath), then quit and restart Clipboard."
            )
        }

        panelController = ClipboardPanelController(store: store)
        panelController?.delegate = self

        hotKeyController = HotKeyController(
            searchShortcutEnabled: preferences.searchShortcutEnabled,
            searchShortcut: preferences.searchShortcut
        ) { [weak self] action in
            DispatchQueue.main.async {
                if let quickPasteIndex = action.quickPasteIndex {
                    self?.handleQuickPaste(index: quickPasteIndex)
                } else if action == .showClipboard {
                    self?.handleShowClipboardShortcut()
                } else if action == .searchClipboard {
                    self?.handleSearchClipboardShortcut()
                }
            }
        }

        setupStatusItem()
        observeActiveApplications()
        observePreferences()
        store.start()
        enableLaunchAtLoginOnFirstLaunch()
    }

    func applicationWillTerminate(_ notification: Notification) {
        store.stop()
    }

    private func handleShowClipboardShortcut() {
        ClipboardLogger.log("Handling show clipboard shortcut.")
        guard let panelController else { return }

        if panelController.isVisible {
            if !preferences.searchShortcutEnabled,
               let lastShowShortcutAt,
                Date().timeIntervalSince(lastShowShortcutAt) <= Self.doublePressInterval {
                self.lastShowShortcutAt = nil
                ClipboardLogger.log("Clipboard panel already visible; double-press focusing search.")
                panelController.focusSearch()
                return
            }

            ClipboardLogger.log("Clipboard panel already visible; hiding panel.")
            panelController.hide()
            lastShowShortcutAt = nil
            return
        }

        if showPanel(mode: .history) {
            lastShowShortcutAt = Date()
        } else {
            lastShowShortcutAt = nil
        }
    }

    private func handleSearchClipboardShortcut() {
        ClipboardLogger.log("Handling search clipboard shortcut.")
        if panelController?.isVisible == true {
            panelController?.focusSearch()
            return
        }

        _ = showPanel(mode: .search)
    }

    private func handleQuickPaste(index: Int) {
        guard panelController?.isVisible == true else { return }
        panelController?.chooseVisibleItem(at: index)
    }

    private func showPanel(mode: ClipboardPanelMode) -> Bool {
        store.refreshFromPasteboard()
        let caretTarget = CaretLocator.currentTarget()
        ClipboardLogger.log(
            "Attempting to show panel: mode=\(mode.logName), itemCount=\(store.items.count), onlyAppearsWhenTyping=\(preferences.onlyAppearsWhenTyping), accessibilityTrusted=\(Accessibility.isTrusted), caretTarget=\(Self.describe(caretTarget))."
        )

        if preferences.onlyAppearsWhenTyping,
           Accessibility.isTrusted,
           caretTarget?.isTypingField != true {
            ClipboardLogger.log("Panel show blocked because onlyAppearsWhenTyping is enabled and no typing field is focused.")
            return false
        }

        if let pid = caretTarget?.processIdentifier,
           let caretApplication = NSRunningApplication(processIdentifier: pid),
           !isThisApp(caretApplication) {
            sourceApplication = caretApplication
            lastTargetApplication = caretApplication
        } else {
            sourceApplication = currentTargetApplication()
        }
        panelController?.show(near: caretTarget?.rect, mode: mode)
        ClipboardLogger.log("Clipboard panel shown.")
        configureQuickPasteHotKeys(isPanelVisible: true)
        return true
    }

    private func configureQuickPasteHotKeys(isPanelVisible: Bool) {
        hotKeyController?.setQuickPaste(
            enabled: isPanelVisible && preferences.quickPasteEnabled,
            modifiers: preferences.quickPasteModifiers
        )
    }

    private func setupStatusItem() {
        guard preferences.showsMenuBarIcon else {
            removeStatusItem()
            return
        }

        if statusItem != nil {
            refreshStatusMenu()
            return
        }

        let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        if let button = item.button {
            if let image = NSImage(systemSymbolName: "doc.on.clipboard", accessibilityDescription: "Clipboard") {
                image.isTemplate = true
                button.image = image
            } else {
                button.title = "Clip"
            }
        }

        item.menu = makeStatusMenu()
        statusItem = item
    }

    private func makeStatusMenu() -> NSMenu {
        let menu = NSMenu()

        let showItem = NSMenuItem(title: "Show Clipboard", action: #selector(showClipboardFromMenu), keyEquivalent: "")
        showItem.target = self
        menu.addItem(showItem)

        let searchItem = NSMenuItem(title: "Search Clipboard", action: #selector(searchClipboardFromMenu), keyEquivalent: "")
        searchItem.target = self
        menu.addItem(searchItem)

        let clearItem = NSMenuItem(title: "Clear History", action: #selector(clearHistory), keyEquivalent: "")
        clearItem.target = self
        menu.addItem(clearItem)

        menu.addItem(.separator())

        let settingsItem = NSMenuItem(title: "Settings...", action: #selector(openSettings), keyEquivalent: ",")
        settingsItem.target = self
        menu.addItem(settingsItem)

        menu.addItem(.separator())

        let launchItem = NSMenuItem(title: launchAtLoginTitle(), action: #selector(toggleLaunchAtLogin), keyEquivalent: "")
        launchItem.target = self
        launchItem.state = loginItemManager.isEnabled ? .on : .off
        menu.addItem(launchItem)

        let accessItem = NSMenuItem(title: "Open Accessibility Settings", action: #selector(openAccessibilitySettings), keyEquivalent: "")
        accessItem.target = self
        menu.addItem(accessItem)

        let automationItem = NSMenuItem(title: "Open Automation Settings", action: #selector(openAutomationSettings), keyEquivalent: "")
        automationItem.target = self
        menu.addItem(automationItem)

        menu.addItem(.separator())

        let quitItem = NSMenuItem(title: "Quit Clipboard", action: #selector(quit), keyEquivalent: "q")
        quitItem.target = self
        menu.addItem(quitItem)

        return menu
    }

    private func refreshStatusMenu() {
        statusItem?.menu = makeStatusMenu()
    }

    private func removeStatusItem() {
        if let statusItem {
            NSStatusBar.system.removeStatusItem(statusItem)
            self.statusItem = nil
        }
    }

    private func observeActiveApplications() {
        NSWorkspace.shared.notificationCenter.addObserver(
            self,
            selector: #selector(activeApplicationChanged),
            name: NSWorkspace.didActivateApplicationNotification,
            object: nil
        )
    }

    private func observePreferences() {
        NotificationCenter.default.addObserver(
            self,
            selector: #selector(preferencesChanged),
            name: ClipboardPreferences.didChangeNotification,
            object: preferences
        )
    }

    private func currentTargetApplication() -> NSRunningApplication? {
        guard let frontmost = NSWorkspace.shared.frontmostApplication else {
            return lastTargetApplication
        }

        if isThisApp(frontmost) {
            return lastTargetApplication
        }

        lastTargetApplication = frontmost
        return frontmost
    }

    private func isThisApp(_ application: NSRunningApplication) -> Bool {
        application.bundleIdentifier == Bundle.main.bundleIdentifier
            || application.processIdentifier == ProcessInfo.processInfo.processIdentifier
    }

    private func enableLaunchAtLoginOnFirstLaunch() {
        guard !preferences.hasConfiguredLaunchAtLogin else {
            refreshStatusMenu()
            return
        }

        do {
            try loginItemManager.enable()
            preferences.markLaunchAtLoginConfigured()
        } catch {
            NSLog("Clipboard: failed to enable launch at login: \(error.localizedDescription)")
        }
        refreshStatusMenu()
    }

    private func launchAtLoginTitle() -> String {
        switch loginItemManager.statusDescription {
        case .enabled:
            return "Launch at Login"
        case .requiresApproval:
            return "Launch at Login Needs Approval"
        case .unsupported:
            return "Launch at Login Unsupported"
        case .disabled:
            return "Launch at Login"
        }
    }

    @objc private func showClipboardFromMenu() {
        _ = showPanel(mode: .history)
    }

    @objc private func searchClipboardFromMenu() {
        handleSearchClipboardShortcut()
    }

    @objc private func activeApplicationChanged(_ notification: Notification) {
        guard let application = notification.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication,
              !isThisApp(application) else {
            return
        }
        lastTargetApplication = application
        CaretLocator.prepareAccessibility(for: application)
    }

    @objc private func clearHistory() {
        store.clear()
    }

    @objc private func openSettings() {
        if settingsWindowController == nil {
            settingsWindowController = SettingsWindowController(preferences: preferences)
        }
        settingsWindowController?.showWindow(nil)
    }

    @objc private func toggleLaunchAtLogin() {
        preferences.markLaunchAtLoginConfigured()
        do {
            if loginItemManager.isEnabled {
                try loginItemManager.disable()
            } else {
                try loginItemManager.enable()
            }
        } catch {
            NSAlert(error: error).runModal()
        }
        refreshStatusMenu()
    }

    @objc private func openAccessibilitySettings() {
        Accessibility.openSettings()
    }

    @objc private func openAutomationSettings() {
        Accessibility.openAutomationSettings()
    }

    @objc private func preferencesChanged() {
        hotKeyController?.setSearchShortcut(
            enabled: preferences.searchShortcutEnabled,
            shortcut: preferences.searchShortcut
        )
        configureQuickPasteHotKeys(isPanelVisible: panelController?.isVisible == true)
        if preferences.showsMenuBarIcon {
            setupStatusItem()
        } else {
            removeStatusItem()
        }
    }

    @objc private func quit() {
        NSApp.terminate(nil)
    }

    private static let doublePressInterval: TimeInterval = 0.55
}

extension AppDelegate: ClipboardPanelControllerDelegate {
    func clipboardPanelController(_ controller: ClipboardPanelController, didChoose item: ClipboardItem) {
        let pasteTarget = sourceApplication
        ClipboardLogger.log(
            "Paste requested from history item: target=\(Self.describe(pasteTarget)), chars=\(item.text.count), preview=\"\(ClipboardLogger.preview(item.text))\""
        )
        controller.hide()

        if !store.copyToPasteboardWithoutRecording(item.text) {
            ClipboardLogger.log("Paste request stopped before fake paste attempts because system clipboard write failed.")
            return
        }

        PasteController.fakeCommandV(to: pasteTarget)
    }

    func clipboardPanelControllerDidHide(_ controller: ClipboardPanelController) {
        configureQuickPasteHotKeys(isPanelVisible: false)
    }

    private static func describe(_ application: NSRunningApplication?) -> String {
        guard let application else { return "none" }

        let name = application.localizedName ?? "unknown"
        let bundle = application.bundleIdentifier ?? "unknown-bundle"
        return "\(name) [\(bundle)] pid=\(application.processIdentifier)"
    }

    private static func describe(_ target: CaretTarget?) -> String {
        guard let target else { return "none" }

        return "typing=\(target.isTypingField), pid=\(target.processIdentifier.map(String.init) ?? "none"), rect=\(target.rect)"
    }
}

private extension ClipboardPanelMode {
    var logName: String {
        switch self {
        case .history:
            return "history"
        case .search:
            return "search"
        }
    }
}
