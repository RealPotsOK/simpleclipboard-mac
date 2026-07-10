import AppKit

final class ClipboardPanelView: NSView {
    var onItemSelected: ((ClipboardItem) -> Void)?
    var onClear: (() -> Void)?
    var onClose: (() -> Void)?

    private let backgroundView = NSVisualEffectView()
    private let tintView = NSView()
    private let preferences: ClipboardPreferences
    private let titleLabel = NSTextField(labelWithString: "Clipboard")
    private let subtitleLabel = NSTextField(labelWithString: "No items")
    private let clearButton = IconButton()
    private let closeButton = IconButton()
    private let searchField = NSSearchField()
    private let scrollView = NSScrollView()
    private let stackView = FlippedStackView()
    private let emptyLabel = NSTextField(labelWithString: "Copy text to start building history.")
    private var allItems: [ClipboardItem] = []
    private var visibleItems: [ClipboardItem] = []
    private var awaitingClearConfirmation = false
    private var clearConfirmationTimer: Timer?

    init(preferences: ClipboardPreferences = .shared) {
        self.preferences = preferences
        super.init(frame: .zero)
        setup()
    }

    override init(frame frameRect: NSRect) {
        self.preferences = .shared
        super.init(frame: frameRect)
        setup()
    }

    required init?(coder: NSCoder) {
        self.preferences = .shared
        super.init(coder: coder)
        setup()
    }

    override func acceptsFirstMouse(for event: NSEvent?) -> Bool {
        true
    }

    func reload(items: [ClipboardItem]) {
        allItems = items
        render()
    }

    func prepareForDisplay(mode: ClipboardPanelMode) {
        resetClearConfirmation()
        if mode == .history {
            clearSearch()
        }
    }

    func focusSearch() {
        window?.makeFirstResponder(searchField)
        searchField.selectText(nil)
    }

    func visibleItem(at index: Int) -> ClipboardItem? {
        guard visibleItems.indices.contains(index) else { return nil }
        return visibleItems[index]
    }

    private func clearSearch() {
        guard !searchField.stringValue.isEmpty else { return }
        searchField.stringValue = ""
        render()
    }

    private func render() {
        let query = searchField.stringValue.trimmingCharacters(in: .whitespacesAndNewlines)
        visibleItems = filteredItems(matching: query)
        updateSubtitle(totalCount: allItems.count, visibleCount: visibleItems.count, query: query)

        stackView.arrangedSubviews.forEach { view in
            stackView.removeArrangedSubview(view)
            view.removeFromSuperview()
        }

        if visibleItems.isEmpty {
            emptyLabel.stringValue = allItems.isEmpty
                ? "Copy text to start building history."
                : "No matching clipboard items."
            stackView.addArrangedSubview(emptyLabel)
            emptyLabel.widthAnchor.constraint(equalTo: stackView.widthAnchor).isActive = true
            return
        }

        for item in visibleItems {
            let row = ClipboardRowView(item: item)
            row.onSelect = { [weak self] selected in
                self?.onItemSelected?(selected)
            }
            stackView.addArrangedSubview(row)
            row.widthAnchor.constraint(equalTo: stackView.widthAnchor).isActive = true
        }

        scrollToTop()
    }

    func applyAppearance() {
        let color = preferences.backgroundColor.withAlphaComponent(preferences.backgroundOpacity)
        tintView.wantsLayer = true

        switch preferences.backgroundStyle {
        case .clear:
            backgroundView.isHidden = true
            tintView.layer?.backgroundColor = NSColor.clear.cgColor
        case .tinted:
            backgroundView.isHidden = true
            tintView.layer?.backgroundColor = color.cgColor
        case .solid:
            backgroundView.isHidden = true
            tintView.layer?.backgroundColor = color.cgColor
        case .frostedGlass:
            backgroundView.isHidden = false
            backgroundView.material = .hudWindow
            backgroundView.blendingMode = .behindWindow
            backgroundView.state = .active
            tintView.layer?.backgroundColor = color.cgColor
        }
    }

