#if os(macOS)
import AppKit
import CoreGraphics

/// Encodes a captured crop without adding selection chrome. The temporary
/// capture overlay communicates the gesture; persisted pixels remain the exact
/// content the user selected.
public enum CaptureRegionEncoder {
    public static func png(from image: CGImage) -> Data? {
        NSBitmapImageRep(cgImage: image).representation(using: .png, properties: [:])
    }
}
#endif
