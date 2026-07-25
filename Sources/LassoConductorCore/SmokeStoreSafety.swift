#if DEBUG
import Foundation

/// Prevents destructive AppKit smoke modes from ever using the user's real
/// Capture library. Release builds exclude this helper together with the smoke
/// harnesses that call it.
public enum SmokeStoreSafety {
    public static func hasTemporaryOverride(
        environment: [String: String] = ProcessInfo.processInfo.environment,
        temporaryDirectory: URL = FileManager.default.temporaryDirectory
    ) -> Bool {
        guard let override = environment["LASSO_STORE_DIR"], !override.isEmpty else {
            return false
        }
        let candidatePath = URL(fileURLWithPath: override, isDirectory: true)
            .standardizedFileURL.resolvingSymlinksInPath().path
        let temporaryPath = temporaryDirectory
            .standardizedFileURL.resolvingSymlinksInPath().path
        return candidatePath.hasPrefix(temporaryPath + "/")
    }
}
#endif
