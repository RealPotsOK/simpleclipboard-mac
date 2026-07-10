import AppKit
import Carbon

protocol ClipboardPanelControllerDelegate: AnyObject {
    func clipboardPanelController(_ controller: ClipboardPanelController, didChoose item: ClipboardItem)
    func clipboardPanelControllerDidHide(_ controller: ClipboardPanelController)
}

enum ClipboardPanelMode {
    case history
    case search
}

final class ClipboardPanelController: NSObject {
    weak var delegate: ClipboardPanelControllerDelegate?

    private let store: ClipboardStore
    private let preferences: ClipboardPreferences
    private let panel: ClipboardPanel
    private let panelView: ClipboardPanelView
    private var outsideClickMonitor: Any?
    private var localKeyMonitor: Any?
    private var needsReload = true

    var isVisible: Bool {
        panel.isVisible
    }

    init(store: ClipboardStore, preferences: ClipboardPreferences = .shared) {
        self.store = store
        self.preferences = preferences
        panelView = ClipboardPanelView(preferences: preferences)
        panel = ClipboardPanel(
            contentRect: CGRect(origin: .zero, size: CGSize(width: preferences.panelWidth, height: Self.defaultHeight)),
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )

        super.init()

        panel.contentView = panelView
        panel.delegate = self
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = true
        panel.level = .floating
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .transient]
        panel.isReleasedWhenClosed = false

        panelView.onItemSelected = { [weak self] item in
            guard let self else { return }
            self.delegate?.clipboardPanelController(self, didChoose: item)
        }

        panelView.onClear = { [weak self] in
            self?.store.clear()
        }

        store.onChange = { [weak self] _ in
            guard let self else { return }
            self.needsReload = true
            if self.panel.isVisible {
                self.reload()
            }
        }

        NotificationCenter.default.addObserver(
            self,
            selector: #selector(preferencesChanged),
            name: ClipboardPreferences.didChangeNotification,
            object: preferences
        )

        panelView.onClose = { [weak self] in
            self?.hide()
        }
        panel.onEscape = { [weak self] in
            self?.hide()
        }
        panel.onKeyDown = { [weak self] event in
            self?.handleKeyDown(event) ?? false
        }
    }

    func show(near caretRect: CGRect?, mode: ClipboardPanelMode = .history) {
        reloadIfNeeded()
        panelView.applyAppearance()
        panelView.prepareForDisplay(mode: mode)
        panel.setFrame(frame(near: caretRect), display: true)
        panel.orderFrontRegardless()
        panel.makeKey()
        if mode == .search {
            panelView.focusSearch()
        }
        installOutsideClickMonitor()
    }

    func hide() {
        guard panel.isVisible else { return }
        panel.orderOut(nil)
        removeOutsideClickMonitor()
        delegate?.clipboardPanelControllerDidHide(self)
    }

    func focusSearch() {
        reloadIfNeeded()
        panelView.prepareForDisplay(mode: .search)
        panel.makeKey()
        panelView.focusSearch()
    }

    func chooseVisibleItem(at index: Int) {
        guard let item = panelView.visibleItem(at: index) else {
            NSSound.beep()
            return
        }
        delegate?.clipboardPanelController(self, didChoose: item)
    }

    private func reload() {
        panelView.reload(items: store.items)
        needsReload = false
    }

    private func reloadIfNeeded() {
        guard needsReload else { return }
        reload()
    }

    private func installOutsideClickMonitor() {
        removeOutsideClickMonitor()
        outsideClickMonitor = NSEvent.addGlobalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown, .keyDown]) { [weak self] event in
            DispatchQueue.main.async {
                if event.type == .keyDown {
                    guard event.keyCode == Self.escapeKeyCode else { return }
                }
                self?.hide()
            }
        }

        localKeyMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
            guard let self else { return event }
            return self.handleKeyDown(event) ? nil : event
        }
    }

    private func removeOutsideClickMonitor() {
        if let outsideClickMonitor {
            NSEvent.removeMonitor(outsideClickMonitor)
            self.outsideClickMonitor = nil
        }
        if let localKeyMonitor {
            NSEvent.removeMonitor(localKeyMonitor)
            self.localKeyMonitor = nil
        }
    }

    private func handleKeyDown(_ event: NSEvent) -> Bool {
        if event.keyCode == Self.escapeKeyCode {
            hide()
            return true
        }

        return false
    }

    private func frame(near caretRect: CGRect?) -> CGRect {
        let size = CGSize(width: preferences.panelWidth, height: Self.defaultHeight)
        guard let anchor = caretRect else {
            return bottomLeftFrame(size: size)
        }

        let screen = NSScreen.screens.first { $0.visibleFrame.insetBy(dx: -80, dy: -80).intersects(anchor) }
            ?? NSScreen.main
            ?? NSScreen.screens.first

        guard let screen else {
            return CGRect(origin: CGPoint(x: anchor.minX, y: anchor.minY - size.height), size: size)
        }

        let visible = screen.visibleFrame.insetBy(dx: 10, dy: 10)
        var x = anchor.minX
        var y = anchor.minY - size.height - 10

        if y < visible.minY {
            y = anchor.maxY + 10
        }

        x = min(max(x, visible.minX), visible.maxX - size.width)
        y = min(max(y, visible.minY), visible.maxY - size.height)

        return CGRect(origin: CGPoint(x: x, y: y), size: size)
    }

    private func bottomLeftFrame(size: CGSize) -> CGRect {
        guard let screen = NSScreen.main ?? NSScreen.screens.first else {
            return CGRect(origin: .zero, size: size)
        }

        let visible = screen.visibleFrame.insetBy(dx: 10, dy: 10)
        return CGRect(
            x: visible.minX,
            y: visible.minY,
            width: size.width,
            height: size.height
        )
    }

    @objc private func preferencesChanged() {
        guard panel.isVisible else { return }
        var frame = panel.frame
        frame.size.width = preferences.panelWidth
        panelView.applyAppearance()
        if let screen = panel.screen ?? NSScreen.main {
            let visible = screen.visibleFrame.insetBy(dx: 10, dy: 10)
            frame.origin.x = min(max(frame.origin.x, visible.minX), visible.maxX - frame.width)
        }
        panel.setFrame(frame, display: true)
    }

    private static let defaultHeight = 470.0
    private static let escapeKeyCode: UInt16 = 53
}

extension ClipboardPanelController: NSWindowDelegate {
    func windowWillClose(_ notification: Notification) {
        removeOutsideClickMonitor()
    }
}

final class ClipboardPanel: NSPanel {
    var onEscape: (() -> Void)?
    var onKeyDown: ((NSEvent) -> Bool)?

    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { false }

    override func keyDown(with event: NSEvent) {
        if onKeyDown?(event) == true {
            return
        }
        if event.keyCode == 53 {
            onEscape?()
            return
        }
        super.keyDown(with: event)
    }
}
