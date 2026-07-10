import AppKit
import Carbon

final class SettingsWindowController: NSWindowController {
    private let preferences: ClipboardPreferences

    private let retentionPopup = NSPopUpButton(frame: .zero, pullsDown: false)
    private let itemCountField = NSTextField()
    private let itemCountStepper = NSStepper()
    private let widthSlider = NSSlider()
    private let widthValueLabel = NSTextField(labelWithString: "")
    private let persistCheckbox = NSButton(checkboxWithTitle: "Save clipboard history after restart", target: nil, action: nil)
    private let menuBarIconCheckbox = NSButton(checkboxWithTitle: "Show icon in menu bar", target: nil, action: nil)
    private let onlyTypingCheckbox = NSButton(checkboxWithTitle: "Only appear when typing", target: nil, action: nil)
    private let quickPasteCheckbox = NSButton(checkboxWithTitle: "Enable number shortcuts", target: nil, action: nil)
    private let quickPasteShortcutButton = ModifierRecorderButton()
    private let searchShortcutCheckbox = NSButton(checkboxWithTitle: "Enable search shortcut", target: nil, action: nil)
    private let searchShortcutButton = ShortcutRecorderButton()

    private let backgroundPopup = NSPopUpButton(frame: .zero, pullsDown: false)
    private let colorWell = NSColorWell()
    private let opacitySlider = NSSlider()
    private let opacityValueLabel = NSTextField(labelWithString: "")
    private var resetButtons: [ClipboardPreferenceID: ResetButton] = [:]

