// lasso-conductor (SPE-545): the macOS Conductor. An always-on menu-bar agent
// that, on a global hotkey, shows a full-screen Overlay, captures the region the
// user drags over (the Gesture), and writes an annotated screenshot to the Store
// via LassoCore. OCR / Accessibility context is SPE-546; here the context source
// is `none`. All AppKit / ScreenCaptureKit code is macOS-only; on Linux this
// executable is a stub so the package keeps building there.
#if os(macOS)
import AppKit

if CommandLine.arguments.contains("--doctor") {
    let version = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String
        ?? "unknown"
    print("Lasso version: \(version)")
    print("Screen Recording permission: \(Permissions.hasScreenRecording ? "granted" : "not granted")")
    print("Accessibility permission: \(Permissions.hasAccessibility ? "granted" : "not granted")")
    print("Bundle identifier: \(Bundle.main.bundleIdentifier ?? "none (not a .app bundle)")")
    if let path = Translocation.translocatedBundlePath {
        print("App Translocation: yes, bundle path: \(path)")
    } else {
        print("App Translocation: no")
    }
    for (index, screen) in NSScreen.screens.enumerated() {
        print("Screen \(index + 1): frame=\(screen.frame) visibleFrame=\(screen.visibleFrame)")
    }
    print("Hint: A menu-bar manager such as Ice or Bartender, or a crowded menu bar, can hide the icon. Lasso now renders it as a template.")
    print("Remediation: Move Lasso to /Applications and reopen it. If the icon was previously stuck, reboot to clear the stale menu-bar state.")
    exit(0)
}

let app = NSApplication.shared
#if DEBUG
if let screen = ProcessInfo.processInfo.environment[OnboardingSmokeApp.environmentKey] {
    let smoke = OnboardingSmokeApp(screen: screen)
    app.delegate = smoke
    app.setActivationPolicy(.regular)
    app.run()
    exit(0)
}
if let mode = ProcessInfo.processInfo.environment[HistoryUXSmokeApp.environmentKey] {
    let smoke = HistoryUXSmokeApp(mode: mode)
    app.delegate = smoke
    app.setActivationPolicy(.regular)
    app.run()
    exit(0)
}
if ProcessInfo.processInfo.environment[CaptureHistorySmokeApp.environmentKey] == "1" {
    let smoke = CaptureHistorySmokeApp()
    app.delegate = smoke
    app.setActivationPolicy(.regular)
    app.run()
    exit(0)
}
if ProcessInfo.processInfo.environment[LibrarySettingsSmokeApp.environmentKey] == "1" {
    let smoke = LibrarySettingsSmokeApp()
    app.delegate = smoke
    app.setActivationPolicy(.regular)
    app.run()
    exit(0)
}
if ProcessInfo.processInfo.environment[ShortcutSettingsSmokeApp.environmentKey] == "1" {
    let smoke = ShortcutSettingsSmokeApp()
    app.delegate = smoke
    app.setActivationPolicy(.regular)
    app.run()
    exit(0)
}
if ProcessInfo.processInfo.environment[AnnotationPromptSmokeApp.environmentKey] == "1" {
    let smoke = AnnotationPromptSmokeApp()
    app.delegate = smoke
    app.setActivationPolicy(.regular)
    app.run()
    exit(0)
}
#endif
let conductor = ConductorApp()
app.delegate = conductor
// Accessory: no Dock icon, no menu bar app menu. Lasso lives in the status bar.
app.setActivationPolicy(.accessory)
app.run()
#else
import Foundation

FileHandle.standardError.write(Data("lasso-conductor is macOS-only\n".utf8))
exit(1)
#endif
