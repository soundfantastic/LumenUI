import Foundation
import Metal
import LumenUIShaderTypes
#if canImport(UIKit)
import UIKit
public typealias LumenPlatformTextField = UITextField
#elseif canImport(AppKit)
import AppKit
public typealias LumenPlatformTextField = NSTextField
#endif

/// Single-line text field with Metal-drawn chrome: an inset surface, a focus
/// bloom, a floating label, a soft light that follows the caret and an
/// error state that shakes.
///
/// Editing itself (keyboard, input methods, selection, copy and paste,
/// autocorrect, VoiceOver) is done by a transparent system text field on top,
/// available as `textField` for settings such as the keyboard or content type.
/// Use a height of about 60 points for the floating label; below 56 the title
/// acts as a plain placeholder.
public final class LumenTextFieldView: LumenControlView {

    public var text: String = "" {
        didSet {
            guard text != oldValue else { return }
            if fieldText != text { fieldText = text }
            updateCaretTarget()
            setNeedsRender()
        }
    }

    /// Floating label, and placeholder while the field is empty.
    public var title: String = "" {
        didSet {
            guard title != oldValue else { return }
            updateAccessibility()
            layoutField()
            setNeedsRender()
        }
    }

    /// Hides the text (password entry).
    public var isSecure = false {
        didSet { if isSecure != oldValue { applySecure() } }
    }

    /// Error state: the chrome turns `style.clipColor` and the field shakes once.
    public var isInvalid = false {
        didSet {
            guard isInvalid != oldValue else { return }
            if isInvalid && !reduceMotion { shakePending = true }
            updateAccessibility()
            setNeedsRender()
        }
    }

    public var onTextChange: ((String) -> Void)?
    /// Return key. On iOS the keyboard is dismissed as well.
    public var onSubmit: (() -> Void)?
    public var onFocusChange: ((Bool) -> Void)?

    public private(set) var hasFocus = false

    /// The system text field that does the editing.
    public private(set) var textField: LumenPlatformTextField

    public override var style: LumenStyle {
        didSet { applyColors() }
    }

    public override var isEnabled: Bool {
        didSet {
            textField.isEnabled = isEnabled
            if !isEnabled { unfocus() }
        }
    }

    public override var fragmentFunctionName: String { style.textFieldFragment }

    // MARK: Animation state

    private var focusAmount: Float = 0
    private var floatAmount: Float = 0
    private var labelVisible: Float = 1
    private var caretVisible: Float = 0
    private var invalidAmount: Float = 0
    private var caretX: CGFloat = 0
    private var caretTargetX: CGFloat = 0
    private var caretY: CGFloat = 0
    private var caretHeight: CGFloat = 18
    private var shakePending = false
    private var shakeStart: CFTimeInterval?
    private var shake: CGFloat = 0
    private var lastTime: CFTimeInterval = 0
    private let labelMask = LumenTextMask()

    #if canImport(AppKit) && !canImport(UIKit)
    private var selectionObserver: NSObjectProtocol?
    private var hoverArea: NSTrackingArea?
    #endif

    // MARK: Geometry (points, centered on the view, y up)

    /// Space around the field for the focus bloom.
    private let margin: CGFloat = 6
    private let paddingX: CGFloat = 14
    private let labelFloatSize: CGFloat = 11.5

    private var fieldRect: CGRect {
        let w = max(bounds.width - 2 * margin, 1)
        let h = max(bounds.height - 2 * margin, 1)
        return CGRect(x: -w * 0.5, y: -h * 0.5, width: w, height: h)
    }

    private var fontSize: CGFloat { min(16, max(fieldRect.height * 0.42, 10)) }

    /// The label floats above the text when there is room for both.
    private var floats: Bool { !title.isEmpty && fieldRect.height >= 44 }

    private var textCenterY: CGFloat {
        floats ? fieldRect.midY - fieldRect.height * 0.14 : fieldRect.midY
    }

    private var floatCenterY: CGFloat { fieldRect.maxY - fieldRect.height * 0.27 }

