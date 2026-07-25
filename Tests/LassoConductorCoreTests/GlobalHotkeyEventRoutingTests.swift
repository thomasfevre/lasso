#if os(macOS)
import XCTest
@testable import LassoConductorCore

final class GlobalHotkeyEventRoutingTests: XCTestCase {
    func testOnlyTheMatchingRegistrationConsumesAHotkeyEvent() {
        let capture = GlobalHotkeyRegistrationIdentity(signature: 0x4C41_5353, id: 1)
        let history = GlobalHotkeyRegistrationIdentity(signature: 0x4C41_5353, id: 2)

        XCTAssertFalse(GlobalHotkeyEventRouting.shouldHandle(event: history, registration: capture))
        XCTAssertTrue(GlobalHotkeyEventRouting.shouldHandle(event: history, registration: history))
    }
}
#endif
