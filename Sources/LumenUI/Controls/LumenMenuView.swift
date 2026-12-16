import Foundation
import Metal
import LumenUIShaderTypes
#if canImport(UIKit)
import UIKit
#elseif canImport(AppKit)
import AppKit
#endif

/// The floating part of a popup menu: one Metal view placed over the window
/// by `LumenPopupButtonView`. It covers the button and the menu (plus room
/// for shadows), lays out up to 16 item slots every frame for the current
/// look, and handles pointer, touch, keyboard and accessibility input.
///
/// All geometry here is in the view's own coordinates, top-down (the view is
/// flipped on macOS), and converted to the shader's centered, y-up space
/// when encoding.
final class LumenMenuView: LumenControlView {

    // MARK: Configuration

    var items: [LumenMenuItem] = [] {
        didSet { setNeedsRender() }
    }

    var menuStyle: LumenMenuStyle = .liquid {
        didSet { setNeedsRender() }
    }

    /// Item shown with a checkmark (the current selection of a picker).
    var checkedIndex: Int? {
        didSet {
            if let checkedIndex { drumScroll = Double(checkedIndex) }
            drumTarget = drumScroll
            setNeedsRender()
        }
    }

    /// The popup button, in this view's coordinates.
    var anchor: CGRect = .zero
    /// The menu panel when fully open (drum and the default looks).
    var panel: CGRect = .zero
    /// Fan: +1 fans to the right of the button, -1 to the left.
    var fanSide: CGFloat = 1
    var opensUpward = false

    var onChoose: ((Int) -> Void)?
    var onClosed: (() -> Void)?

    override var fragmentFunctionName: String {
        "\(style.menuFragmentPrefix)_\(menuStyle.rawValue)_fragment"
    }

    // MARK: Metrics

    static let rowHeight: CGFloat = 34
    static let padding: CGFloat = 6
    static let fontSize: CGFloat = 14
    static let iconSize: CGFloat = 16
    static let drumRows = 7
    static let fanCardHeight: CGFloat = 38
    static let maxSlots = Int(LU_MENU_MAX)
    static let maxFanItems = 8
    static let margin: CGFloat = 22

    private var hasIcons: Bool { items.contains { $0.systemImage != nil } }

    /// Width of the widest row: icon, title, checkmark and padding.
    static func contentWidth(for items: [LumenMenuItem]) -> CGFloat {
        let widths = LumenTextAtlas.measure(items.map(\.title), fontSize: fontSize)
        let hasIcons = items.contains { $0.systemImage != nil }
        return (widths.max() ?? 0) + 14 + (hasIcons ? iconSize + 9 : 0) + 40
    }

    // MARK: Placement

    struct Placement {
        var frame: CGRect      // in the host view, top-down
        var anchor: CGRect     // in the menu view
        var panel: CGRect      // in the menu view
        var upward: Bool
        var fanSide: CGFloat
        var style: LumenMenuStyle
    }

    /// Where the menu goes for a button at `anchor` in a host of `hostSize`
    /// (both top-down): below the button, or above when there is more room.
    static func place(items: [LumenMenuItem], style requested: LumenMenuStyle,
                      anchor: CGRect, hostSize: CGSize) -> Placement {
        let style: LumenMenuStyle = requested == .fan && items.count > maxFanItems ? .liquid : requested
        let available = max(hostSize.width - 16, 120)
        let width = min(max(contentWidth(for: items), anchor.width, 140), available)
        var panel: CGRect
        var upward = false
        var side: CGFloat = 1

        switch style {
        case .drum:
            let rows = max(min(items.count, drumRows), 3)
            let height = CGFloat(rows) * rowHeight + 2 * padding
            let y = min(max(anchor.midY - height * 0.5, 8), max(hostSize.height - 8 - height, 8))
            panel = CGRect(x: anchor.minX, y: y, width: width, height: height)
        case .fan:
            side = anchor.midX < hostSize.width * 0.5 ? 1 : -1
            let pivot = CGPoint(x: anchor.midX, y: anchor.midY)
            let count = min(items.count, maxFanItems)
            let cardWidth = min(max(contentWidth(for: items) - 20, 110), available)
            let reach = max(cardWidth, fanCardHeight) * 0.5 + 18
            panel = CGRect(origin: pivot, size: .zero)
            for index in 0..<count {
                let card = fanCard(index, count: count, pivot: pivot, side: side, progress: 1, lift: 1)
                panel = panel.union(CGRect(x: card.center.x - reach, y: card.center.y - reach,
                                           width: 2 * reach, height: 2 * reach))
            }
        default:
            let height = CGFloat(min(items.count, maxSlots)) * rowHeight + 2 * padding
            let below = hostSize.height - anchor.maxY - 8
            let above = anchor.minY - 8
            upward = below < height + 6 && above > below
            let y = upward ? max(anchor.minY - 6 - height, 8) : anchor.maxY + 6
            panel = CGRect(x: anchor.minX, y: y, width: width, height: height)
        }

        if style != .fan {
            panel.origin.x = min(max(panel.minX, 8), max(hostSize.width - 8 - panel.width, 8))
        }
        let bounds = CGRect(origin: .zero, size: hostSize)
        let frame = anchor.union(panel).insetBy(dx: -margin, dy: -margin).intersection(bounds).integral
        return Placement(frame: frame,
                         anchor: anchor.offsetBy(dx: -frame.minX, dy: -frame.minY),
                         panel: panel.offsetBy(dx: -frame.minX, dy: -frame.minY),
                         upward: upward, fanSide: side, style: style)
    }

