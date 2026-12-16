import Foundation
import Metal
import LumenUIShaderTypes
#if canImport(UIKit)
import UIKit
#elseif canImport(AppKit)
import AppKit
#endif

/// A button that opens a Metal-drawn popup menu in one of five looks
/// (`LumenMenuStyle`). Use it as an action menu (`onSelect` runs the action)
/// or as a picker (`showsSelection`: the button shows the chosen item, which
/// gets a checkmark).
///
/// The menu is a separate Metal view placed over the window: on iOS over the
/// whole window, with taps outside closing it; on macOS in the window's
/// content view, closing on clicks outside and taking the keyboard (arrows,
/// Return, Escape, typing to jump to an item).
public final class LumenPopupButtonView: LumenControlView {

    /// Shown on the button (always for menus, until something is chosen for pickers).
    public var title: String = "" {
        didSet { titleChanged() }
    }

    public var items: [LumenMenuItem] = [] {
        didSet {
            if let selectedIndex, !items.indices.contains(selectedIndex) { self.selectedIndex = nil }
            titleChanged()
        }
    }

    public var menuStyle: LumenMenuStyle = .liquid

    /// The chosen item when `showsSelection` is true; it gets a checkmark.
    public var selectedIndex: Int? {
        didSet { titleChanged() }
    }

    /// Picker mode: the button shows the selected item's title.
    public var showsSelection = false {
        didSet { titleChanged() }
    }

    /// Called with the chosen item's index.
    public var onSelect: ((Int) -> Void)?
    public var onOpenChange: ((Bool) -> Void)?

    public private(set) var isOpen = false

    public override var isEnabled: Bool {
        didSet { if !isEnabled { dismissMenu() } }
    }

    public override var fragmentFunctionName: String { style.popupButtonFragment }

    private var menuView: LumenMenuView?
    private var openAmount: Float = 0
    private var lastTime: CFTimeInterval = 0
    private let titleMask = LumenTextMask()
    private var pressMoved = false

    #if canImport(UIKit)
    private var backdrop: UIView?
    #else
    private var eventMonitor: Any?
    private var menuPanel: NSWindow?
    #endif

    var displayedTitle: String {
        if showsSelection, let selectedIndex, items.indices.contains(selectedIndex) {
            return items[selectedIndex].title
        }
        return title
    }

    private func titleChanged() {
        updateAccessibility()
        invalidateIntrinsicContentSize()
        setNeedsRender()
    }

    // MARK: Init

    public override init(frame: CGRect) {
        super.init(frame: frame)
        titleMask.weight = 0.23
        setupInteraction()
        updateAccessibility()
    }

    public required init?(coder: NSCoder) {
        super.init(coder: coder)
        titleMask.weight = 0.23
        setupInteraction()
        updateAccessibility()
    }

    // MARK: Menu

    /// Opens the menu (no effect without a window or items).
    public func showMenu() {
        guard isEnabled, !isOpen, !items.isEmpty, window != nil else { return }
        guard let host = menuHost else { return }

        let anchorInHost = visualRect(of: self, in: host)
        let placement = LumenMenuView.place(items: items, style: menuStyle,
                                            anchor: anchorInHost, hostSize: host.bounds.size)
        let menu = LumenMenuView(frame: .zero)
        menu.style = style
        menu.reduceMotion = reduceMotion
        menu.items = items
        menu.checkedIndex = showsSelection ? selectedIndex : nil
        menu.apply(placement)
        menu.onChoose = { [weak self] index in self?.menuChose(index) }
        menu.onClosed = { [weak self] in self?.menuClosed() }
        install(menu, frame: placement.frame, in: host)
        menuView = menu
        menu.open()

        isOpen = true
        pressMoved = false
        onOpenChange?(true)
        setNeedsRender()
    }

    /// Closes the menu with its closing animation.
    public func dismissMenu() {
        menuView?.close()
    }

    private func menuChose(_ index: Int) {
        if showsSelection { selectedIndex = index }
        onSelect?(index)
    }

