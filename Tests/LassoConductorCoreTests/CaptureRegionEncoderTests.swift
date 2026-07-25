#if os(macOS)
import AppKit
import XCTest
@testable import LassoConductorCore

final class CaptureRegionEncoderTests: XCTestCase {
    func testEncodingPreservesEdgePixelsWithoutAddingASelectionBorder() throws {
        let sourceColor = NSColor(deviceRed: 0.1, green: 0.7, blue: 0.2, alpha: 1)
        let bitmap = try XCTUnwrap(NSBitmapImageRep(
            bitmapDataPlanes: nil,
            pixelsWide: 40,
            pixelsHigh: 30,
            bitsPerSample: 8,
            samplesPerPixel: 4,
            hasAlpha: true,
            isPlanar: false,
            colorSpaceName: .deviceRGB,
            bytesPerRow: 0,
            bitsPerPixel: 0
        ))
        for y in 0..<bitmap.pixelsHigh {
            for x in 0..<bitmap.pixelsWide {
                bitmap.setColor(sourceColor, atX: x, y: y)
            }
        }

        let image = try XCTUnwrap(bitmap.cgImage)
        let data = try XCTUnwrap(CaptureRegionEncoder.png(from: image))
        let output = try XCTUnwrap(NSBitmapImageRep(data: data))
        let edgePoints = [(20, 0), (20, 29), (0, 15), (39, 15)]
        let center = try XCTUnwrap(
            output.colorAt(x: 20, y: 15)?.usingColorSpace(.deviceRGB)
        )

        for point in edgePoints {
            let color = try XCTUnwrap(
                output.colorAt(x: point.0, y: point.1)?.usingColorSpace(.deviceRGB)
            )
            XCTAssertGreaterThan(color.greenComponent, color.redComponent)
            XCTAssertEqual(color.redComponent, center.redComponent, accuracy: 0.001)
            XCTAssertEqual(color.greenComponent, center.greenComponent, accuracy: 0.001)
            XCTAssertEqual(color.blueComponent, center.blueComponent, accuracy: 0.001)
        }
    }
}
#endif
