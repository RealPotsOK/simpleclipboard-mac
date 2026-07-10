import AppKit
import ApplicationServices

struct CaretTarget {
    let rect: CGRect
    let isTypingField: Bool
    let processIdentifier: pid_t?
}

enum CaretLocator {
    static func currentCaretRect() -> CGRect? {
        currentTarget()?.rect
    }

    static func prepareAccessibility(for application: NSRunningApplication) {
        guard Accessibility.isTrusted, !application.isTerminated else { return }

        let applicationElement = AXUIElementCreateApplication(application.processIdentifier)
        let error = enableManualAccessibility(for: applicationElement)
        if error != .success, error != .attributeUnsupported {
            ClipboardLogger.log(
                "Could not prepare accessibility for \(application.localizedName ?? "unknown") pid=\(application.processIdentifier): error=\(error.rawValue)."
            )
        }
    }

    static func currentTarget() -> CaretTarget? {
        guard Accessibility.isTrusted else { return nil }

        guard let context = focusedContext() else { return nil }

        let focusedElement = deepestFocusedElement(startingAt: context.element)
        let textInputElement = textInputElement(startingAt: focusedElement)
        let targetElement = textInputElement ?? focusedElement
        let selectedRange = selectedTextRange(in: targetElement)
        let processIdentifier = processIdentifier(for: targetElement) ?? context.processIdentifier

        if var caretRange = selectedRange {
            caretRange.length = 0
            if let bounds = caretBounds(for: caretRange, in: targetElement) {
                return CaretTarget(
                    rect: convertAccessibilityRectToAppKit(bounds),
                    isTypingField: true,
                    processIdentifier: processIdentifier
                )
            }
        }

        if let selectedRange,
           selectedRange.length > 0,
           let bounds = boundsForRange(selectedRange, in: targetElement) {
            return CaretTarget(
                rect: convertAccessibilityRectToAppKit(bounds),
                isTypingField: true,
                processIdentifier: processIdentifier
            )
        }

        if let focusedRect = firstAvailableRect(startingAt: targetElement) {
            return CaretTarget(
                rect: convertAccessibilityRectToAppKit(focusedRect),
                isTypingField: textInputElement != nil,
                processIdentifier: processIdentifier
            )
        }

        ClipboardLogger.log(
            "Caret locator found focus but no usable bounds: app=\(context.applicationName), role=\(roleDescription(for: focusedElement)), typingElement=\(textInputElement != nil)."
        )
        return nil
    }

    private struct FocusedContext {
        let element: AXUIElement
        let processIdentifier: pid_t
        let applicationName: String
    }

    private static func focusedContext() -> FocusedContext? {
        let frontmostApplication = NSWorkspace.shared.frontmostApplication
        let applicationElement = frontmostApplication.map {
            AXUIElementCreateApplication($0.processIdentifier)
        }

        let manualAccessibilityError = applicationElement.map(enableManualAccessibility)

        func readFocusedElements() -> (
            systemElement: AXUIElement?,
            systemError: AXError,
            applicationElement: AXUIElement?,
            applicationError: AXError?
        ) {
            let systemResult = uiElementAttribute(
                kAXFocusedUIElementAttribute as CFString,
                from: AXUIElementCreateSystemWide()
            )
            let applicationResult = applicationElement.map {
                uiElementAttribute(kAXFocusedUIElementAttribute as CFString, from: $0)
            }
            return (
                systemResult.element,
                systemResult.error,
                applicationResult?.element,
                applicationResult?.error
            )
        }

        var focused = readFocusedElements()
        if focused.systemElement == nil,
           focused.applicationElement == nil,
           manualAccessibilityError == .success {
            for _ in 0..<2 {
                Thread.sleep(forTimeInterval: 0.025)
                focused = readFocusedElements()
                if focused.systemElement != nil || focused.applicationElement != nil {
                    break
                }
            }
        }

        guard let focusedElement = focused.applicationElement ?? focused.systemElement else {
            let appName = frontmostApplication?.localizedName ?? "unknown"
            let pid = frontmostApplication?.processIdentifier ?? 0
            ClipboardLogger.log(
                "Caret locator could not read focused element: app=\(appName) pid=\(pid), systemError=\(focused.systemError.rawValue), appError=\(focused.applicationError?.rawValue.description ?? "none"), manualAccessibilityError=\(manualAccessibilityError?.rawValue.description ?? "none")."
            )
            return nil
        }

        let pid = processIdentifier(for: focusedElement)
            ?? frontmostApplication?.processIdentifier
            ?? 0
        return FocusedContext(
            element: focusedElement,
            processIdentifier: pid,
            applicationName: frontmostApplication?.localizedName ?? "unknown"
        )
    }

