import AppKit
import ApplicationServices

enum PasteController {
    @discardableResult
    static func copy(_ text: String) -> Bool {
        ClipboardLogger.log(
            "Writing item to NSPasteboard.general: chars=\(text.count), preview=\"\(ClipboardLogger.preview(text))\""
        )
        let pasteboard = NSPasteboard.general
        pasteboard.clearContents()
        let copied = pasteboard.setString(text, forType: .string)
        ClipboardLogger.log("NSPasteboard.general write \(copied ? "succeeded" : "failed").")
        return copied
    }

    static func fakeCommandV(to application: NSRunningApplication?) {
        ClipboardLogger.log("Starting sequential fake paste attempts for target=\(describe(application)).")

        let targetIsAlreadyActive = application?.isActive == true
        if !targetIsAlreadyActive, let application, !application.isTerminated {
            application.activate(options: [.activateIgnoringOtherApps])
        }

        let focusDelay: TimeInterval = targetIsAlreadyActive ? 0.02 : 0.08
        DispatchQueue.main.asyncAfter(deadline: .now() + focusDelay) {
            if let application, !application.isTerminated, !application.isActive {
                application.activate(options: [.activateIgnoringOtherApps])
            }
            ClipboardLogger.log("Restored target focus before paste attempts: \(describe(application)).")

            let attempts: [PasteAttempt] = [
                ("Maccy-style CGEvent Command-V", postMaccyStyleCommandV),
                ("System Events key-code Command-V", runSystemEventsKeyCodePaste),
                ("System Events keystroke Command-V", runSystemEventsKeystrokePaste),
                ("System Events menu Paste", runSystemEventsMenuPaste),
                ("Accessibility target Edit > Paste menu", {
                    performAccessibilityMenuPaste(in: application)
                }),
                ("CGEvent Command-V flags through session tap", {
                    postCommandVWithFlags(sourceID: .combinedSessionState, tap: .cgSessionEventTap)
                }),
                ("CGEvent modifier sequence through session tap", {
                    postCommandVWithModifierEvents(sourceID: .combinedSessionState, tap: .cgSessionEventTap)
                }),
                ("CGEvent Command-V flags through HID tap", {
                    postCommandVWithFlags(sourceID: .hidSystemState, tap: .cghidEventTap)
                }),
                ("CGEvent modifier sequence through HID tap", {
                    postCommandVWithModifierEvents(sourceID: .hidSystemState, tap: .cghidEventTap)
                }),
                ("PID-targeted CGEvent Command-V flags", {
                    guard let application, !application.isTerminated else {
                        ClipboardLogger.log("PID-targeted CGEvent Command-V flags failed: no target app.")
                        return false
                    }
                    return postCommandVWithFlags(
                        sourceID: .combinedSessionState,
                        pid: application.processIdentifier
                    )
                }),
                ("PID-targeted CGEvent modifier sequence", {
                    guard let application, !application.isTerminated else {
                        ClipboardLogger.log("PID-targeted CGEvent modifier sequence failed: no target app.")
                        return false
                    }
                    return postCommandVWithModifierEvents(
                        sourceID: .combinedSessionState,
                        pid: application.processIdentifier
                    )
                })
            ]
            runPasteAttempts(attempts, at: 0)
        }
    }

    private typealias PasteAttempt = (name: String, action: () -> Bool)

    private static func runPasteAttempts(_ attempts: [PasteAttempt], at index: Int) {
        guard attempts.indices.contains(index) else {
            ClipboardLogger.log("All fake paste methods failed.")
            return
        }

        let attempt = attempts[index]
        ClipboardLogger.log("Trying paste method: \(attempt.name).")
        let worked = attempt.action()
        ClipboardLogger.log(
            "Paste method \(worked ? "thinks it worked" : "thinks it failed"): \(attempt.name)."
        )

        if worked {
            ClipboardLogger.log("Stopping paste fallbacks after successful method: \(attempt.name).")
            return
        }

        DispatchQueue.main.asyncAfter(deadline: .now() + 0.12) {
            runPasteAttempts(attempts, at: index + 1)
        }
    }

    private static func runSystemEventsKeyCodePaste() -> Bool {
        let source = """
        tell application "System Events"
            key code 9 using {command down}
        end tell
        """
        return runAppleScript(source, label: "System Events key-code Command-V")
    }

    private static func runSystemEventsKeystrokePaste() -> Bool {
        let source = """
        tell application "System Events"
            keystroke "v" using command down
        end tell
        """
        return runAppleScript(source, label: "System Events keystroke Command-V")
    }