    private func menuClosed() {
        uninstallMenu()
        menuView = nil
        isOpen = false
        onOpenChange?(false)
        setNeedsRender()
        updateAccessibility()
    }

    // MARK: Animation

    public override func advanceAnimations(time: CFTimeInterval) -> Bool {
        let base = super.advanceAnimations(time: time)
        let target: Float = isOpen && !(menuView?.isClosing ?? true) ? 1 : 0
        if reduceMotion {
            openAmount = target
            lastTime = 0
            return base
        }
        let dt = lastTime == 0 ? 1.0 / 60.0 : min(time - lastTime, 0.1)
        lastTime = time
        openAmount += (target - openAmount) * Float(1 - exp(-dt * 16))
        if abs(target - openAmount) < 0.003 {
            openAmount = target
            lastTime = 0
            return base
        }
        return true
    }

    // MARK: Rendering

    private var fontSize: CGFloat { min(max(bounds.height * 0.4, 10), 15) }
    private var chevronSpace: CGFloat { 26 }

    public override func encodeUniforms(_ encoder: MTLRenderCommandEncoder, time: CFTimeInterval) {
        super.encodeUniforms(encoder, time: time)
        let scale = bounds.width > 0 ? metalLayer.drawableSize.width / bounds.width : 1
        titleMask.update(text: displayedTitle, fontSize: fontSize, scale: scale)

        var rect = titleMask.centeredRect
        // Left aligned after 12 points of padding, clipped before the chevron.
        rect.x = Float(-bounds.width * 0.5 + 12 - 2)
        let hasText = titleMask.texture != nil
        var info = LUPopupButtonInfo(
            textRect: rect,
            open: openAmount,
            hasText: hasText ? 1 : 0,
            chevronX: Float(bounds.width * 0.5 - chevronSpace * 0.5 - 2),
            padding: 0
        )
        encoder.setFragmentBytes(&info, length: MemoryLayout<LUPopupButtonInfo>.stride, index: 1)
        encoder.setFragmentTexture(hasText ? titleMask.texture : LumenTextMask.empty, index: 0)
    }

    private var preferredWidth: CGFloat {
        let widths = LumenTextAtlas.measure(items.map(\.title) + [title], fontSize: 14)
        return ceil((widths.max() ?? 40) + 12 + chevronSpace + 8)
    }

    #if canImport(UIKit)
    public override var intrinsicContentSize: CGSize { CGSize(width: preferredWidth, height: 34) }
    #else
    public override var intrinsicContentSize: NSSize { NSSize(width: preferredWidth, height: 30) }
    #endif

    // MARK: Accessibility

    private func updateAccessibility() {
        #if canImport(UIKit)
        accessibilityValue = showsSelection ? displayedTitle : nil
        #else
        setAccessibilityValue(showsSelection ? displayedTitle : nil)
        #endif
    }
}

// MARK: - Platform

#if canImport(UIKit)
extension LumenPopupButtonView {

    private var menuHost: UIView? { window }

    /// Point in the button converted to the menu view's coordinates.
    private func menuPoint(_ point: CGPoint) -> CGPoint? {
        guard let menuView else { return nil }
        return menuView.convert(point, from: self)
    }

    /// `view`'s bounds in `host`, top-down.
    private func visualRect(of view: UIView, in host: UIView) -> CGRect {
        view.convert(view.bounds, to: host)
    }

    private func install(_ menu: LumenMenuView, frame: CGRect, in host: UIView) {
        let backdrop = LumenMenuBackdrop(frame: host.bounds)
        backdrop.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        backdrop.onTouch = { [weak self] in self?.dismissMenu() }
        menu.frame = frame
        backdrop.addSubview(menu)
        host.addSubview(backdrop)
        self.backdrop = backdrop
    }

    private func uninstallMenu() {
        backdrop?.removeFromSuperview()
        backdrop = nil
    }