    func apply(_ placement: Placement) {
        anchor = placement.anchor
        panel = placement.panel
        opensUpward = placement.upward
        fanSide = placement.fanSide
        menuStyle = placement.style
    }

    /// Fan card `index`: center and clockwise rotation (top-down).
    static func fanCard(_ index: Int, count: Int, pivot: CGPoint, side: CGFloat,
                        progress e: CGFloat, lift: CGFloat) -> (center: CGPoint, rotation: CGFloat) {
        let angle = (14 + CGFloat(index) * 21) * .pi / 180 * e
        let radius = (100 + CGFloat(count) * 9 + lift * 12) * e
        let center = CGPoint(x: pivot.x + side * cos(angle) * radius,
                             y: pivot.y + sin(angle) * radius + 10 * e)
        return (center, side * angle * 0.35)
    }

    // MARK: State

    private(set) var openAmount: Float = 0
    private var openTarget: Float = 0
    private var closedNotified = true
    private var lastTime: CFTimeInterval = 0

    /// Highlighted item index (pointer or keyboard).
    private(set) var highlighted: Int?
    private var pointer: CGPoint?
    private var pressStart: CGPoint?

    private var chosenIndex: Int?
    private var chosenPending = false
    private var chosenStart: CFTimeInterval?
    private var chosenFlash: Float = 0

    // Liquid highlight edges (top-down y) and whether they are placed yet.
    private var pillTop: CGFloat = 0
    private var pillBottom: CGFloat = 0
    private var pillPlaced = false
    // Spotlight
    private var lightY: CGFloat?
    // Fan
    private var lift: [CGFloat] = []
    // Unfold
    private var unfoldHighlightY: CGFloat?
    // Drum: the item index under the lens, fractional while turning.
    private var drumScroll: Double = 0
    private var drumTarget: Double = 0
    private var drumDragging = false
    private var drumVelocity: Double = 0
    private var lastDragY: CGFloat = 0
    private var lastDragTime: CFTimeInterval = 0
    private var lastScrollTime: CFTimeInterval = 0
    private var scrollAccumulator: CGFloat = 0

    private var checkProgress: Float = 0

    private let textAtlas = LumenTextAtlas()
    private let iconAtlas = LumenIconAtlas()

    private struct Slot {
        var index: Int
        var center: CGPoint      // top-down
        var size: CGSize
        var rotation: CGFloat    // clockwise
        var squash: CGFloat
        var alpha: CGFloat
        var emphasis: CGFloat
    }

    private var slots: [Slot] = []

    // MARK: Init

    override init(frame: CGRect) {
        super.init(frame: frame)
        setupPlatform()
    }

    required init?(coder: NSCoder) {
        super.init(coder: coder)
        setupPlatform()
    }

    // MARK: Opening and closing

    func open() {
        openTarget = 1
        closedNotified = false
        checkProgress = 0
        if reduceMotion { openAmount = 1 }
        setNeedsRender()
        announceOpened()
    }

    func close() {
        guard openTarget != 0 else { return }
        openTarget = 0
        if reduceMotion { openAmount = 0 }
        setNeedsRender()
    }