    private static func runSystemEventsMenuPaste() -> Bool {
        let source = """
        tell application "System Events"
            tell (first process whose frontmost is true)
                click menu item "Paste" of menu "Edit" of menu bar 1
            end tell
        end tell
        """
        return runAppleScript(source, label: "System Events menu Paste")
    }

    private static func runAppleScript(_ source: String, label: String) -> Bool {
        guard let script = NSAppleScript(source: source) else {
            ClipboardLogger.log("\(label) could not be created.")
            return false
        }

        var errorInfo: NSDictionary?
        script.executeAndReturnError(&errorInfo)
        if let errorInfo {
            ClipboardLogger.log("\(label) failed: \(errorInfo)")
            return false
        }

        return true
    }

    private static func performAccessibilityMenuPaste(in application: NSRunningApplication?) -> Bool {
        guard Accessibility.isTrusted else {
            ClipboardLogger.log("Accessibility permission is required to press the Paste menu item.")
            return false
        }

        guard let application, !application.isTerminated else {
            ClipboardLogger.log("No target application is available for Accessibility menu Paste.")
            return false
        }

        let appElement = AXUIElementCreateApplication(application.processIdentifier)
        guard let menuBar = accessibilityElementAttribute(kAXMenuBarAttribute as CFString, from: appElement) else {
            ClipboardLogger.log("Target application menu bar was unavailable.")
            return false
        }

        if let editMenu = findAccessibilityElement(titled: "Edit", in: menuBar, maxDepth: 4) {
            AXUIElementPerformAction(editMenu, kAXPressAction as CFString)
        }

        guard let pasteItem = findAccessibilityElement(titled: "Paste", in: menuBar, maxDepth: 8) else {
            ClipboardLogger.log("Target application Paste menu item was unavailable.")
            return false
        }

        let result = AXUIElementPerformAction(pasteItem, kAXPressAction as CFString)
        if result != .success {
            ClipboardLogger.log("Pressing target application Paste menu item failed: \(result.rawValue).")
            return false
        }

        return true
    }

    private static func postMaccyStyleCommandV() -> Bool {
        guard Accessibility.isTrusted else {
            ClipboardLogger.log("Accessibility permission is required to post Maccy-style Command-V events.")
            return false
        }

        let commandWithLeftRightModifierFlag = CGEventFlags(
            rawValue: CGEventFlags.maskCommand.rawValue | 0x000008
        )
        let source = CGEventSource(stateID: .combinedSessionState)
        source?.setLocalEventsFilterDuringSuppressionState(
            [.permitLocalMouseEvents, .permitSystemDefinedEvents],
            state: .eventSuppressionStateSuppressionInterval
        )

        let vKeyCode: CGKeyCode = 9
        let vDown = CGEvent(keyboardEventSource: source, virtualKey: vKeyCode, keyDown: true)
        let vUp = CGEvent(keyboardEventSource: source, virtualKey: vKeyCode, keyDown: false)

        guard let vDown, let vUp else {
            ClipboardLogger.log("Maccy-style CGEvent Command-V failed: event creation failed.")
            return false
        }

        vDown.flags = commandWithLeftRightModifierFlag
        vUp.flags = commandWithLeftRightModifierFlag
        vDown.post(tap: .cgSessionEventTap)
        vUp.post(tap: .cgSessionEventTap)
        return true
    }

    private static func postCommandVWithFlags(sourceID: CGEventSourceStateID, tap: CGEventTapLocation) -> Bool {
        guard Accessibility.isTrusted else {
            ClipboardLogger.log("Accessibility permission is required to post Command-V events.")
            return false
        }

        let source = CGEventSource(stateID: sourceID)
        let vKeyCode: CGKeyCode = 9

        let vDown = CGEvent(keyboardEventSource: source, virtualKey: vKeyCode, keyDown: true)
        vDown?.flags = .maskCommand

        let vUp = CGEvent(keyboardEventSource: source, virtualKey: vKeyCode, keyDown: false)
        vUp?.flags = .maskCommand

        guard vDown != nil, vUp != nil else {
            ClipboardLogger.log("CGEvent Command-V flags failed: event creation failed.")
            return false
        }

        [vDown, vUp].forEach { event in
            event?.post(tap: tap)
        }
        return true
    }