    private func setup() {
        wantsLayer = true
        layer?.cornerRadius = 14
        layer?.masksToBounds = true

        backgroundView.translatesAutoresizingMaskIntoConstraints = false
        backgroundView.material = .hudWindow
        backgroundView.blendingMode = .behindWindow
        backgroundView.state = .active
        addSubview(backgroundView)

        tintView.translatesAutoresizingMaskIntoConstraints = false
        tintView.wantsLayer = true
        addSubview(tintView)

        titleLabel.translatesAutoresizingMaskIntoConstraints = false
        titleLabel.font = .systemFont(ofSize: 16, weight: .semibold)
        titleLabel.textColor = .labelColor

        subtitleLabel.translatesAutoresizingMaskIntoConstraints = false
        subtitleLabel.font = .systemFont(ofSize: 11, weight: .medium)
        subtitleLabel.textColor = .secondaryLabelColor

        clearButton.translatesAutoresizingMaskIntoConstraints = false
        clearButton.bezelStyle = .regularSquare
        clearButton.isBordered = false
        clearButton.focusRingType = .accessibilityAware
        clearButton.image = NSImage(systemSymbolName: "trash", accessibilityDescription: "Clear History")
        clearButton.toolTip = "Clear History"
        clearButton.target = self
        clearButton.action = #selector(clear)

        closeButton.translatesAutoresizingMaskIntoConstraints = false
        closeButton.bezelStyle = .regularSquare
        closeButton.isBordered = false
        closeButton.focusRingType = .accessibilityAware
        closeButton.image = NSImage(systemSymbolName: "xmark", accessibilityDescription: "Close")
        closeButton.toolTip = "Close"
        closeButton.target = self
        closeButton.action = #selector(close)

        searchField.translatesAutoresizingMaskIntoConstraints = false
        searchField.placeholderString = "Search clipboard"
        searchField.sendsSearchStringImmediately = true
        searchField.target = self
        searchField.action = #selector(searchChanged)

        scrollView.translatesAutoresizingMaskIntoConstraints = false
        scrollView.hasVerticalScroller = true
        scrollView.borderType = .noBorder
        scrollView.drawsBackground = false

        stackView.translatesAutoresizingMaskIntoConstraints = false
        stackView.orientation = .vertical
        stackView.alignment = .width
        stackView.spacing = 8
        stackView.edgeInsets = NSEdgeInsets(top: 2, left: 0, bottom: 2, right: 0)
        scrollView.documentView = stackView

        emptyLabel.translatesAutoresizingMaskIntoConstraints = false
        emptyLabel.font = .systemFont(ofSize: 13, weight: .regular)
        emptyLabel.textColor = .secondaryLabelColor
        emptyLabel.alignment = .center
        emptyLabel.maximumNumberOfLines = 2

        addSubview(titleLabel)
        addSubview(subtitleLabel)
        addSubview(clearButton)
        addSubview(closeButton)
        addSubview(searchField)
        addSubview(scrollView)

        NSLayoutConstraint.activate([
            backgroundView.leadingAnchor.constraint(equalTo: leadingAnchor),
            backgroundView.trailingAnchor.constraint(equalTo: trailingAnchor),
            backgroundView.topAnchor.constraint(equalTo: topAnchor),
            backgroundView.bottomAnchor.constraint(equalTo: bottomAnchor),

            tintView.leadingAnchor.constraint(equalTo: leadingAnchor),
            tintView.trailingAnchor.constraint(equalTo: trailingAnchor),
            tintView.topAnchor.constraint(equalTo: topAnchor),
            tintView.bottomAnchor.constraint(equalTo: bottomAnchor),

            titleLabel.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 18),
            titleLabel.topAnchor.constraint(equalTo: topAnchor, constant: 16),

            subtitleLabel.leadingAnchor.constraint(equalTo: titleLabel.leadingAnchor),
            subtitleLabel.topAnchor.constraint(equalTo: titleLabel.bottomAnchor, constant: 2),

            closeButton.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -14),
            closeButton.centerYAnchor.constraint(equalTo: titleLabel.centerYAnchor),
            closeButton.widthAnchor.constraint(equalToConstant: 28),
            closeButton.heightAnchor.constraint(equalToConstant: 28),

            clearButton.trailingAnchor.constraint(equalTo: closeButton.leadingAnchor, constant: -6),
            clearButton.centerYAnchor.constraint(equalTo: titleLabel.centerYAnchor),
            clearButton.widthAnchor.constraint(equalToConstant: 28),
            clearButton.heightAnchor.constraint(equalToConstant: 28),

            titleLabel.trailingAnchor.constraint(lessThanOrEqualTo: clearButton.leadingAnchor, constant: -8),

            searchField.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 14),
            searchField.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -14),
            searchField.topAnchor.constraint(equalTo: subtitleLabel.bottomAnchor, constant: 12),
            searchField.heightAnchor.constraint(equalToConstant: 30),

            scrollView.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 12),
            scrollView.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -12),
            scrollView.topAnchor.constraint(equalTo: searchField.bottomAnchor, constant: 10),
            scrollView.bottomAnchor.constraint(equalTo: bottomAnchor, constant: -12),

            stackView.leadingAnchor.constraint(equalTo: scrollView.contentView.leadingAnchor),
            stackView.trailingAnchor.constraint(equalTo: scrollView.contentView.trailingAnchor),
            stackView.topAnchor.constraint(equalTo: scrollView.contentView.topAnchor),
            stackView.widthAnchor.constraint(equalTo: scrollView.contentView.widthAnchor)
        ])

        applyAppearance()
    }

    @objc private func clear() {
        guard !allItems.isEmpty else { return }

        if awaitingClearConfirmation {
            resetClearConfirmation()
            onClear?()
            return
        }

        awaitingClearConfirmation = true
        clearButton.image = NSImage(systemSymbolName: "checkmark", accessibilityDescription: "Confirm Clear History")
        clearButton.toolTip = "Click again to clear history"

        clearConfirmationTimer?.invalidate()
        clearConfirmationTimer = Timer.scheduledTimer(withTimeInterval: 2.5, repeats: false) { [weak self] _ in
            self?.resetClearConfirmation()
        }
    }

    @objc private func close() {
        onClose?()
    }

    @objc private func searchChanged() {
        render()
    }

    private func filteredItems(matching query: String) -> [ClipboardItem] {
        guard !query.isEmpty else { return allItems }
        return allItems.filter { item in
            item.text.range(of: query, options: [.caseInsensitive, .diacriticInsensitive]) != nil
        }
    }

    private func updateSubtitle(totalCount: Int, visibleCount: Int, query: String) {
        clearButton.isEnabled = totalCount > 0

        if !query.isEmpty {
            subtitleLabel.stringValue = visibleCount == 1 ? "1 match" : "\(visibleCount) matches"
            return
        }

        subtitleLabel.stringValue = totalCount == 1 ? "1 item" : "\(totalCount) items"
    }

    private func resetClearConfirmation() {
        awaitingClearConfirmation = false
        clearConfirmationTimer?.invalidate()
        clearConfirmationTimer = nil
        clearButton.image = NSImage(systemSymbolName: "trash", accessibilityDescription: "Clear History")
        clearButton.toolTip = "Clear History"
    }

    private func scrollToTop() {
        DispatchQueue.main.async { [weak self] in
            guard let self else { return }
            self.scrollView.contentView.scroll(to: NSPoint(x: 0, y: 0))
            self.scrollView.reflectScrolledClipView(self.scrollView.contentView)
        }
    }
}