    /// Tests: jump to fully open with settled animations.
    func snapOpen() {
        openTarget = 1
        openAmount = 1
        closedNotified = false
        checkProgress = 1
        lift = Array(repeating: 0, count: items.count)
        if let highlighted { lift[highlighted] = 1 }
    }

    var isClosing: Bool { openTarget == 0 }

    func choose(_ index: Int) {
        guard openTarget == 1, chosenIndex == nil, items.indices.contains(index), items[index].isEnabled else { return }
        chosenIndex = index
        highlighted = index
        chosenPending = true
        setNeedsRender()
    }

    // MARK: Input (top-down view coordinates)

    /// Index of the item at `point`, if any.
    func itemIndex(at point: CGPoint) -> Int? {
        for slot in slots.reversed() where slot.alpha > 0.3 {
            let dx = point.x - slot.center.x
            let dy = point.y - slot.center.y
            // Into the slot's frame (undo the clockwise rotation).
            let c = cos(slot.rotation)
            let s = sin(slot.rotation)
            let lx = c * dx + s * dy
            let ly = -s * dx + c * dy
            if abs(lx) <= slot.size.width * 0.5 && abs(ly) <= slot.size.height * 0.5 * max(slot.squash, 0.3) {
                return slot.index
            }
        }
        return nil
    }

    private func isInsideMenu(_ point: CGPoint) -> Bool {
        if menuStyle == .fan { return itemIndex(at: point) != nil }
        return panel.contains(point)
    }

    func pointerMoved(to point: CGPoint?) {
        pointer = point
        if menuStyle != .drum {
            if let point, let index = itemIndex(at: point), items[index].isEnabled {
                highlighted = index
            } else if point != nil, menuStyle == .fan || menuStyle == .liquid {
                highlighted = nil
            }
        }
        setNeedsRender()
    }

    /// Press-drag-release from the button: release over an item chooses it.
    func pointerReleased(at point: CGPoint) {
        if let index = itemIndex(at: point) {
            if menuStyle == .drum && index != Int(drumScroll.rounded()) {
                drumTarget = Double(index)
                setNeedsRender()
            } else {
                choose(index)
            }
        }
    }

    func pressBegan(at point: CGPoint, time: CFTimeInterval) {
        pressStart = point
        // Outside the menu (including the button itself): close.
        guard isInsideMenu(point) else {
            close()
            return
        }
        if menuStyle == .drum {
            drumDragging = true
            drumVelocity = 0
            lastDragY = point.y
            lastDragTime = time
        }
        pointerMoved(to: point)
    }

    func pressMoved(to point: CGPoint, time: CFTimeInterval) {
        if menuStyle == .drum && drumDragging {
            let dy = point.y - lastDragY
            let dt = max(time - lastDragTime, 1.0 / 240.0)
            drumScroll = clampDrum(drumScroll - Double(dy / Self.rowHeight))
            drumVelocity = drumVelocity * 0.6 + (-Double(dy / Self.rowHeight) / dt) * 0.4
            lastDragY = point.y
            lastDragTime = time
            setNeedsRender()
            return
        }
        pointerMoved(to: point)
    }

    func pressEnded(at point: CGPoint) {
        defer { pressStart = nil }
        if menuStyle == .drum {
            drumDragging = false
            let moved = pressStart.map { abs($0.y - point.y) > 6 } ?? false
            if moved {
                drumTarget = clampDrum((drumScroll + drumVelocity * 0.12).rounded())
                setNeedsRender()
                return
            }
        }
        guard isInsideMenu(point) else { return }
        pointerReleased(at: point)
    }

    /// Wheel or trackpad: turns the drum, or moves the highlight elsewhere.
    func scrolled(by deltaY: CGFloat, precise: Bool, time: CFTimeInterval) {
        if menuStyle == .drum {
            let rows = precise ? -Double(deltaY / Self.rowHeight) : (deltaY > 0 ? -1 : 1)
            drumScroll = clampDrum(drumScroll + rows)
            drumTarget = drumScroll
            lastScrollTime = time
            setNeedsRender()
        } else {
            scrollAccumulator += deltaY
            while abs(scrollAccumulator) >= (precise ? 18 : 1) {
                moveHighlight(scrollAccumulator > 0 ? -1 : 1)
                scrollAccumulator -= scrollAccumulator > 0 ? (precise ? 18 : 1) : -(precise ? 18 : 1)
            }
        }
    }