    init(preferences: ClipboardPreferences = .shared) {
        self.preferences = preferences

        let window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 560, height: 560),
            styleMask: [.titled, .closable],
            backing: .buffered,
            defer: false
        )
        window.title = "Clipboard Settings"
        window.isReleasedWhenClosed = false
        window.center()

        super.init(window: window)

        window.contentView = makeContentView()
        syncControls()
    }

    required init?(coder: NSCoder) {
        return nil
    }

    override func showWindow(_ sender: Any?) {
        super.showWindow(sender)
        syncControls()
        NSApp.activate(ignoringOtherApps: true)
        window?.makeKeyAndOrderFront(sender)
    }

    private func makeContentView() -> NSView {
        let contentView = NSView()
        let tabView = NSTabView()
        tabView.translatesAutoresizingMaskIntoConstraints = false

        let generalItem = NSTabViewItem(identifier: "general")
        generalItem.label = "General"
        generalItem.view = makeGeneralView()
        tabView.addTabViewItem(generalItem)

        let appearanceItem = NSTabViewItem(identifier: "appearance")
        appearanceItem.label = "Appearance"
        appearanceItem.view = makeAppearanceView()
        tabView.addTabViewItem(appearanceItem)

        contentView.addSubview(tabView)

        NSLayoutConstraint.activate([
            tabView.leadingAnchor.constraint(equalTo: contentView.leadingAnchor, constant: 16),
            tabView.trailingAnchor.constraint(equalTo: contentView.trailingAnchor, constant: -16),
            tabView.topAnchor.constraint(equalTo: contentView.topAnchor, constant: 14),
            tabView.bottomAnchor.constraint(equalTo: contentView.bottomAnchor, constant: -16)
        ])

        return contentView
    }

    private func makeGeneralView() -> NSView {
        let view = NSView()
        let stack = NSStackView()
        stack.translatesAutoresizingMaskIntoConstraints = false
        stack.orientation = .vertical
        stack.alignment = .leading
        stack.spacing = 16
        stack.edgeInsets = NSEdgeInsets(top: 18, left: 18, bottom: 18, right: 18)

        retentionPopup.removeAllItems()
        retentionOptions.forEach { option in
            retentionPopup.addItem(withTitle: option.title)
            retentionPopup.lastItem?.representedObject = option.seconds
        }
        retentionPopup.target = self
        retentionPopup.action = #selector(retentionChanged)
        retentionPopup.widthAnchor.constraint(equalToConstant: 180).isActive = true
        stack.addArrangedSubview(makeRow(title: "Keep items for", control: retentionPopup, preferenceID: .maxClipboardAge))

        itemCountField.alignment = .right
        itemCountField.formatter = integerFormatter
        itemCountField.target = self
        itemCountField.action = #selector(itemCountChanged)
        itemCountField.widthAnchor.constraint(equalToConstant: 64).isActive = true

        itemCountStepper.minValue = Double(ClipboardPreferences.minHistoryItemCount)
        itemCountStepper.maxValue = Double(ClipboardPreferences.maxHistoryItemCount)
        itemCountStepper.increment = 1
        itemCountStepper.target = self
        itemCountStepper.action = #selector(itemCountStepperChanged)
        stack.addArrangedSubview(makeRow(title: "Max history items", controls: [itemCountField, itemCountStepper], preferenceID: .maxHistoryItemCount))

        widthSlider.minValue = ClipboardPreferences.minPanelWidth
        widthSlider.maxValue = ClipboardPreferences.maxPanelWidth
        widthSlider.target = self
        widthSlider.action = #selector(widthChanged)
        widthSlider.widthAnchor.constraint(equalToConstant: 210).isActive = true

        widthValueLabel.font = .monospacedDigitSystemFont(ofSize: 12, weight: .regular)
        widthValueLabel.textColor = .secondaryLabelColor
        widthValueLabel.alignment = .right
        widthValueLabel.widthAnchor.constraint(equalToConstant: 62).isActive = true
        stack.addArrangedSubview(makeRow(title: "Clipboard width", controls: [widthSlider, widthValueLabel], preferenceID: .panelWidth))

        persistCheckbox.target = self
        persistCheckbox.action = #selector(persistenceChanged)
        stack.addArrangedSubview(makeStandaloneRow(persistCheckbox, preferenceID: .persistsHistoryAfterRestart))

        menuBarIconCheckbox.target = self
        menuBarIconCheckbox.action = #selector(menuBarIconChanged)
        stack.addArrangedSubview(makeStandaloneRow(menuBarIconCheckbox, preferenceID: .showsMenuBarIcon))

        onlyTypingCheckbox.target = self
        onlyTypingCheckbox.action = #selector(onlyTypingChanged)
        stack.addArrangedSubview(makeStandaloneRow(onlyTypingCheckbox, preferenceID: .onlyAppearsWhenTyping))

        searchShortcutButton.onRecorded = { [weak self] shortcut in
            self?.preferences.searchShortcut = shortcut
            self?.syncSearchShortcutControls()
            self?.syncResetButtons()
        }
        searchShortcutButton.widthAnchor.constraint(equalToConstant: 210).isActive = true
        stack.addArrangedSubview(makeRow(title: "Search shortcut", control: searchShortcutButton, preferenceID: .searchShortcut))

        searchShortcutCheckbox.target = self
        searchShortcutCheckbox.action = #selector(searchShortcutEnabledChanged)
        stack.addArrangedSubview(makeStandaloneRow(searchShortcutCheckbox, preferenceID: .searchShortcutEnabled))

        quickPasteShortcutButton.onRecorded = { [weak self] modifiers in
            self?.preferences.quickPasteModifiers = modifiers
            self?.syncQuickPasteControls()
            self?.syncResetButtons()
        }
        quickPasteShortcutButton.widthAnchor.constraint(equalToConstant: 210).isActive = true
        stack.addArrangedSubview(makeRow(title: "Number shortcut", control: quickPasteShortcutButton, preferenceID: .quickPasteModifiers))

        quickPasteCheckbox.target = self
        quickPasteCheckbox.action = #selector(quickPasteEnabledChanged)
        stack.addArrangedSubview(makeStandaloneRow(quickPasteCheckbox, preferenceID: .quickPasteEnabled))

        view.addSubview(stack)
        NSLayoutConstraint.activate([
            stack.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            stack.trailingAnchor.constraint(lessThanOrEqualTo: view.trailingAnchor),
            stack.topAnchor.constraint(equalTo: view.topAnchor),
            stack.bottomAnchor.constraint(lessThanOrEqualTo: view.bottomAnchor)
        ])

        return view
    }

    private func makeAppearanceView() -> NSView {
        let view = NSView()
        let stack = NSStackView()
        stack.translatesAutoresizingMaskIntoConstraints = false
        stack.orientation = .vertical
        stack.alignment = .leading
        stack.spacing = 18
        stack.edgeInsets = NSEdgeInsets(top: 18, left: 18, bottom: 18, right: 18)

        backgroundPopup.removeAllItems()
        ClipboardBackgroundStyle.allCases.forEach { style in
            backgroundPopup.addItem(withTitle: style.title)
            backgroundPopup.lastItem?.representedObject = style.rawValue
        }
        backgroundPopup.target = self
        backgroundPopup.action = #selector(backgroundStyleChanged)
        backgroundPopup.widthAnchor.constraint(equalToConstant: 180).isActive = true
        stack.addArrangedSubview(makeRow(title: "Background", control: backgroundPopup, preferenceID: .backgroundStyle))

        colorWell.target = self
        colorWell.action = #selector(backgroundColorChanged)
        colorWell.widthAnchor.constraint(equalToConstant: 56).isActive = true
        stack.addArrangedSubview(makeRow(title: "Color", control: colorWell, preferenceID: .backgroundColor))

        opacitySlider.minValue = 0
        opacitySlider.maxValue = 1
        opacitySlider.target = self
        opacitySlider.action = #selector(opacityChanged)
        opacitySlider.widthAnchor.constraint(equalToConstant: 210).isActive = true

        opacityValueLabel.font = .monospacedDigitSystemFont(ofSize: 12, weight: .regular)
        opacityValueLabel.textColor = .secondaryLabelColor
        opacityValueLabel.alignment = .right
        opacityValueLabel.widthAnchor.constraint(equalToConstant: 48).isActive = true
        stack.addArrangedSubview(makeRow(title: "Opacity", controls: [opacitySlider, opacityValueLabel], preferenceID: .backgroundOpacity))

        view.addSubview(stack)
        NSLayoutConstraint.activate([
            stack.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            stack.trailingAnchor.constraint(lessThanOrEqualTo: view.trailingAnchor),
            stack.topAnchor.constraint(equalTo: view.topAnchor),
            stack.bottomAnchor.constraint(lessThanOrEqualTo: view.bottomAnchor)
        ])

        return view
    }

    private func makeRow(title: String, control: NSView, preferenceID: ClipboardPreferenceID) -> NSView {
        makeRow(title: title, controls: [control], preferenceID: preferenceID)
    }

    private func makeRow(title: String, controls: [NSView], preferenceID: ClipboardPreferenceID) -> NSView {
        let row = NSStackView()
        row.translatesAutoresizingMaskIntoConstraints = false
        row.orientation = .horizontal
        row.alignment = .centerY
        row.spacing = 12

        let label = NSTextField(labelWithString: title)
        label.font = .systemFont(ofSize: 13, weight: .regular)
        label.widthAnchor.constraint(equalToConstant: 150).isActive = true

        row.addArrangedSubview(label)
        controls.forEach(row.addArrangedSubview)
        row.addArrangedSubview(makeResetButton(for: preferenceID))
        return row
    }

    private func makeStandaloneRow(_ control: NSView, preferenceID: ClipboardPreferenceID) -> NSView {
        let row = NSStackView()
        row.translatesAutoresizingMaskIntoConstraints = false
        row.orientation = .horizontal
        row.alignment = .centerY
        row.spacing = 0
        row.edgeInsets = NSEdgeInsets(top: 0, left: 150, bottom: 0, right: 0)
        row.addArrangedSubview(control)
        row.addArrangedSubview(makeResetButton(for: preferenceID))
        return row
    }

    private func makeResetButton(for preferenceID: ClipboardPreferenceID) -> ResetButton {
        let button = ResetButton(preferenceID: preferenceID)
        button.target = self
        button.action = #selector(resetSetting)
        button.isBordered = false
        button.bezelStyle = .regularSquare
        button.image = NSImage(systemSymbolName: "arrow.counterclockwise", accessibilityDescription: "Reset")
        button.toolTip = "Reset to default"
        button.widthAnchor.constraint(equalToConstant: 24).isActive = true
        button.heightAnchor.constraint(equalToConstant: 24).isActive = true
        resetButtons[preferenceID] = button
        return button
    }

    private func syncControls() {
        let selectedAge = preferences.maxClipboardAge ?? 0
        if let index = retentionOptions.firstIndex(where: { $0.seconds == selectedAge }) {
            retentionPopup.selectItem(at: index)
        } else {
            retentionPopup.selectItem(at: retentionOptions.count - 1)
        }

        itemCountField.integerValue = preferences.maxHistoryItemCount
        itemCountStepper.integerValue = preferences.maxHistoryItemCount

        persistCheckbox.state = preferences.persistsHistoryAfterRestart ? .on : .off
        menuBarIconCheckbox.state = preferences.showsMenuBarIcon ? .on : .off
        onlyTypingCheckbox.state = preferences.onlyAppearsWhenTyping ? .on : .off
        quickPasteCheckbox.state = preferences.quickPasteEnabled ? .on : .off
        searchShortcutCheckbox.state = preferences.searchShortcutEnabled ? .on : .off

        syncWidthControls()
        syncSearchShortcutControls()
        syncQuickPasteControls()
        syncAppearanceControls()
        syncResetButtons()
    }

    private func syncWidthControls() {
        widthSlider.doubleValue = preferences.panelWidth
        widthValueLabel.stringValue = "\(Int(preferences.panelWidth.rounded())) px"
    }

    private func syncSearchShortcutControls() {
        searchShortcutButton.shortcut = preferences.searchShortcut
        searchShortcutButton.isEnabled = true
        searchShortcutCheckbox.state = preferences.searchShortcutEnabled ? .on : .off
    }

    private func syncQuickPasteControls() {
        quickPasteShortcutButton.modifiers = preferences.quickPasteModifiers
        quickPasteShortcutButton.isEnabled = true
    }

    private func syncAppearanceControls() {
        if let index = ClipboardBackgroundStyle.allCases.firstIndex(of: preferences.backgroundStyle) {
            backgroundPopup.selectItem(at: index)
        }
        colorWell.color = preferences.backgroundColor
        opacitySlider.doubleValue = preferences.backgroundOpacity
        opacityValueLabel.stringValue = "\(Int((preferences.backgroundOpacity * 100).rounded()))%"

        let supportsColor = preferences.backgroundStyle != .clear
        colorWell.isEnabled = supportsColor
        opacitySlider.isEnabled = supportsColor
    }

    private func syncResetButtons() {
        for (preferenceID, button) in resetButtons {
            button.isHidden = preferences.isDefault(preferenceID)
        }
    }

    @objc private func retentionChanged() {
        guard let seconds = retentionPopup.selectedItem?.representedObject as? TimeInterval else { return }
        preferences.maxClipboardAge = seconds > 0 ? seconds : nil
        syncResetButtons()
    }

    @objc private func itemCountChanged() {
        preferences.maxHistoryItemCount = itemCountField.integerValue
        itemCountField.integerValue = preferences.maxHistoryItemCount
        itemCountStepper.integerValue = preferences.maxHistoryItemCount
        syncResetButtons()
    }

    @objc private func itemCountStepperChanged() {
        preferences.maxHistoryItemCount = itemCountStepper.integerValue
        itemCountField.integerValue = preferences.maxHistoryItemCount
        syncResetButtons()
    }

    @objc private func persistenceChanged() {
        preferences.persistsHistoryAfterRestart = persistCheckbox.state == .on
        syncResetButtons()
    }

    @objc private func menuBarIconChanged() {
        preferences.showsMenuBarIcon = menuBarIconCheckbox.state == .on
        syncResetButtons()
    }

    @objc private func onlyTypingChanged() {
        preferences.onlyAppearsWhenTyping = onlyTypingCheckbox.state == .on
        syncResetButtons()
    }

    @objc private func searchShortcutEnabledChanged() {
        preferences.searchShortcutEnabled = searchShortcutCheckbox.state == .on
        syncSearchShortcutControls()
        syncResetButtons()
    }

    @objc private func quickPasteEnabledChanged() {
        preferences.quickPasteEnabled = quickPasteCheckbox.state == .on
        syncQuickPasteControls()
        syncResetButtons()
    }

    @objc private func widthChanged() {
        preferences.panelWidth = widthSlider.doubleValue.rounded()
        syncWidthControls()
        syncResetButtons()
    }

    @objc private func backgroundStyleChanged() {
        guard let rawValue = backgroundPopup.selectedItem?.representedObject as? String,
              let style = ClipboardBackgroundStyle(rawValue: rawValue) else {
            return
        }
        preferences.backgroundStyle = style
        syncAppearanceControls()
        syncResetButtons()
    }

    @objc private func backgroundColorChanged() {
        preferences.backgroundColor = colorWell.color
        syncResetButtons()
    }

    @objc private func opacityChanged() {
        preferences.backgroundOpacity = opacitySlider.doubleValue
        syncAppearanceControls()
        syncResetButtons()
    }

    @objc private func resetSetting(_ sender: ResetButton) {
        preferences.reset(sender.preferenceID)
        syncControls()
    }
}