    private var textBoxHeight: CGFloat {
        #if canImport(UIKit)
        return ceil(fontSize * 1.4)
        #else
        return ceil(fontSize * 1.25)
        #endif
    }

    // MARK: Init

    public override init(frame: CGRect) {
        textField = Self.makeField(secure: false)
        super.init(frame: frame)
        setup()
    }

    public required init?(coder: NSCoder) {
        textField = Self.makeField(secure: false)
        super.init(coder: coder)
        setup()
    }

    private func setup() {
        labelMask.weight = 0.23   // medium
        install(textField)
        setupInteraction()
        applyColors()
        updateAccessibility()
    }

    // MARK: Focus

    public func focus() {
        #if canImport(UIKit)
        textField.becomeFirstResponder()
        #else
        window?.makeFirstResponder(textField)
        #endif
    }

    public func unfocus() {
        guard hasFocus else { return }
        #if canImport(UIKit)
        textField.resignFirstResponder()
        #else
        window?.makeFirstResponder(nil)
        #endif
    }

    private func setFocused(_ focused: Bool) {
        guard focused != hasFocus else { return }
        hasFocus = focused
        #if canImport(AppKit) && !canImport(UIKit)
        if let selectionObserver {
            NotificationCenter.default.removeObserver(selectionObserver)
            self.selectionObserver = nil
        }
        if focused, let editor = textField.currentEditor() {
            selectionObserver = NotificationCenter.default.addObserver(
                forName: NSTextView.didChangeSelectionNotification, object: editor, queue: .main
            ) { [weak self] _ in
                MainActor.assumeIsolated { self?.updateCaretTarget() }
            }
        }
        #endif
        applyColors()
        updateCaretTarget()
        onFocusChange?(focused)
        setNeedsRender()
    }

    // MARK: Text

    private var fieldText: String {
        get {
            #if canImport(UIKit)
            return textField.text ?? ""
            #else
            return textField.stringValue
            #endif
        }
        set {
            #if canImport(UIKit)
            textField.text = newValue
            #else
            textField.stringValue = newValue
            #endif
        }
    }

    private func fieldDidChange() {
        let newText = fieldText
        guard newText != text else {
            updateCaretTarget()
            return
        }
        text = newText
        onTextChange?(newText)
    }

    // MARK: Layout

    private func viewRect(_ r: CGRect) -> CGRect {
        #if canImport(UIKit)
        return CGRect(x: r.minX + bounds.width * 0.5, y: bounds.height * 0.5 - r.maxY,
                      width: r.width, height: r.height)
        #else
        return CGRect(x: r.minX + bounds.width * 0.5, y: r.minY + bounds.height * 0.5,
                      width: r.width, height: r.height)
        #endif
    }

    private func layoutField() {
        let f = fieldRect
        let box = CGRect(x: f.minX + paddingX + shake, y: textCenterY - textBoxHeight * 0.5,
                         width: max(f.width - 2 * paddingX, 1), height: textBoxHeight)
        textField.frame = viewRect(box)
        let size = fontSize
        if textField.font?.pointSize != size {
            textField.font = .systemFont(ofSize: size)
        }
        updateCaretTarget()
    }

    #if canImport(UIKit)
    public override func layoutSubviews() {
        super.layoutSubviews()
        layoutField()
    }

    public override var intrinsicContentSize: CGSize {
        CGSize(width: UIView.noIntrinsicMetric, height: 60)
    }
    #else
    public override func layout() {
        super.layout()
        layoutField()
    }

    public override var intrinsicContentSize: NSSize {
        NSSize(width: NSView.noIntrinsicMetric, height: 60)
    }
    #endif

    // MARK: Caret