private final class FlippedStackView: NSStackView {
    override var isFlipped: Bool { true }
}

private final class IconButton: NSButton {
    override var acceptsFirstResponder: Bool {
        NSApp.isFullKeyboardAccessEnabled
    }

    override func mouseDown(with event: NSEvent) {
        focusRingType = .accessibilityAware
        super.mouseDown(with: event)
        if !NSApp.isFullKeyboardAccessEnabled {
            window?.makeFirstResponder(nil)
        }
    }
}

private final class ClipboardRowView: NSView {
    let item: ClipboardItem
    var onSelect: ((ClipboardItem) -> Void)?

    private let textLabel = NSTextField(labelWithString: "")
    private let metaLabel = NSTextField(labelWithString: "")
    private let rawPreviewText: String
    private var lastPreviewWidth: CGFloat = 0

    init(item: ClipboardItem) {
        self.item = item
        self.rawPreviewText = item.text.collapsedForPreview
        super.init(frame: .zero)
        setup()
    }

    required init?(coder: NSCoder) {
        return nil
    }

    override func acceptsFirstMouse(for event: NSEvent?) -> Bool {
        true
    }

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        trackingAreas.forEach(removeTrackingArea)
        addTrackingArea(NSTrackingArea(
            rect: bounds,
            options: [.activeAlways, .mouseEnteredAndExited, .inVisibleRect],
            owner: self,
            userInfo: nil
        ))
    }

    override func mouseEntered(with event: NSEvent) {
        layer?.backgroundColor = NSColor.controlAccentColor.withAlphaComponent(0.16).cgColor
    }

    override func mouseExited(with event: NSEvent) {
        layer?.backgroundColor = NSColor.controlBackgroundColor.withAlphaComponent(0.48).cgColor
    }

    override func mouseDown(with event: NSEvent) {
        onSelect?(item)
    }

    override func layout() {
        super.layout()
        updatePreviewText()
    }

    private func setup() {
        translatesAutoresizingMaskIntoConstraints = false
        wantsLayer = true
        layer?.cornerRadius = 8
        layer?.backgroundColor = NSColor.controlBackgroundColor.withAlphaComponent(0.48).cgColor

        textLabel.translatesAutoresizingMaskIntoConstraints = false
        textLabel.font = .systemFont(ofSize: 13, weight: .regular)
        textLabel.textColor = .labelColor
        textLabel.maximumNumberOfLines = 3
        textLabel.lineBreakMode = .byCharWrapping
        textLabel.cell?.wraps = true
        textLabel.cell?.isScrollable = false
        textLabel.usesSingleLineMode = false
        textLabel.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        textLabel.setContentHuggingPriority(.defaultLow, for: .horizontal)

        metaLabel.translatesAutoresizingMaskIntoConstraints = false
        metaLabel.stringValue = item.createdAt.clipboardRelativeDescription
        metaLabel.font = .systemFont(ofSize: 11, weight: .medium)
        metaLabel.textColor = .secondaryLabelColor

        addSubview(textLabel)
        addSubview(metaLabel)

        NSLayoutConstraint.activate([
            heightAnchor.constraint(equalToConstant: 84),

            textLabel.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 12),
            textLabel.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -12),
            textLabel.topAnchor.constraint(equalTo: topAnchor, constant: 10),
            textLabel.heightAnchor.constraint(equalToConstant: 48),

            metaLabel.leadingAnchor.constraint(equalTo: textLabel.leadingAnchor),
            metaLabel.trailingAnchor.constraint(equalTo: textLabel.trailingAnchor),
            metaLabel.topAnchor.constraint(equalTo: textLabel.bottomAnchor, constant: 4),
            metaLabel.bottomAnchor.constraint(lessThanOrEqualTo: bottomAnchor, constant: -10)
        ])

        updatePreviewText()
    }

    private func updatePreviewText() {
        let width = textLabel.bounds.width
        guard width > 20, abs(width - lastPreviewWidth) > 0.5 else { return }
        lastPreviewWidth = width
        textLabel.stringValue = rawPreviewText.previewFitting(width: width, font: textLabel.font ?? .systemFont(ofSize: 13))
    }
}