    private func setupInteraction() {
        isAccessibilityElement = true
        addGestureRecognizer(UIHoverGestureRecognizer(target: self, action: #selector(handleHover(_:))))
    }

    @objc private func handleHover(_ recognizer: UIHoverGestureRecognizer) {
        switch recognizer.state {
        case .began, .changed: hoverTarget = 1
        default: hoverTarget = 0
        }
    }

    // Press opens the menu; dragging into it and releasing chooses an item.
    public override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard isEnabled else { return }
        pressedTarget = 1
        showMenu()
    }

    public override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard let touch = touches.first, let point = menuPoint(touch.location(in: self)) else { return }
        if !bounds.insetBy(dx: -4, dy: -4).contains(touch.location(in: self)) { pressMoved = true }
        if pressMoved { menuView?.pointerMoved(to: point) }
    }

    public override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent?) {
        pressedTarget = 0
        guard pressMoved, let touch = touches.first, let point = menuPoint(touch.location(in: self)) else { return }
        menuView?.pointerReleased(at: point)
    }

    public override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent?) {
        pressedTarget = 0
    }

    public override var accessibilityLabel: String? {
        get { showsSelection ? title : (title.isEmpty ? "Menu" : title) }
        set { super.accessibilityLabel = newValue }
    }

    public override var accessibilityTraits: UIAccessibilityTraits {
        get { isEnabled ? .button : [.button, .notEnabled] }
        set { super.accessibilityTraits = newValue }
    }

    public override var accessibilityHint: String? {
        get { "Opens a menu" }
        set { super.accessibilityHint = newValue }
    }

    public override func accessibilityActivate() -> Bool {
        showMenu()
        return true
    }
}

/// Full-window catcher behind the menu: a touch outside the menu closes it.
final class LumenMenuBackdrop: UIView {
    var onTouch: (() -> Void)?

    override init(frame: CGRect) {
        super.init(frame: frame)
        backgroundColor = .clear
    }

    required init?(coder: NSCoder) {
        super.init(coder: coder)
        backgroundColor = .clear
    }

    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) {
        onTouch?()
    }
}
#else
extension LumenPopupButtonView {

    /// Layout happens in the window's content view; the menu itself lives
    /// in its own borderless child window above it.
    private var menuHost: NSView? { window?.contentView }

    /// Point in the button converted to the menu view (in its own window).
    private func menuPoint(_ point: CGPoint) -> CGPoint? {
        guard let menuView, let window, let panel = menuView.window else { return nil }
        let screenPoint = window.convertPoint(toScreen: convert(point, to: nil))
        return menuView.convert(panel.convertPoint(fromScreen: screenPoint), from: nil)
    }

    /// `view`'s bounds in `host`, top-down.
    private func visualRect(of view: NSView, in host: NSView) -> CGRect {
        var rect = view.convert(view.bounds, to: host)
        if !host.isFlipped {
            rect.origin.y = host.bounds.height - rect.maxY
        }
        return rect
    }