    private func clampDrum(_ value: Double) -> Double {
        min(max(value, 0), Double(max(items.count - 1, 0)))
    }

    /// Arrow keys: next or previous enabled item.
    func moveHighlight(_ step: Int) {
        if menuStyle == .drum {
            drumTarget = clampDrum(drumTarget.rounded() + Double(step))
            setNeedsRender()
            return
        }
        guard !items.isEmpty else { return }
        var index = highlighted ?? (step > 0 ? -1 : items.count)
        for _ in 0..<items.count {
            index += step
            guard items.indices.contains(index) else { return }
            if items[index].isEnabled {
                highlighted = index
                setNeedsRender()
                return
            }
        }
    }

    func chooseHighlighted() {
        if menuStyle == .drum {
            choose(Int(drumTarget.rounded()))
        } else if let highlighted {
            choose(highlighted)
        }
    }

    private var typeSelectBuffer = ""
    private var typeSelectTime: CFTimeInterval = 0

    /// Typing jumps to the first item starting with the typed letters.
    func typeSelect(_ characters: String, time: CFTimeInterval) {
        if time - typeSelectTime > 1 { typeSelectBuffer = "" }
        typeSelectTime = time
        typeSelectBuffer += characters.lowercased()
        guard let index = items.firstIndex(where: { $0.isEnabled && $0.title.lowercased().hasPrefix(typeSelectBuffer) }) else {
            return
        }
        if menuStyle == .drum {
            drumTarget = Double(index)
        } else {
            highlighted = index
        }
        setNeedsRender()
    }

    // MARK: Animation

    override func advanceAnimations(time: CFTimeInterval) -> Bool {
        let base = super.advanceAnimations(time: time)
        let dt = lastTime == 0 ? 1.0 / 60.0 : min(time - lastTime, 0.1)
        lastTime = time
        var moving = false

        func approach(_ value: inout CGFloat, _ target: CGFloat, rate: Double) -> Bool {
            if reduceMotion {
                value = target
                return false
            }
            value += (target - value) * CGFloat(1 - exp(-dt * rate))
            if abs(target - value) < 0.05 {
                value = target
                return false
            }
            return true
        }

        // Open / close
        if reduceMotion {
            openAmount = openTarget
        } else {
            let rate = openTarget > openAmount ? 11.0 : 16.0
            openAmount += (openTarget - openAmount) * Float(1 - exp(-dt * rate))
            if abs(openTarget - openAmount) < 0.003 {
                openAmount = openTarget
            } else {
                moving = true
            }
        }
        if openTarget == 0 && openAmount == 0 && !closedNotified {
            closedNotified = true
            DispatchQueue.main.async { [weak self] in
                MainActor.assumeIsolated { self?.onClosed?() }
            }
        }

        if openTarget == 1 && openAmount > 0.6 && checkProgress < 1 {
            checkProgress = reduceMotion ? 1 : min(checkProgress + Float(dt / 0.28), 1)
            moving = true
        }

        // Choosing: a short flash, then close.
        if chosenPending {
            chosenPending = false
            chosenStart = time
        }
        if let start = chosenStart, let index = chosenIndex {
            let t = time - start
            chosenFlash = Float(max(0, 1 - t / 0.2))
            if t >= 0.16 && openTarget == 1 {
                onChoose?(index)
                close()
            }
            moving = true
        }

        // Drum turning
        if menuStyle == .drum && !drumDragging {
            // Settle on a row once the wheel or trackpad has been still briefly.
            if time - lastScrollTime > 0.12 {
                drumTarget = clampDrum(drumTarget.rounded())
                var current = CGFloat(drumScroll)
                if approach(&current, CGFloat(drumTarget), rate: 14) { moving = true }
                drumScroll = abs(Double(current) - drumTarget) < 0.002 ? drumTarget : Double(current)
            }
            highlighted = Int(drumScroll.rounded())
        }

        // Fan lift
        if lift.count != items.count { lift = Array(repeating: 0, count: items.count) }
        for index in lift.indices {
            let target: CGFloat = highlighted == index && openAmount > 0.5 ? 1 : 0
            if approach(&lift[index], target, rate: 16) { moving = true }
        }

        // Liquid pill: the leading edge is fast, the trailing one lags.
        if let highlighted, let row = rowRect(highlighted) {
            let top = row.minY + 2
            let bottom = row.maxY - 2
            if !pillPlaced {
                pillTop = top
                pillBottom = bottom
                pillPlaced = true
            }
            let down = top > pillTop
            if approach(&pillTop, top, rate: down ? 13 : 30) { moving = true }
            if approach(&pillBottom, bottom, rate: down ? 30 : 13) { moving = true }
        }

        // Spotlight: the light follows the pointer, else the highlighted row.
        if menuStyle == .spotlight {
            var target = panel.minY + Self.padding + Self.rowHeight * 0.5
            if let pointer, pointer.x > panel.minX - 24, pointer.x < panel.maxX + 24 {
                target = min(max(pointer.y, panel.minY + Self.padding), panel.maxY - Self.padding)
            } else if let highlighted, let row = rowRect(highlighted) {
                target = row.midY
            }
            var y = lightY ?? target
            if approach(&y, target, rate: 12) { moving = true }
            lightY = y
            if pointer != nil {
                let nearest = Int(((y - panel.minY - Self.padding) / Self.rowHeight).rounded(.down))
                if items.indices.contains(nearest), items[nearest].isEnabled { highlighted = nearest }
            }
        }

        // Unfold: the highlight glides.
        if menuStyle == .unfold, let highlighted, let row = rowRect(highlighted) {
            var y = unfoldHighlightY ?? row.midY
            if approach(&y, row.midY, rate: 20) { moving = true }
            unfoldHighlightY = y
        }

        if !moving { lastTime = 0 }
        return base || moving
    }