    private static func enableManualAccessibility(for applicationElement: AXUIElement) -> AXError {
        // Electron apps can withhold their web accessibility tree until an
        // assistive client explicitly asks for it.
        AXUIElementSetAttributeValue(
            applicationElement,
            "AXManualAccessibility" as CFString,
            kCFBooleanTrue
        )
    }

    private static func deepestFocusedElement(startingAt element: AXUIElement) -> AXUIElement {
        var current = element

        for _ in 0..<6 {
            let next = uiElementAttribute(
                kAXFocusedUIElementAttribute as CFString,
                from: current
            ).element
            guard let next, !CFEqual(current, next) else { break }
            current = next
        }

        return current
    }

    private static func textInputElement(startingAt element: AXUIElement) -> AXUIElement? {
        if isTextInputElement(element) {
            return element
        }

        for attribute in ["AXEditableAncestor", "AXHighestEditableAncestor"] {
            if let ancestor = uiElementAttribute(attribute as CFString, from: element).element,
               isTextInputElement(ancestor) {
                return ancestor
            }
        }

        var ancestor = element
        for _ in 0..<8 {
            guard let parent = uiElementAttribute(
                kAXParentAttribute as CFString,
                from: ancestor
            ).element,
            !CFEqual(ancestor, parent) else {
                break
            }

            if isTextInputElement(parent) {
                return parent
            }
            ancestor = parent
        }

        return nil
    }

    private static func uiElementAttribute(
        _ attribute: CFString,
        from element: AXUIElement
    ) -> (element: AXUIElement?, error: AXError) {
        var object: CFTypeRef?
        let error = AXUIElementCopyAttributeValue(element, attribute, &object)
        guard error == .success,
              let object,
              CFGetTypeID(object) == AXUIElementGetTypeID() else {
            return (nil, error)
        }

        return ((object as! AXUIElement), error)
    }

    private static func selectedTextRange(in element: AXUIElement) -> CFRange? {
        var selectedRangeObject: CFTypeRef?
        guard AXUIElementCopyAttributeValue(
            element,
            kAXSelectedTextRangeAttribute as CFString,
            &selectedRangeObject
        ) == .success else {
            return nil
        }

        guard let selectedRangeObject,
              CFGetTypeID(selectedRangeObject) == AXValueGetTypeID() else {
            return nil
        }

        let selectedRangeValue = selectedRangeObject as! AXValue
        guard AXValueGetType(selectedRangeValue) == .cfRange else { return nil }

        var range = CFRange()
        guard AXValueGetValue(selectedRangeValue, .cfRange, &range) else { return nil }
        return range
    }

    private static func boundsForRange(_ range: CFRange, in element: AXUIElement) -> CGRect? {
        var mutableRange = range
        guard let rangeValue = AXValueCreate(.cfRange, &mutableRange) else { return nil }

        var boundsObject: CFTypeRef?
        guard AXUIElementCopyParameterizedAttributeValue(
            element,
            kAXBoundsForRangeParameterizedAttribute as CFString,
            rangeValue,
            &boundsObject
        ) == .success else {
            return nil
        }

        guard let boundsObject,
              CFGetTypeID(boundsObject) == AXValueGetTypeID() else {
            return nil
        }

        let boundsValue = boundsObject as! AXValue
        guard AXValueGetType(boundsValue) == .cgRect else { return nil }

        var rect = CGRect.zero
        guard AXValueGetValue(boundsValue, .cgRect, &rect), isUsableBounds(rect) else { return nil }
        return rect
    }

    private static func caretBounds(for range: CFRange, in element: AXUIElement) -> CGRect? {
        if let bounds = boundsForRange(range, in: element) {
            return bounds
        }

        guard range.location >= 0,
              let characterCount = integerAttribute(
                kAXNumberOfCharactersAttribute as CFString,
                from: element
              ) else {
            return nil
        }

        if range.location < characterCount,
           let nextCharacterBounds = boundsForRange(
            CFRange(location: range.location, length: 1),
            in: element
           ) {
            return CGRect(
                x: nextCharacterBounds.minX,
                y: nextCharacterBounds.minY,
                width: 1,
                height: nextCharacterBounds.height
            )
        }

        if range.location > 0,
           let previousCharacterBounds = boundsForRange(
            CFRange(location: range.location - 1, length: 1),
            in: element
           ) {
            return CGRect(
                x: previousCharacterBounds.maxX,
                y: previousCharacterBounds.minY,
                width: 1,
                height: previousCharacterBounds.height
            )
        }

        return nil
    }

