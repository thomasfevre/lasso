#if os(macOS)
import AppKit
import LassoCore

public struct CaptureGridInteractionResult: Equatable {
    public let selection: Set<IndexPath>
    public let openItem: IndexPath?

    public init(selection: Set<IndexPath>, openItem: IndexPath?) {
        self.selection = selection
        self.openItem = openItem
    }
}

/// Deterministic Photos-style grid interaction: click selects, Command-click
/// toggles membership, and double-click opens without destroying a batch
/// selection that already contains the item.
public enum CaptureGridInteraction {
    public static func resolve(current: Set<IndexPath>, clicked: IndexPath,
                               modifiers: NSEvent.ModifierFlags, clickCount: Int) -> CaptureGridInteractionResult {
        if clickCount >= 2 {
            return CaptureGridInteractionResult(
                selection: current.contains(clicked) ? current : [clicked],
                openItem: clicked
            )
        }
        if modifiers.contains(.command) {
            var selection = current
            if selection.contains(clicked) {
                selection.remove(clicked)
            } else {
                selection.insert(clicked)
            }
            return CaptureGridInteractionResult(selection: selection, openItem: nil)
        }
        return CaptureGridInteractionResult(selection: [clicked], openItem: nil)
    }
}

public enum CaptureHistoryKeyboardAction: Equatable {
    case activateSelection
    case selectAll
    case deleteSelection

    public static func resolve(
        keyCode: UInt16,
        modifiers: NSEvent.ModifierFlags
    ) -> CaptureHistoryKeyboardAction? {
        if modifiers.contains(.command), [UInt16(51), UInt16(117)].contains(keyCode) {
            return .deleteSelection
        }
        if modifiers.contains(.command), keyCode == 0 {
            return .selectAll
        }
        guard !modifiers.contains(.command) else { return nil }
        if keyCode == 36 || keyCode == 49 || keyCode == 76 {
            return .activateSelection
        }
        return nil
    }
}

public enum CaptureHistoryDeletionAction: Equatable {
    case moveToRecentlyDeleted
    case erasePermanently

    public static func resolve(
        selectedStates: [CaptureLibraryState]
    ) -> CaptureHistoryDeletionAction? {
        guard !selectedStates.isEmpty else { return nil }
        return selectedStates.allSatisfy { $0 == .recentlyDeleted }
            ? .erasePermanently
            : .moveToRecentlyDeleted
    }
}

/// Mouse-event boundary owned by each thumbnail, ensuring that item subviews
/// cannot swallow selection or double-click gestures before History sees them.
open class CaptureGridItemView: NSView {
    public var onClick: ((NSEvent.ModifierFlags, Int) -> Void)?

    open override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    open override func resetCursorRects() {
        super.resetCursorRects()
        addCursorRect(bounds, cursor: .pointingHand)
    }

    open override func mouseEntered(with event: NSEvent) {
        NSCursor.pointingHand.set()
    }

    open override func mouseExited(with event: NSEvent) {
        NSCursor.arrow.set()
    }

    open override func mouseDown(with event: NSEvent) {
        onClick?(event.modifierFlags, event.clickCount)
    }
}
#endif
