#if DEBUG
import Foundation
import XCTest
@testable import LassoConductorCore

final class SmokeStoreSafetyTests: XCTestCase {
    func testRequiresAnExplicitStoreOverride() {
        let temporary = FileManager.default.temporaryDirectory
        XCTAssertFalse(
            SmokeStoreSafety.hasTemporaryOverride(
                environment: [:],
                temporaryDirectory: temporary
            )
        )
    }

    func testAcceptsOnlyADescendantOfTheTemporaryDirectory() {
        let temporary = FileManager.default.temporaryDirectory
            .standardizedFileURL.resolvingSymlinksInPath()
        let child = temporary
            .appendingPathComponent("lasso-smoke", isDirectory: true)
            .appendingPathComponent("library", isDirectory: true)
        let sibling = URL(
            fileURLWithPath: temporary.path + "-not-safe/library",
            isDirectory: true
        )

        XCTAssertTrue(
            SmokeStoreSafety.hasTemporaryOverride(
                environment: ["LASSO_STORE_DIR": child.path],
                temporaryDirectory: temporary
            )
        )
        XCTAssertFalse(
            SmokeStoreSafety.hasTemporaryOverride(
                environment: ["LASSO_STORE_DIR": temporary.path],
                temporaryDirectory: temporary
            )
        )
        XCTAssertFalse(
            SmokeStoreSafety.hasTemporaryOverride(
                environment: ["LASSO_STORE_DIR": sibling.path],
                temporaryDirectory: temporary
            )
        )
        XCTAssertFalse(
            SmokeStoreSafety.hasTemporaryOverride(
                environment: ["LASSO_STORE_DIR": "/Users/example/Library/Application Support/Lasso"],
                temporaryDirectory: temporary
            )
        )
    }
}
#endif