private final class ResetButton: NSButton {
    let preferenceID: ClipboardPreferenceID

    init(preferenceID: ClipboardPreferenceID) {
        self.preferenceID = preferenceID
        super.init(frame: .zero)
    }

    required init?(coder: NSCoder) {
        return nil
    }
}

private final class ShortcutRecorderButton: NSButton {
    var onRecorded: ((KeyboardShortcut?) -> Void)?
    var shortcut: KeyboardShortcut? = ClipboardPreferences.defaultSearchShortcut {
        didSet {
            guard !isRecording else { return }
            title = displayTitle
        }
    }

    private var isRecording = false

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        setup()
    }

    required init?(coder: NSCoder) {
        super.init(coder: coder)
        setup()
    }

    override var acceptsFirstResponder: Bool {
        true
    }

    override func mouseDown(with event: NSEvent) {
        beginRecording()
    }

    override func keyDown(with event: NSEvent) {
        if event.keyCode == 53 {
            shortcut = nil
            onRecorded?(nil)
            endRecording()
            return
        }

        guard let shortcut = KeyboardShortcut(event: event) else {
            NSSound.beep()
            return
        }

        self.shortcut = shortcut
        onRecorded?(shortcut)
        endRecording()
    }

    private func setup() {
        bezelStyle = .rounded
        title = displayTitle
        alignment = .center
    }

    private func beginRecording() {
        isRecording = true
        title = "Press shortcut"
        window?.makeFirstResponder(self)
    }

    private func endRecording() {
        isRecording = false
        title = displayTitle
    }

    private var displayTitle: String {
        shortcut?.displayName ?? "None (double-press)"
    }
}