    private static func isUsableBounds(_ rect: CGRect) -> Bool {
        !rect.isNull
            && rect.minX.isFinite
            && rect.minY.isFinite
            && rect.width.isFinite
            && rect.height.isFinite
            && rect.width >= 0
            && rect.height > 0
    }

    private static func focusedElementRect(_ element: AXUIElement) -> CGRect? {
        var positionObject: CFTypeRef?
        var sizeObject: CFTypeRef?

        guard AXUIElementCopyAttributeValue(
            element,
            kAXPositionAttribute as CFString,
            &positionObject
        ) == .success,
        AXUIElementCopyAttributeValue(
            element,
            kAXSizeAttribute as CFString,
            &sizeObject
        ) == .success,
        let positionObject,
        let sizeObject,
        CFGetTypeID(positionObject) == AXValueGetTypeID(),
        CFGetTypeID(sizeObject) == AXValueGetTypeID() else {
            return nil
        }

        let positionValue = positionObject as! AXValue
        let sizeValue = sizeObject as! AXValue

        var position = CGPoint.zero
        var size = CGSize.zero
        guard AXValueGetValue(positionValue, .cgPoint, &position),
              AXValueGetValue(sizeValue, .cgSize, &size),
              size.width > 0,
              size.height > 0 else {
            return nil
        }

        return CGRect(origin: position, size: size)
    }

    private static func firstAvailableRect(startingAt element: AXUIElement) -> CGRect? {
        var current = element

        for _ in 0..<5 {
            if let rect = focusedElementRect(current) {
                return rect
            }

            guard let parent = uiElementAttribute(
                kAXParentAttribute as CFString,
                from: current
            ).element,
            !CFEqual(current, parent) else {
                break
            }
            current = parent
        }

        return nil
    }

    private static func isTextInputElement(_ element: AXUIElement) -> Bool {
        let role = stringAttribute(kAXRoleAttribute as CFString, from: element)
        let subrole = stringAttribute(kAXSubroleAttribute as CFString, from: element)

        if role == (kAXTextFieldRole as String)
            || role == (kAXTextAreaRole as String)
            || role == (kAXComboBoxRole as String)
            || subrole == (kAXSearchFieldSubrole as String) {
            return true
        }

        if booleanAttribute(kAXIsEditableAttribute as CFString, from: element) == true {
            return true
        }

        return selectedTextRange(in: element) != nil
    }

    private static func booleanAttribute(_ attribute: CFString, from element: AXUIElement) -> Bool? {
        var object: CFTypeRef?
        guard AXUIElementCopyAttributeValue(element, attribute, &object) == .success,
              let object,
              CFGetTypeID(object) == CFBooleanGetTypeID() else {
            return nil
        }

        return CFBooleanGetValue((object as! CFBoolean))
    }

    private static func integerAttribute(_ attribute: CFString, from element: AXUIElement) -> Int? {
        var object: CFTypeRef?
        guard AXUIElementCopyAttributeValue(element, attribute, &object) == .success,
              let number = object as? NSNumber else {
            return nil
        }

        return number.intValue
    }

    private static func stringAttribute(_ attribute: CFString, from element: AXUIElement) -> String? {
        var object: CFTypeRef?
        guard AXUIElementCopyAttributeValue(element, attribute, &object) == .success else {
            return nil
        }
        return object as? String
    }

    private static func roleDescription(for element: AXUIElement) -> String {
        let role = stringAttribute(kAXRoleAttribute as CFString, from: element) ?? "unknown"
        let subrole = stringAttribute(kAXSubroleAttribute as CFString, from: element) ?? "none"
        let editable = booleanAttribute(kAXIsEditableAttribute as CFString, from: element)
            .map(String.init) ?? "unknown"
        return "\(role)/\(subrole), editable=\(editable)"
    }

    private static func processIdentifier(for element: AXUIElement) -> pid_t? {
        var pid: pid_t = 0
        guard AXUIElementGetPid(element, &pid) == .success, pid > 0 else {
            return nil
        }
        return pid
    }

    private static func convertAccessibilityRectToAppKit(_ rect: CGRect) -> CGRect {
        let maxScreenY = NSScreen.screens.map { $0.frame.maxY }.max() ?? NSScreen.main?.frame.maxY ?? rect.maxY
        return CGRect(
            x: rect.minX,
            y: maxScreenY - rect.maxY,
            width: rect.width,
            height: rect.height
        )
    }
}