    private func install(_ menu: LumenMenuView, frame: CGRect, in host: NSView) {
        guard let window else { return }
        var hostFrame = frame
        if !host.isFlipped {
            hostFrame.origin.y = host.bounds.height - frame.maxY
        }
        let screenFrame = window.convertToScreen(host.convert(hostFrame, to: nil))

        let panel = LumenMenuPanel(contentRect: screenFrame)
        menu.frame = CGRect(origin: .zero, size: screenFrame.size)
        menu.autoresizingMask = [.width, .height]
        panel.contentView = menu
        window.addChildWindow(panel, ordered: .above)
        menuPanel = panel

        eventMonitor = NSEvent.addLocalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown, .otherMouseDown, .keyDown]) { [weak self] event in
            // NSEvent is not Sendable, so the main-actor block only reports
            // whether to pass the event on; the event itself never leaves here.
            let passOn = MainActor.assumeIsolated { () -> Bool in
                guard let self, let menu = self.menuView, !menu.isClosing else { return true }
                return self.handleMenuEvent(event, menu: menu) != nil
            }
            return passOn ? event : nil
        }
    }

    private func uninstallMenu() {
        if let eventMonitor { NSEvent.removeMonitor(eventMonitor) }
        eventMonitor = nil
        if let menuPanel {
            menuPanel.parent?.removeChildWindow(menuPanel)
            menuPanel.orderOut(nil)
        }
        menuPanel = nil
    }

    /// Clicks outside close the menu (and are swallowed, like system menus);
    /// keys drive it.
    private func handleMenuEvent(_ event: NSEvent, menu: LumenMenuView) -> NSEvent? {
        switch event.type {
        case .leftMouseDown, .rightMouseDown, .otherMouseDown:
            if event.window === menuPanel { return event }
            dismissMenu()
            // Swallow the click in our window (including on the button, which
            // would otherwise reopen the menu); let other windows have theirs.
            return event.window === window ? nil : event
        case .keyDown:
            switch event.keyCode {
            case 125: menu.moveHighlight(1)          // down
            case 126: menu.moveHighlight(-1)         // up
            case 36, 76, 49: menu.chooseHighlighted() // return, enter, space
            case 53: dismissMenu()                   // escape
            default:
                guard let characters = event.charactersIgnoringModifiers, !characters.isEmpty,
                      event.modifierFlags.intersection([.command, .control]).isEmpty else { return event }
                menu.typeSelect(characters, time: event.timestamp)
            }
            return nil
        default:
            return event
        }
    }

    private func setupInteraction() {}

    public override func updateTrackingAreas() {
        super.updateTrackingAreas()
        trackingAreas.forEach(removeTrackingArea)
        addTrackingArea(NSTrackingArea(rect: bounds,
                                       options: [.mouseEnteredAndExited, .activeInKeyWindow, .inVisibleRect],
                                       owner: self, userInfo: nil))
    }

    public override func mouseEntered(with event: NSEvent) { hoverTarget = 1 }
    public override func mouseExited(with event: NSEvent) { hoverTarget = 0 }
    public override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    // Press opens the menu; dragging into it and releasing chooses an item.
    public override func mouseDown(with event: NSEvent) {
        guard isEnabled else { return }
        pressedTarget = 1
        pressMoved = false
        showMenu()
    }

    public override func mouseDragged(with event: NSEvent) {
        let local = convert(event.locationInWindow, from: nil)
        if !bounds.insetBy(dx: -4, dy: -4).contains(local) { pressMoved = true }
        guard pressMoved, let point = menuPoint(local) else { return }
        menuView?.pointerMoved(to: point)
    }

    public override func mouseUp(with event: NSEvent) {
        pressedTarget = 0
        let local = convert(event.locationInWindow, from: nil)
        guard pressMoved, let point = menuPoint(local) else { return }
        menuView?.pointerReleased(at: point)
    }

    public override func isAccessibilityElement() -> Bool { true }
    public override func accessibilityRole() -> NSAccessibility.Role? { .popUpButton }
    public override func accessibilityLabel() -> String? { title.isEmpty ? "Menu" : title }

    public override func accessibilityPerformPress() -> Bool {
        showMenu()
        return true
    }

    public override func accessibilityPerformShowMenu() -> Bool {
        showMenu()
        return true
    }
}

/// Transparent, borderless window that holds an open menu above its parent
/// window. It never becomes key, so the app's window keeps the keyboard.
final class LumenMenuPanel: NSPanel {
    init(contentRect: NSRect) {
        super.init(contentRect: contentRect, styleMask: [.borderless, .nonactivatingPanel],
                   backing: .buffered, defer: false)
        isOpaque = false
        backgroundColor = .clear
        hasShadow = false
        level = .popUpMenu
        isReleasedWhenClosed = false
        hidesOnDeactivate = true
        collectionBehavior = [.transient, .ignoresCycle]
    }

    override var canBecomeKey: Bool { false }
    override var canBecomeMain: Bool { false }
}
#endif
