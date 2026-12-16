import Foundation

/// One entry of a Lumen popup menu.
public struct LumenMenuItem: Equatable, Sendable {
    public var title: String
    /// SF Symbol shown before the title.
    public var systemImage: String?
    /// Drawn in `style.clipColor`, for actions such as Delete.
    public var isDestructive: Bool
    public var isEnabled: Bool

    public init(_ title: String, systemImage: String? = nil, isDestructive: Bool = false, isEnabled: Bool = true) {
        self.title = title
        self.systemImage = systemImage
        self.isDestructive = isDestructive
        self.isEnabled = isEnabled
    }
}

/// How a popup menu looks and moves.
public enum LumenMenuStyle: String, CaseIterable, Sendable {
    /// Pours out of the button as one liquid shape; the highlight is a
    /// liquid pill that stretches between rows.
    case liquid
    /// A dark panel lit by a soft light that follows the pointer.
    case spotlight
    /// Items fan out from the button as cards. For up to 8 items; longer
    /// menus open as `.liquid`.
    case fan
    /// Rows unfold one after another like folded paper.
    case unfold
    /// A 3D wheel with a lens, for long lists. Scroll or drag to turn it.
    case drum
}
