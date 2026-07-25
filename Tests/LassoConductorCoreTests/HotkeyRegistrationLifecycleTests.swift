import XCTest
@testable import LassoConductorCore

final class HotkeyRegistrationLifecycleTests: XCTestCase {
    func testEditingSuspendsTheGlobalRegistrationAndSameChordMustBeReinstalled() {
        var lifecycle = HotkeyRegistrationLifecycle(hasRegistration: true)

        XCTAssertTrue(lifecycle.beginEditing())
        XCTAssertFalse(lifecycle.hasRegistration)
        XCTAssertTrue(lifecycle.needsInstallation(candidate: .defaultCapture,
                                                   active: .defaultCapture))

        let end = lifecycle.endEditing()
        XCTAssertTrue(end.didFinishEditing)
        XCTAssertTrue(end.captureNeedsRestore)
        lifecycle.didInstall()
        XCTAssertTrue(lifecycle.hasRegistration)
    }

    func testCancellingShortcutEditingRestoresThePreviousRegistration() {
        var lifecycle = HotkeyRegistrationLifecycle(hasRegistration: true)

        XCTAssertTrue(lifecycle.beginEditing())
        let end = lifecycle.endEditing()
        XCTAssertTrue(end.didFinishEditing)
        XCTAssertTrue(end.captureNeedsRestore)
    }

    func testInstallationWaitsUntilEveryRecorderHasFinished() {
        var lifecycle = HotkeyRegistrationLifecycle(hasRegistration: true)

        XCTAssertTrue(lifecycle.beginEditing())
        XCTAssertFalse(lifecycle.beginEditing())
        XCTAssertTrue(lifecycle.isEditing)
        XCTAssertFalse(lifecycle.installationAllowed)

        let firstEnd = lifecycle.endEditing()
        XCTAssertFalse(firstEnd.didFinishEditing)
        XCTAssertFalse(firstEnd.captureNeedsRestore)
        XCTAssertTrue(lifecycle.isEditing)
        XCTAssertTrue(lifecycle.installationAllowed)

        let finalEnd = lifecycle.endEditing()
        XCTAssertTrue(finalEnd.didFinishEditing)
        XCTAssertTrue(finalEnd.captureNeedsRestore)
        XCTAssertFalse(lifecycle.isEditing)
        XCTAssertTrue(lifecycle.installationAllowed)
    }

    func testAcceptedCaptureReplacementStillFinishesEditingForHistoryRestore() {
        var lifecycle = HotkeyRegistrationLifecycle(hasRegistration: true)

        XCTAssertTrue(lifecycle.beginEditing())
        lifecycle.didInstall()
        let end = lifecycle.endEditing()

        XCTAssertTrue(end.didFinishEditing)
        XCTAssertFalse(end.captureNeedsRestore)
    }
}