private extension NSFocusRingType {
    static var accessibilityAware: NSFocusRingType {
        NSApp.isFullKeyboardAccessEnabled ? .default : .none
    }
}

private extension String {
    var collapsedForPreview: String {
        components(separatedBy: .newlines)
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
            .joined(separator: " ")
    }

    func previewFitting(width: CGFloat, font: NSFont) -> String {
        let maxHeight = ceil(font.boundingRectForFont.height * 3.4)
        let source = String(prefix(2_000))
        guard !source.isEmpty else { return "" }
        guard !source.fitsPreview(width: width, maxHeight: maxHeight, font: font) else {
            return source.count < count ? source.trimmingCharacters(in: .whitespacesAndNewlines) + "..." : source
        }

        var low = 0
        var high = source.count
        var best = ""

        while low <= high {
            let mid = (low + high) / 2
            let candidate = String(source.prefix(mid)).trimmingCharacters(in: .whitespacesAndNewlines) + "..."
            if candidate.fitsPreview(width: width, maxHeight: maxHeight, font: font) {
                best = candidate
                low = mid + 1
            } else {
                high = mid - 1
            }
        }

        return best.isEmpty ? "..." : best
    }

    private func fitsPreview(width: CGFloat, maxHeight: CGFloat, font: NSFont) -> Bool {
        let paragraphStyle = NSMutableParagraphStyle()
        paragraphStyle.lineBreakMode = .byCharWrapping

        let rect = (self as NSString).boundingRect(
            with: CGSize(width: width, height: .greatestFiniteMagnitude),
            options: [.usesLineFragmentOrigin, .usesFontLeading],
            attributes: [
                .font: font,
                .paragraphStyle: paragraphStyle
            ]
        )

        return ceil(rect.height) <= maxHeight
    }
}

private extension Date {
    var clipboardRelativeDescription: String {
        let formatter = RelativeDateTimeFormatter()
        formatter.unitsStyle = .short
        return formatter.localizedString(for: self, relativeTo: Date())
    }
}