    /// Row rect of an item in the default looks (top-down).
    private func rowRect(_ index: Int) -> CGRect? {
        guard index >= 0, index < min(items.count, Self.maxSlots) else { return nil }
        return CGRect(x: panel.minX + 4, y: panel.minY + Self.padding + CGFloat(index) * Self.rowHeight,
                      width: panel.width - 8, height: Self.rowHeight)
    }

    // MARK: Layout per look

    private var eased: CGFloat {
        let t = CGFloat(min(max(openAmount, 0), 1))
        return 1 - pow(1 - t, 3)
    }

    /// The panel as drawn now, and the slots in drawing order.
    private func layoutSlots() -> (panel: CGRect, highlight: CGRect?) {
        let e = eased
        let o = CGFloat(openAmount)
        slots.removeAll(keepingCapacity: true)
        let count = min(items.count, Self.maxSlots)

        switch menuStyle {
        case .liquid:
            let width = anchor.width * 0.9 + (panel.width - anchor.width * 0.9) * e
            let height = max(panel.height * e, 1)
            let y = opensUpward ? panel.maxY - height + 8 * (1 - e) : panel.minY - 8 * (1 - e)
            let drawn = CGRect(x: panel.minX, y: y, width: max(width, 1), height: height)
            for index in 0..<count {
                guard let row = rowRect(index) else { continue }
                let appear = min(max((o - 0.3) * 2.4 - CGFloat(index) * 0.07, 0), 1)
                slots.append(Slot(index: index, center: CGPoint(x: row.midX, y: row.midY + (1 - appear) * 6),
                                  size: row.size, rotation: 0, squash: 1, alpha: appear, emphasis: 0))
            }
            var highlight: CGRect?
            if highlighted != nil, pillPlaced {
                highlight = CGRect(x: panel.minX + 6, y: pillTop, width: panel.width - 12, height: max(pillBottom - pillTop, 2))
            }
            return (drawn, highlight)

        case .spotlight:
            let height = panel.height * (0.9 + 0.1 * e)
            let drawn = CGRect(x: panel.minX, y: opensUpward ? panel.maxY - height : panel.minY,
                               width: panel.width, height: height)
            let light = lightY ?? panel.minY
            for index in 0..<count {
                guard let row = rowRect(index) else { continue }
                let near = abs(row.midY - light) < Self.rowHeight * 0.5 ? CGFloat(1) : 0
                slots.append(Slot(index: index, center: CGPoint(x: row.midX + 3 * near, y: row.midY),
                                  size: row.size, rotation: 0, squash: 1, alpha: 1, emphasis: near))
            }
            return (drawn, nil)

        case .fan:
            let pivot = CGPoint(x: anchor.midX, y: anchor.midY)
            let fanCount = min(count, Self.maxFanItems)
            let cardWidth = min(max(Self.contentWidth(for: items) - 20, 110), max(bounds.width - 2 * Self.margin, 110))
            var cards: [Slot] = []
            for index in 0..<fanCount {
                let l = index < lift.count ? lift[index] : 0
                let card = Self.fanCard(index, count: fanCount, pivot: pivot, side: fanSide, progress: e, lift: l)
                cards.append(Slot(index: index, center: card.center,
                                  size: CGSize(width: cardWidth, height: Self.fanCardHeight),
                                  rotation: card.rotation, squash: 1 + 0.06 * l,
                                  alpha: min(e * 1.6, 1), emphasis: l))
            }
            slots = cards.sorted { $0.emphasis < $1.emphasis }
            return (.zero, nil)

        case .unfold:
            for index in 0..<count {
                guard let row = rowRect(index) else { continue }
                let fold = min(max(o * CGFloat(count) * 1.25 - CGFloat(index) * 0.9, 0), 1)
                let f = 1 - pow(1 - fold, 3)
                slots.append(Slot(index: index, center: CGPoint(x: panel.midX, y: row.midY),
                                  size: CGSize(width: panel.width, height: Self.rowHeight),
                                  rotation: 0, squash: f, alpha: f, emphasis: 0))
            }
            // The first and last rows carry the panel's padding.
            if !slots.isEmpty {
                slots[0].center.y -= Self.padding * 0.5
                slots[0].size.height += Self.padding
                slots[slots.count - 1].center.y += Self.padding * 0.5
                slots[slots.count - 1].size.height += Self.padding
            }
            var highlight: CGRect?
            if highlighted != nil, let y = unfoldHighlightY {
                highlight = CGRect(x: panel.minX + 6, y: y - Self.rowHeight * 0.5 + 3,
                                   width: panel.width - 12, height: Self.rowHeight - 6)
            }
            return (panel, highlight)

        case .drum:
            let height = max(panel.height * e, 1)
            let drawn = CGRect(x: panel.minX, y: panel.midY - height * 0.5, width: panel.width, height: height)
            let radius = panel.height * 0.5 * 0.92
            let center = panel.midY
            let first = max(Int(drumScroll.rounded(.down)) - 4, 0)
            let last = min(Int(drumScroll.rounded(.up)) + 4, items.count - 1)
            if first <= last {
                for index in first...last where slots.count < Self.maxSlots {
                    let angle = (Double(index) - drumScroll) * 0.36
                    guard abs(angle) < 1.45 else { continue }
                    let squash = CGFloat(cos(angle))
                    slots.append(Slot(index: index,
                                      center: CGPoint(x: panel.midX, y: center + radius * CGFloat(sin(angle))),
                                      size: CGSize(width: panel.width - 8, height: Self.rowHeight),
                                      rotation: 0, squash: squash, alpha: pow(squash, 1.5),
                                      emphasis: CGFloat(max(0, 1 - abs(Double(index) - drumScroll) * 2))))
                }
            }
            let lens = CGRect(x: panel.minX + 8, y: center - Self.rowHeight * 0.5 + 2,
                              width: panel.width - 16, height: Self.rowHeight - 4)
            return (drawn, lens)
        }
    }