    private static func postCommandVWithFlags(sourceID: CGEventSourceStateID, pid: pid_t) -> Bool {
        guard Accessibility.isTrusted else {
            ClipboardLogger.log("Accessibility permission is required to post Command-V events.")
            return false
        }

        let source = CGEventSource(stateID: sourceID)
        let vKeyCode: CGKeyCode = 9

        let vDown = CGEvent(keyboardEventSource: source, virtualKey: vKeyCode, keyDown: true)
        vDown?.flags = .maskCommand

        let vUp = CGEvent(keyboardEventSource: source, virtualKey: vKeyCode, keyDown: false)
        vUp?.flags = .maskCommand

        guard vDown != nil, vUp != nil else {
            ClipboardLogger.log("PID-targeted CGEvent Command-V flags failed: event creation failed.")
            return false
        }

        [vDown, vUp].forEach { event in
            event?.postToPid(pid)
        }
        return true
    }

    private static func postCommandVWithModifierEvents(sourceID: CGEventSourceStateID, tap: CGEventTapLocation) -> Bool {
        guard Accessibility.isTrusted else {
            ClipboardLogger.log("Accessibility permission is required to post Command-V events.")
            return false
        }

        let source = CGEventSource(stateID: sourceID)
        return postModifierCommandVEvents(source: source) { event in
            event.post(tap: tap)
        }
    }

    private static func postCommandVWithModifierEvents(sourceID: CGEventSourceStateID, pid: pid_t) -> Bool {
        guard Accessibility.isTrusted else {
            ClipboardLogger.log("Accessibility permission is required to post Command-V events.")
            return false
        }

        let source = CGEventSource(stateID: sourceID)
        return postModifierCommandVEvents(source: source) { event in
            event.postToPid(pid)
        }
    }

    private static func postModifierCommandVEvents(
        source: CGEventSource?,
        post: (CGEvent) -> Void
    ) -> Bool {
        let commandKeyCode: CGKeyCode = 55
        let vKeyCode: CGKeyCode = 9

        let commandDown = CGEvent(keyboardEventSource: source, virtualKey: commandKeyCode, keyDown: true)
        commandDown?.flags = .maskCommand

        let vDown = CGEvent(keyboardEventSource: source, virtualKey: vKeyCode, keyDown: true)
        vDown?.flags = .maskCommand

        let vUp = CGEvent(keyboardEventSource: source, virtualKey: vKeyCode, keyDown: false)
        vUp?.flags = .maskCommand

        let commandUp = CGEvent(keyboardEventSource: source, virtualKey: commandKeyCode, keyDown: false)
        commandUp?.flags = []

        guard commandDown != nil, vDown != nil, vUp != nil, commandUp != nil else {
            ClipboardLogger.log("CGEvent modifier sequence failed: event creation failed.")
            return false
        }

        [commandDown, vDown, vUp, commandUp].forEach { event in
            guard let event else { return }
            post(event)
        }
        return true
    }

    private static func accessibilityElementAttribute(
        _ attribute: CFString,
        from element: AXUIElement
    ) -> AXUIElement? {
        var object: CFTypeRef?
        guard AXUIElementCopyAttributeValue(element, attribute, &object) == .success,
              let object,
              CFGetTypeID(object) == AXUIElementGetTypeID() else {
            return nil
        }

        return (object as! AXUIElement)
    }

    private static func accessibilityChildren(of element: AXUIElement) -> [AXUIElement] {
        var object: CFTypeRef?
        guard AXUIElementCopyAttributeValue(
            element,
            kAXChildrenAttribute as CFString,
            &object
        ) == .success,
        let children = object as? [AXUIElement] else {
            return []
        }

        return children
    }

    private static func accessibilityTitle(of element: AXUIElement) -> String? {
        var object: CFTypeRef?
        guard AXUIElementCopyAttributeValue(
            element,
            kAXTitleAttribute as CFString,
            &object
        ) == .success else {
            return nil
        }

        return object as? String
    }

    private static func findAccessibilityElement(
        titled title: String,
        in element: AXUIElement,
        maxDepth: Int
    ) -> AXUIElement? {
        guard maxDepth >= 0 else { return nil }

        if accessibilityTitle(of: element) == title {
            return element
        }

        for child in accessibilityChildren(of: element) {
            if let match = findAccessibilityElement(titled: title, in: child, maxDepth: maxDepth - 1) {
                return match
            }
        }

        return nil
    }

    private static func describe(_ application: NSRunningApplication?) -> String {
        guard let application else { return "none" }

        let name = application.localizedName ?? "unknown"
        let bundle = application.bundleIdentifier ?? "unknown-bundle"
        return "\(name) [\(bundle)] pid=\(application.processIdentifier)"
    }
}