    /// Caret rect in centered, y-up points, while editing.
    private func caretRect() -> CGRect? {
        guard hasFocus else { return nil }
        #if canImport(UIKit)
        guard let range = textField.selectedTextRange else { return nil }
        let r = textField.convert(textField.caretRect(for: range.end), to: self)
        return CGRect(x: r.minX - bounds.width * 0.5, y: bounds.height * 0.5 - r.maxY,
                      width: r.width, height: r.height)
        #else
        guard let editor = textField.currentEditor() as? NSTextView, let window else { return nil }
        let selection = editor.selectedRange()
        var actual = NSRange()
        let screenRect = editor.firstRect(forCharacterRange: NSRange(location: selection.location + selection.length,
                                                                     length: 0),
                                          actualRange: &actual)
        guard screenRect != .zero else { return nil }
        let r = convert(window.convertFromScreen(screenRect), from: nil)
        return CGRect(x: r.minX - bounds.width * 0.5, y: r.minY - bounds.height * 0.5,
                      width: r.width, height: r.height)
        #endif
    }

    private func updateCaretTarget() {
        if let r = caretRect() {
            caretTargetX = r.midX - shake
            caretY = r.midY
            caretHeight = max(r.height, fontSize)
        } else {
            caretTargetX = fieldRect.minX + paddingX
            caretY = textCenterY
            caretHeight = fontSize * 1.2
        }
        setNeedsRender()
    }

    // MARK: Appearance

    #if canImport(UIKit)
    private func color(_ c: SIMD4<Float>) -> UIColor {
        UIColor(red: CGFloat(c.x), green: CGFloat(c.y), blue: CGFloat(c.z), alpha: CGFloat(c.w))
    }
    #else
    private func color(_ c: SIMD4<Float>) -> NSColor {
        NSColor(srgbRed: CGFloat(c.x), green: CGFloat(c.y), blue: CGFloat(c.z), alpha: CGFloat(c.w))
    }
    #endif

    private func applyColors() {
        textField.textColor = color(style.labelColor)
        #if canImport(UIKit)
        textField.tintColor = color(style.accent)
        #else
        // The field editor is shared by the window, so only tint it while ours.
        if hasFocus, let editor = textField.currentEditor() as? NSTextView {
            editor.insertionPointColor = color(style.accent)
        }
        #endif
    }

    private func updateAccessibility() {
        let hint = isInvalid ? "Invalid entry" : nil
        #if canImport(UIKit)
        isAccessibilityElement = false
        textField.accessibilityLabel = title
        textField.accessibilityHint = hint
        #else
        textField.setAccessibilityLabel(title)
        textField.setAccessibilityHelp(hint)
        #endif
    }

    // MARK: Animation

    public override func advanceAnimations(time: CFTimeInterval) -> Bool {
        let base = super.advanceAnimations(time: time)
        if shakePending {
            shakePending = false
            shakeStart = time
        }

        let focusTarget: Float = hasFocus ? 1 : 0
        let floatTarget: Float = floats && (hasFocus || !text.isEmpty) ? 1 : 0
        let visibleTarget: Float = floats || text.isEmpty ? 1 : 0
        let invalidTarget: Float = isInvalid ? 1 : 0

        if reduceMotion {
            focusAmount = focusTarget
            floatAmount = floatTarget
            labelVisible = visibleTarget
            caretVisible = focusTarget
            invalidAmount = invalidTarget
            caretX = caretTargetX
            if shakeStart != nil {
                shakeStart = nil
                shake = 0
                layoutField()
            }
            lastTime = 0
            return base
        }

        let dt = lastTime == 0 ? 1.0 / 60.0 : min(time - lastTime, 0.1)
        lastTime = time

        func approach(_ value: inout Float, _ target: Float, rate: Double) -> Bool {
            value += (target - value) * Float(1 - exp(-dt * rate))
            if abs(target - value) < 0.002 {
                value = target
                return false
            }
            return true
        }

        var moving = false
        moving = approach(&focusAmount, focusTarget, rate: 14) || moving
        moving = approach(&floatAmount, floatTarget, rate: 16) || moving
        moving = approach(&labelVisible, visibleTarget, rate: 20) || moving
        moving = approach(&caretVisible, focusTarget, rate: 18) || moving
        moving = approach(&invalidAmount, invalidTarget, rate: 12) || moving

        if caretVisible < 0.01 {
            caretX = caretTargetX
        } else {
            caretX += (caretTargetX - caretX) * CGFloat(1 - exp(-dt * 24))
            if abs(caretTargetX - caretX) < 0.05 {
                caretX = caretTargetX
            } else {
                moving = true
            }
        }

        if let start = shakeStart {
            let t = time - start
            if t > 0.6 {
                shakeStart = nil
                shake = 0
            } else {
                shake = CGFloat(sin(t * 2 * .pi * 7) * 4 * exp(-t * 6))
                moving = true
            }
            layoutField()
        }

        if !moving { lastTime = 0 }
        return base || moving
    }