    // MARK: Rendering

    /// Top-down rect to the shader's (center x, center y, w, h), y up.
    private func shaderRect(_ r: CGRect) -> SIMD4<Float> {
        SIMD4<Float>(Float(r.midX - bounds.width * 0.5), Float(bounds.height * 0.5 - r.midY),
                     Float(r.width), Float(r.height))
    }

    override func encodeUniforms(_ encoder: MTLRenderCommandEncoder, time: CFTimeInterval) {
        super.encodeUniforms(encoder, time: time)
        let scale = bounds.width > 0 ? metalLayer.drawableSize.width / bounds.width : 1

        textAtlas.update(texts: items.map(\.title), fontSize: Self.fontSize, scale: scale)
        if hasIcons {
            iconAtlas.update(symbols: items.map { $0.systemImage ?? "" }, cellSize: Self.iconSize, scale: scale)
        }

        let layout = layoutSlots()
        let accent = style.accent
        let luminance = 0.2126 * accent.x + 0.7152 * accent.y + 0.0722 * accent.z
        let ink = luminance > 0.55 ? SIMD4<Float>(0.08, 0.07, 0.05, 1) : SIMD4<Float>(1, 1, 1, 1)

        var info = LUMenuInfo()
        info.panel = shaderRect(layout.panel)
        info.anchor = shaderRect(anchor)
        info.highlight = layout.highlight.map(shaderRect) ?? SIMD4<Float>(0, 0, 0, 0)
        info.textColor = style.labelColor
        info.inkColor = ink
        info.destructiveColor = style.clipColor
        info.cell = SIMD2<Float>(Float(textAtlas.cellSize.width), Float(textAtlas.cellSize.height))
        info.count = Int32(slots.count)
        info.highlightSlot = -1
        info.checkedSlot = -1
        info.open = openAmount
        info.checkProgress = checkProgress
        info.textCells = Float(max(textAtlas.count, 1))
        info.iconCells = Float(max(iconAtlas.cellCount, 1))
        info.iconSize = Float(Self.iconSize)
        info.hasIcons = hasIcons ? 1 : 0
        info.cornerRadius = 12
        info.goo = Float(10 + 26 * (1 - eased))
        info.chosen = chosenFlash
        if let lightY {
            info.light = SIMD2<Float>(Float(panel.midX - bounds.width * 0.5), Float(bounds.height * 0.5 - lightY))
        }

        withUnsafeMutableBytes(of: &info.items) { raw in
            let rects = raw.bindMemory(to: SIMD4<Float>.self)
            for (slotIndex, slot) in slots.enumerated() {
                rects[slotIndex] = shaderRect(CGRect(x: slot.center.x - slot.size.width * 0.5,
                                                     y: slot.center.y - slot.size.height * 0.5,
                                                     width: slot.size.width, height: slot.size.height))
            }
        }
        withUnsafeMutableBytes(of: &info.itemParams) { raw in
            let params = raw.bindMemory(to: SIMD4<Float>.self)
            for (slotIndex, slot) in slots.enumerated() {
                // The shader's y axis points up, so clockwise becomes negative.
                // For fan cards the second value is their scale.
                params[slotIndex] = SIMD4<Float>(Float(-slot.rotation), Float(slot.squash),
                                                 Float(slot.alpha), Float(slot.emphasis))
            }
        }
        withUnsafeMutableBytes(of: &info.itemFlags) { raw in
            let flags = raw.bindMemory(to: Int32.self)
            for (slotIndex, slot) in slots.enumerated() {
                let item = items[slot.index]
                var value = Int32(slot.index) << 8
                if item.isDestructive { value |= 1 }
                if !item.isEnabled { value |= 2 }
                if item.systemImage != nil { value |= 4 }
                flags[slotIndex] = value
            }
        }
        for (slotIndex, slot) in slots.enumerated() {
            if slot.index == highlighted { info.highlightSlot = Int32(slotIndex) }
            if slot.index == checkedIndex { info.checkedSlot = Int32(slotIndex) }
        }

        encoder.setFragmentBytes(&info, length: MemoryLayout<LUMenuInfo>.stride, index: 1)
        encoder.setFragmentTexture(textAtlas.texture ?? LumenTextMask.empty, index: 0)
        encoder.setFragmentTexture(hasIcons ? (iconAtlas.texture ?? LumenTextMask.empty) : LumenTextMask.empty, index: 1)
        updateAccessibilityFrames()
    }