private final class ModifierRecorderButton: NSButton {
    var onRecorded: ((UInt32) -> Void)?
    var modifiers: UInt32 = UInt32(cmdKey) {
        didSet {
            guard !isRecording else { return }
            title = displayTitle
        }
    }

    private var isRecording = false

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        setup()
    }

    required init?(coder: NSCoder) {
        super.init(coder: coder)
        setup()
    }

    override var acceptsFirstResponder: Bool {
        true
    }

    override func mouseDown(with event: NSEvent) {
        beginRecording()
    }

    override func keyDown(with event: NSEvent) {
        if event.keyCode == 53 {
            modifiers = 0
            onRecorded?(0)
            endRecording()
            return
        }

        let recordedModifiers = KeyboardShortcut.carbonModifiers(from: event.modifierFlags)
        guard Self.isNumberKey(event.keyCode) else {
            NSSound.beep()
            return
        }

        modifiers = recordedModifiers
        onRecorded?(recordedModifiers)
        endRecording()
    }

    private func setup() {
        bezelStyle = .rounded
        title = displayTitle
        alignment = .center
    }

    private func beginRecording() {
        isRecording = true
        title = "Press shortcut + number"
        window?.makeFirstResponder(self)
    }

    private func endRecording() {
        isRecording = false
        title = displayTitle
    }

    private var displayTitle: String {
        modifiers == 0 ? "Number only" : "\(KeyboardShortcut.modifierDisplayName(modifiers)) + number"
    }

    private static func isNumberKey(_ keyCode: UInt16) -> Bool {
        switch Int(keyCode) {
        case kVK_ANSI_0, kVK_ANSI_1, kVK_ANSI_2, kVK_ANSI_3, kVK_ANSI_4,
             kVK_ANSI_5, kVK_ANSI_6, kVK_ANSI_7, kVK_ANSI_8, kVK_ANSI_9:
            return true
        default:
            return false
        }
    }
}

private let integerFormatter: NumberFormatter = {
    let formatter = NumberFormatter()
    formatter.numberStyle = .none
    formatter.minimum = NSNumber(value: ClipboardPreferences.minHistoryItemCount)
    formatter.maximum = NSNumber(value: ClipboardPreferences.maxHistoryItemCount)
    return formatter
}()

private let retentionOptions: [(title: String, seconds: TimeInterval)] = [
    ("1 Hour", 60 * 60),
    ("24 Hours", 24 * 60 * 60),
    ("7 Days", 7 * 24 * 60 * 60),
    ("30 Days", 30 * 24 * 60 * 60),
    ("Forever", 0)
]