    // MARK: Rendering

    public override func encodeUniforms(_ encoder: MTLRenderCommandEncoder, time: CFTimeInterval) {
        super.encodeUniforms(encoder, time: time)

        let scale = bounds.width > 0 ? metalLayer.drawableSize.width / bounds.width : 1
        let f = fieldRect
        let size = fontSize
        labelMask.update(text: title, fontSize: size, scale: scale)

        // The mask has 2 points of padding around the text.
        let maskSize = labelMask.size
        let pad: CGFloat = 2
        let s = labelFloatSize / size
        let rest = SIMD4<Float>(Float(f.minX + paddingX - pad), Float(textCenterY - maskSize.height * 0.5),
                                Float(maskSize.width), Float(maskSize.height))
        let floated = SIMD4<Float>(Float(f.minX + paddingX - pad * s), Float(floatCenterY - maskSize.height * s * 0.5),
                                   Float(maskSize.width * s), Float(maskSize.height * s))
        let hasLabel = !title.isEmpty && labelMask.texture != nil

        var info = LUTextFieldInfo(
            field: SIMD4<Float>(Float(f.minX), Float(f.minY), Float(f.width), Float(f.height)),
            labelRest: rest,
            labelFloat: floated,
            errorColor: style.clipColor,
            caret: SIMD2<Float>(Float(caretX), Float(caretY)),
            focus: focusAmount,
            floatAmount: floatAmount,
            labelVisible: labelVisible,
            caretVisible: caretVisible,
            caretHeight: Float(caretHeight),
            invalid: invalidAmount,
            shake: Float(shake),
            cornerRadius: Float(min(12, f.height * 0.3)),
            hasLabel: hasLabel ? 1 : 0,
            padding: 0
        )
        encoder.setFragmentBytes(&info, length: MemoryLayout<LUTextFieldInfo>.stride, index: 1)
        encoder.setFragmentTexture(hasLabel ? labelMask.texture : LumenTextMask.empty, index: 0)
    }
}

// MARK: - Platform

#if canImport(UIKit)
extension LumenTextFieldView: UITextFieldDelegate, UIGestureRecognizerDelegate {

    private static func makeField(secure: Bool) -> UITextField {
        let field = UITextField(frame: .zero)
        field.borderStyle = .none
        field.backgroundColor = .clear
        field.returnKeyType = .done
        field.isSecureTextEntry = secure
        return field
    }