    // MARK: Accessibility

    private func announceOpened() {
        #if canImport(UIKit)
        UIAccessibility.post(notification: .screenChanged, argument: self)
        #endif
    }

    private func accessibilityLabel(for index: Int) -> String {
        items[index].title
    }

    #if canImport(UIKit)
    private final class ItemElement: UIAccessibilityElement {
        var activate: (() -> Void)?
        override func accessibilityActivate() -> Bool {
            activate?()
            return true
        }
    }

    private var itemElements: [ItemElement] = []

    private func setupPlatform() {
        isMultipleTouchEnabled = false
        accessibilityViewIsModal = true
        addGestureRecognizer(UIHoverGestureRecognizer(target: self, action: #selector(handleHover(_:))))
    }

    @objc private func handleHover(_ recognizer: UIHoverGestureRecognizer) {
        switch recognizer.state {
        case .began, .changed: pointerMoved(to: recognizer.location(in: self))
        default: pointerMoved(to: nil)
        }
    }

    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard let touch = touches.first else { return }
        pressBegan(at: touch.location(in: self), time: touch.timestamp)
    }

    override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard let touch = touches.first else { return }
        pressMoved(to: touch.location(in: self), time: touch.timestamp)
    }

    override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard let touch = touches.first else { return }
        pressEnded(at: touch.location(in: self))
    }

    override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent?) {
        drumDragging = false
        pressStart = nil
    }

    override func accessibilityPerformEscape() -> Bool {
        close()
        return true
    }

    override var isAccessibilityElement: Bool {
        get { false }
        set {}
    }

    override var accessibilityElements: [Any]? {
        get {
            if itemElements.count != items.count {
                itemElements = items.indices.map { index in
                    let element = ItemElement(accessibilityContainer: self)
                    element.activate = { [weak self] in self?.choose(index) }
                    return element
                }
            }
            for (index, element) in itemElements.enumerated() {
                element.accessibilityLabel = accessibilityLabel(for: index)
                var traits: UIAccessibilityTraits = .button
                if index == checkedIndex { traits.insert(.selected) }
                if !items[index].isEnabled { traits.insert(.notEnabled) }
                element.accessibilityTraits = traits
            }
            updateAccessibilityFrames()
            return itemElements
        }
        set {}
    }

    private func updateAccessibilityFrames() {
        guard !itemElements.isEmpty else { return }
        for slot in slots where slot.index < itemElements.count {
            itemElements[slot.index].accessibilityFrameInContainerSpace = CGRect(
                x: slot.center.x - slot.size.width * 0.5, y: slot.center.y - slot.size.height * 0.5 * slot.squash,
                width: slot.size.width, height: slot.size.height * max(slot.squash, 0.1))
        }
    }
    #else
    private final class ItemElement: NSAccessibilityElement {
        var press: (() -> Void)?
        override func accessibilityPerformPress() -> Bool {
            press?()
            return true
        }
    }

    private var itemElements: [ItemElement] = []

    override var isFlipped: Bool { true }

    private func setupPlatform() {}

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        trackingAreas.forEach(removeTrackingArea)
        addTrackingArea(NSTrackingArea(rect: bounds,
                                       options: [.mouseMoved, .mouseEnteredAndExited, .activeAlways, .inVisibleRect],
                                       owner: self, userInfo: nil))
    }

    private func location(_ event: NSEvent) -> CGPoint {
        convert(event.locationInWindow, from: nil)
    }

    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
    override func mouseMoved(with event: NSEvent) { pointerMoved(to: location(event)) }
    override func mouseExited(with event: NSEvent) { pointerMoved(to: nil) }
    override func mouseDown(with event: NSEvent) { pressBegan(at: location(event), time: event.timestamp) }
    override func mouseDragged(with event: NSEvent) { pressMoved(to: location(event), time: event.timestamp) }
    override func mouseUp(with event: NSEvent) { pressEnded(at: location(event)) }

    override func scrollWheel(with event: NSEvent) {
        scrolled(by: event.scrollingDeltaY, precise: event.hasPreciseScrollingDeltas, time: CACurrentMediaTime())
    }

    override func isAccessibilityElement() -> Bool { true }
    override func accessibilityRole() -> NSAccessibility.Role? { .menu }

    override func accessibilityChildren() -> [Any]? {
        if itemElements.count != items.count {
            itemElements = items.indices.map { index in
                let element = ItemElement()
                element.setAccessibilityParent(self)
                element.setAccessibilityRole(.menuItem)
                element.press = { [weak self] in self?.choose(index) }
                return element
            }
        }
        for (index, element) in itemElements.enumerated() {
            element.setAccessibilityLabel(accessibilityLabel(for: index))
            element.setAccessibilityEnabled(items[index].isEnabled)
            element.setAccessibilitySelected(index == checkedIndex)
        }
        updateAccessibilityFrames()
        return itemElements
    }

    override func accessibilityPerformCancel() -> Bool {
        close()
        return true
    }

    private func updateAccessibilityFrames() {
        guard !itemElements.isEmpty else { return }
        for slot in slots where slot.index < itemElements.count {
            // Parent space is this (flipped) view's coordinate space.
            itemElements[slot.index].setAccessibilityFrameInParentSpace(CGRect(
                x: slot.center.x - slot.size.width * 0.5, y: slot.center.y - slot.size.height * 0.5,
                width: slot.size.width, height: slot.size.height))
        }
    }
    #endif
}
