#if os(macOS)
import Foundation

enum Translocation {
    static var bundlePath: String {
        Bundle.main.bundleURL.path
    }

    static var isTranslocated: Bool {
        bundlePath.contains("/AppTranslocation/")
    }

    static var translocatedBundlePath: String? {
        isTranslocated ? bundlePath : nil
    }
}
#endif
