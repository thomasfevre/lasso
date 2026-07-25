/// The identity Carbon attaches to a registered global hotkey event. Keeping
/// the comparison in the shared target makes the multi-registration routing
/// rule deterministic and testable without synthesizing a physical key press.
public struct GlobalHotkeyRegistrationIdentity: Equatable, Sendable {
    public let signature: UInt32
    public let id: UInt32

    public init(signature: UInt32, id: UInt32) {
        self.signature = signature
        self.id = id
    }
}

public enum GlobalHotkeyEventRouting {
    /// Each GlobalHotkey owns an application-level Carbon handler. A handler
    /// must consume only its own event so another registration can receive an
    /// otherwise matching shortcut.
    public static func shouldHandle(
        event: GlobalHotkeyRegistrationIdentity,
        registration: GlobalHotkeyRegistrationIdentity
    ) -> Bool {
        event == registration
    }
}