    private func install(_ field: UITextField) {
        field.delegate = self
        field.addTarget(self, action: #selector(editingChanged), for: .editingChanged)
        addSubview(field)
    }

    private func applySecure() {
        textField.isSecureTextEntry = isSecure
    }

    private func setupInteraction() {
        let tap = UITapGestureRecognizer(target: self, action: #selector(handleTap))
        tap.delegate = self
        addGestureRecognizer(tap)
        addGestureRecognizer(UIHoverGestureRecognizer(target: self, action: #selector(handleHover(_:))))
    }

    @objc private func editingChanged() {
        fieldDidChange()
    }

    @objc private func handleTap() {
        if isEnabled && !hasFocus { focus() }
    }

    @objc private func handleHover(_ recognizer: UIHoverGestureRecognizer) {
        switch recognizer.state {
        case .began, .changed: hoverTarget = 1
        default: hoverTarget = 0
        }
    }

    /// Touches on the text field itself place the cursor; leave them alone.
    public func gestureRecognizer(_ gestureRecognizer: UIGestureRecognizer, shouldReceive touch: UITouch) -> Bool {
        !(touch.view?.isDescendant(of: textField) ?? false)
    }

    public func textFieldDidBeginEditing(_ textField: UITextField) {
        setFocused(true)
    }

    public func textFieldDidEndEditing(_ textField: UITextField) {
        setFocused(false)
    }

    public func textFieldDidChangeSelection(_ textField: UITextField) {
        updateCaretTarget()
    }

    public func textFieldShouldReturn(_ textField: UITextField) -> Bool {
        onSubmit?()
        textField.resignFirstResponder()
        return false
    }
}
#else
/// Text fields that report when they gain keyboard focus. AppKit only tells
/// the delegate when typing begins, not when the field is focused.
@MainActor
private protocol LumenFocusReporting: AnyObject {
    var onFocus: (() -> Void)? { get set }
}

private final class LumenFocusTextField: NSTextField, LumenFocusReporting {
    var onFocus: (() -> Void)?

    override func becomeFirstResponder() -> Bool {
        let accepted = super.becomeFirstResponder()
        if accepted { onFocus?() }
        return accepted
    }
}

private final class LumenFocusSecureTextField: NSSecureTextField, LumenFocusReporting {
    var onFocus: (() -> Void)?

    override func becomeFirstResponder() -> Bool {
        let accepted = super.becomeFirstResponder()
        if accepted { onFocus?() }
        return accepted
    }
}

extension LumenTextFieldView: NSTextFieldDelegate {

    private static func makeField(secure: Bool) -> NSTextField {
        let field: NSTextField = secure ? LumenFocusSecureTextField(frame: .zero) : LumenFocusTextField(frame: .zero)
        field.isBordered = false
        field.isBezeled = false
        field.drawsBackground = false
        field.focusRingType = .none
        field.usesSingleLineMode = true
        field.lineBreakMode = .byClipping
        field.cell?.isScrollable = true
        field.cell?.wraps = false
        return field
    }

    private func install(_ field: NSTextField) {
        field.delegate = self
        (field as? LumenFocusReporting)?.onFocus = { [weak self] in
            self?.setFocused(true)
        }
        addSubview(field)
    }

    private func applySecure() {
        let old = textField
        let wasFocused = hasFocus
        let replacement = Self.makeField(secure: isSecure)
        replacement.stringValue = old.stringValue
        replacement.isEnabled = old.isEnabled
        old.delegate = nil
        (old as? LumenFocusReporting)?.onFocus = nil
        if wasFocused {
            window?.makeFirstResponder(nil)
        }
        old.removeFromSuperview()
        textField = replacement
        install(replacement)
        applyColors()
        updateAccessibility()
        layoutField()
        if wasFocused { focus() }
    }

    private func setupInteraction() {}

    public override func updateTrackingAreas() {
        super.updateTrackingAreas()
        if let hoverArea { removeTrackingArea(hoverArea) }
        let area = NSTrackingArea(rect: bounds,
                                  options: [.mouseEnteredAndExited, .activeInKeyWindow, .inVisibleRect],
                                  owner: self, userInfo: nil)
        addTrackingArea(area)
        hoverArea = area
    }

    public override func mouseEntered(with event: NSEvent) { hoverTarget = 1 }
    public override func mouseExited(with event: NSEvent) { hoverTarget = 0 }

    public override func mouseDown(with event: NSEvent) {
        if isEnabled { focus() }
    }

    public override func resetCursorRects() {
        addCursorRect(bounds, cursor: .iBeam)
    }

    public func controlTextDidChange(_ obj: Notification) {
        fieldDidChange()
    }

    public func controlTextDidEndEditing(_ obj: Notification) {
        if let movement = obj.userInfo?["NSTextMovement"] as? Int,
           movement == NSTextMovement.return.rawValue {
            onSubmit?()
        }
        // After Return the field can keep keyboard focus; check once AppKit settles.
        DispatchQueue.main.async { [weak self] in
            MainActor.assumeIsolated {
                guard let self else { return }
                let editing = self.textField.currentEditor() != nil
                if !editing, let editor = self.window?.fieldEditor(false, for: nil) as? NSTextView {
                    editor.insertionPointColor = .textColor   // shared editor: restore the default
                }
                self.setFocused(editing)
            }
        }
    }
}
#endif
