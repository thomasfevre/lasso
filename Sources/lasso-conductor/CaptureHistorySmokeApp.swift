#if os(macOS) && DEBUG
import AppKit
import LassoCore
import LassoConductorCore

/// Debug-only visual harness for the real onboarding screens used by the site.
/// Set `LASSO_UI_SMOKE_ONBOARDING` to `welcome` or `permissions`.
final class OnboardingSmokeApp: NSObject, NSApplicationDelegate {
    static let environmentKey = "LASSO_UI_SMOKE_ONBOARDING"
    private static let outputPrefix = "LASSO_UI_SMOKE_ONBOARDING"

    private let screen: String
    private var onboarding: OnboardingController?

    init(screen: String) {
        self.screen = screen
        super.init()
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        let onboarding = OnboardingController(
            relay: nil,
            activeHotkey: { .defaultCapture },
            updateHotkey: { _ in true }
        )
        self.onboarding = onboarding
        if screen == "extension" {
            onboarding.showExtensionSetup()
        } else {
            onboarding.show()
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.25) { [weak self] in
            self?.prepareScreen()
        }
    }

    private func prepareScreen() {
        guard let window = NSApp.windows.first(where: { $0.isVisible }),
              let content = window.contentView else {
            fail("Onboarding window did not open")
        }
        guard let brandIcon = descendants(of: LassoBrandIconView.self, in: content).first,
              brandIcon.image != nil else {
            fail("Onboarding did not render the Lasso brand icon")
        }
        switch screen {
        case "welcome":
            capture(content)
        case "permissions":
            guard let start = descendants(of: NSButton.self, in: content)
                .first(where: { $0.title == "Set up Lasso" }) else {
                fail("Welcome screen did not render its setup action")
            }
            start.performClick(nil)
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) { [weak self, weak content] in
                guard let self, let content else { return }
                self.capture(content)
            }
        case "extension":
            let labels = descendants(of: NSTextField.self, in: content).map(\.stringValue)
            guard labels.contains("chrome://extensions/"),
                  let copy = descendants(of: NSButton.self, in: content)
                    .first(where: { $0.title == "Copy URL" }) else {
                fail("Extension setup did not render a copyable Chrome URL")
            }
            copy.performClick(nil)
            guard NSPasteboard.general.string(forType: .string) == "chrome://extensions/",
                  copy.title == "Copied" else {
                fail("Chrome URL copy action did not update the pasteboard")
            }
            capture(content)
        default:
            fail("Unsupported onboarding screen: \(screen)")
        }
    }

    private func capture(_ content: NSView) {
        if let error = SmokeScreenshot.writeIfRequested(of: content) { fail(error) }
        FileHandle.standardError.write(Data("\(Self.outputPrefix): PASS (\(screen))\n".utf8))
        exit(0)
    }

    private func descendants<T: NSView>(of type: T.Type, in root: NSView) -> [T] {
        let current = (root as? T).map { [$0] } ?? []
        return current + root.subviews.flatMap { descendants(of: type, in: $0) }
    }

    private func fail(_ message: String) -> Never {
        FileHandle.standardError.write(Data("\(Self.outputPrefix): FAIL: \(message)\n".utf8))
        exit(1)
    }
}

/// Debug-only, process-level smoke test for the History double-click path.
/// Enabled with `LASSO_UI_SMOKE_DOUBLE_CLICK=1`; never compiled into Release.
final class CaptureHistorySmokeApp: NSObject, NSApplicationDelegate {
    static let environmentKey = "LASSO_UI_SMOKE_DOUBLE_CLICK"
    static let detailScreenshotEnvironmentKey = "LASSO_UI_SMOKE_DETAIL_SCREENSHOT"
    static let selectionScreenshotEnvironmentKey = "LASSO_UI_SMOKE_HISTORY_SELECTION_SCREENSHOT"
    static let missingImageEnvironmentKey = "LASSO_UI_SMOKE_MISSING_IMAGE"
    private static let outputPrefix = "LASSO_UI_SMOKE_DOUBLE_CLICK"

    private let detail = CaptureDetailController()
    private var history: CaptureHistoryController?
    private var didRequestSettings = false
    private var didRequestExtensionSetup = false
    private var didRequestCapture = false

    func applicationDidFinishLaunching(_ notification: Notification) {
        if ProcessInfo.processInfo.environment[Self.missingImageEnvironmentKey] == "1" {
            guard SmokeStoreSafety.hasTemporaryOverride() else {
                fail("Missing-image smoke requires a temporary LASSO_STORE_DIR")
            }
            prepareMissingImageFixture()
        }
        let history = CaptureHistoryController(
            detail: detail,
            openSettings: { [weak self] in self?.didRequestSettings = true },
            openExtensionSetup: { [weak self] in self?.didRequestExtensionSetup = true },
            startCapture: { [weak self] in self?.didRequestCapture = true })
        self.history = history
        history.show()
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) { [weak self] in
            self?.dispatchDoubleClick()
        }
    }

    private func prepareMissingImageFixture() {
        do {
            let store = try Store(directory: Store.defaultDirectory(), access: .reader)
            guard let capture = try store.recent(limit: 2).first else {
                fail("Missing-image smoke requires a seeded capture")
            }
            try FileManager.default.removeItem(
                at: Store.defaultDirectory().appendingPathComponent(capture.imageFile)
            )
        } catch {
            fail("Could not prepare missing-image fixture: \(error)")
        }
    }

    private func dispatchDoubleClick() {
        guard let historyWindow = NSApp.windows.first(where: { $0.title == "Capture History" }),
              let historyContent = historyWindow.contentView,
              let collection = descendant(of: NSCollectionView.self, in: historyWindow.contentView),
              collection.numberOfSections > 0,
              collection.numberOfItems(inSection: 0) >= 2,
              let first = collection.layoutAttributesForItem(at: IndexPath(item: 0, section: 0)),
              let second = collection.layoutAttributesForItem(at: IndexPath(item: 1, section: 0)) else {
            fail("History did not render two collection items")
        }
        guard let stateFilter = descendants(of: NSPopUpButton.self, in: historyWindow.contentView)
            .first(where: { $0.itemTitles.contains(where: { $0.hasPrefix("Recents (") }) }),
              stateFilter.itemTitles.contains("Recents (2)"),
              stateFilter.itemTitles.contains("Recently Deleted (0)") else {
            fail("History state filter is missing category counts")
        }
        if let error = SmokeScreenshot.writeIfRequested(of: historyWindow.contentView) { fail(error) }
        let firstPoint = collection.convert(NSPoint(x: first.frame.midX, y: first.frame.midY), to: nil)
        let secondPoint = collection.convert(NSPoint(x: second.frame.midX, y: second.frame.midY), to: nil)
        sendClick(to: historyWindow, point: firstPoint, modifiers: [], clickCount: 1, eventNumber: 1)
        sendClick(to: historyWindow, point: secondPoint, modifiers: [.command], clickCount: 1, eventNumber: 2)
        let actions = descendants(of: NSButton.self, in: historyWindow.contentView)
        let utilityIcons = actions.filter {
            ["Share selected captures", "Set up browser extension", "Open settings"].contains($0.toolTip ?? "")
        }
        let shareEnabled = utilityIcons.first(where: { $0.toolTip == "Share selected captures" })?.isEnabled == true
        let exportEnabled = actions.first(where: { $0.title == "Export" })?.isEnabled == true
        let trash = actions.first(where: { $0.toolTip == "Move 2 captures to Recently Deleted" })
        let brandIcon = descendants(of: LassoBrandIconView.self, in: historyWindow.contentView).first
        let visibleHeaderActionLabels = [
            "Share selected captures",
            "Export selected captures",
            "Move 2 captures to Recently Deleted",
            "Set up browser extension",
            "Open settings",
        ]
        let visibleHeaderActionFrames = actions
            .filter { !$0.isHidden && visibleHeaderActionLabels.contains($0.toolTip ?? "") }
            .map { $0.convert($0.bounds, to: historyContent) }
        guard collection.selectionIndexPaths.count == 2,
              shareEnabled,
              exportEnabled,
              trash?.isEnabled == true,
              trash?.isHidden == false,
              brandIcon?.image != nil,
              visibleHeaderActionFrames.count == visibleHeaderActionLabels.count,
              visibleHeaderActionFrames.allSatisfy({ historyContent.bounds.contains($0) }),
              utilityIcons.count == 3,
              utilityIcons.allSatisfy({ abs($0.bounds.width - 36) < 0.01 && abs($0.bounds.height - 36) < 0.01 }) else {
            let headerContained = visibleHeaderActionFrames.allSatisfy {
                historyContent.bounds.contains($0)
            }
            let utilitySizes = utilityIcons.map { $0.bounds.size }
            fail(
                "Selection=\(collection.selectionIndexPaths), Share=\(shareEnabled), Export=\(exportEnabled), " +
                "Trash=\(String(describing: trash)), HeaderActions=\(visibleHeaderActionFrames.count), " +
                "HeaderContained=\(headerContained), UtilityIcons=\(utilityIcons.count), UtilitySizes=\(utilitySizes)"
            )
        }
        if let error = SmokeScreenshot.writeIfRequested(
            of: historyWindow.contentView,
            environmentKey: Self.selectionScreenshotEnvironmentKey
        ) { fail(error) }
        let thumbnails = descendants(of: CaptureGridItemView.self, in: historyWindow.contentView)
        guard thumbnails.count >= 2,
              thumbnails.allSatisfy({ $0.isAccessibilityElement() && $0.accessibilityRole() == .button }),
              thumbnails.allSatisfy({ ($0.accessibilityLabel() ?? "").hasPrefix("Capture ") }) else {
            fail("History thumbnails are missing accessible button labels")
        }
        if ProcessInfo.processInfo.environment[Self.missingImageEnvironmentKey] == "1",
           !thumbnails.contains(where: { ($0.accessibilityLabel() ?? "").contains("image unavailable") }) {
            fail("History did not preserve the capture whose image is unavailable")
        }
        let lastItemMaxX = max(first.frame.maxX, second.frame.maxX)
        let blankPointInCollection = NSPoint(
            x: min(collection.bounds.maxX - 20, lastItemMaxX + 40),
            y: first.frame.midY
        )
        guard !first.frame.contains(blankPointInCollection),
              !second.frame.contains(blankPointInCollection) else {
            fail("Could not find blank History space for deselection smoke")
        }
        let blankPoint = collection.convert(blankPointInCollection, to: nil)
        sendClick(to: historyWindow, point: blankPoint, modifiers: [], clickCount: 1, eventNumber: 3)
        guard collection.selectionIndexPaths.isEmpty,
              utilityIcons.first(where: { $0.toolTip == "Share selected captures" })?.isEnabled == false,
              actions.first(where: { $0.title == "Export" })?.isEnabled == false,
              trash?.isHidden == true else {
            fail("Share or Export remained enabled after clicking empty History space")
        }
        sendClick(to: historyWindow, point: firstPoint, modifiers: [], clickCount: 1, eventNumber: 4)
        sendClick(to: historyWindow, point: firstPoint, modifiers: [.command], clickCount: 1, eventNumber: 5)
        guard collection.selectionIndexPaths.isEmpty,
              utilityIcons.first(where: { $0.toolTip == "Share selected captures" })?.isEnabled == false,
              actions.first(where: { $0.title == "Export" })?.isEnabled == false,
              trash?.isHidden == true else {
            fail("Share or Export remained enabled after Command-click deselection")
        }
        sendClick(to: historyWindow, point: firstPoint, modifiers: [], clickCount: 1, eventNumber: 6)
        guard let settings = actions.first(where: { $0.toolTip == "Open settings" }) else {
            fail("History did not render an Open settings icon")
        }
        settings.performClick(nil)
        guard didRequestSettings else {
            fail("Open settings icon did not invoke its action")
        }
        guard let extensionSetup = actions.first(where: { $0.toolTip == "Set up browser extension" }) else {
            fail("History did not render a browser extension setup icon")
        }
        extensionSetup.performClick(nil)
        guard didRequestExtensionSetup else {
            fail("Browser extension setup icon did not invoke its action")
        }
        let existingWindows = Set(NSApp.windows.map(\.windowNumber))
        sendClick(to: historyWindow, point: firstPoint, modifiers: [], clickCount: 2, eventNumber: 7)
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) {
            guard let detailWindow = NSApp.windows.first(where: {
                $0.isVisible &&
                !existingWindows.contains($0.windowNumber) &&
                $0.title.hasPrefix("Capture ") &&
                Int($0.title.dropFirst("Capture ".count)) != nil
            }) else {
                self.fail("Double-click did not create a visible Capture detail; windows=\(NSApp.windows.map(\.title))")
            }
            let expectedIconLabels = Set([
                "Newer capture",
                "Older capture",
                "Move to Recently Deleted",
                "Close",
            ])
            let iconButtons = self.descendants(of: NSButton.self, in: detailWindow.contentView)
                .filter { expectedIconLabels.contains($0.toolTip ?? "") }
            let nonCircularFrames = iconButtons.map(\.bounds).filter {
                abs($0.width - 36) > 0.01 || abs($0.height - 36) > 0.01
            }
            let trashIsRed = iconButtons
                .first(where: { $0.toolTip == "Move to Recently Deleted" })?
                .contentTintColor?
                .usingColorSpace(.deviceRGB)
                .map { $0.redComponent > $0.greenComponent && $0.redComponent > $0.blueComponent } == true
            let brandIcon = self.descendants(of: LassoBrandIconView.self, in: detailWindow.contentView).first
            guard iconButtons.count == expectedIconLabels.count,
                  nonCircularFrames.isEmpty,
                  trashIsRed,
                  brandIcon?.image != nil else {
                self.fail("Icon buttons are not 36 x 36: \(iconButtons.map(\.bounds))")
            }
            guard let copyButton = self.descendants(of: NSButton.self, in: detailWindow.contentView)
                .first(where: { $0.title == "Copy" }) else {
                self.fail("Capture detail is missing its Copy action")
            }
            let expectsMissingImage = ProcessInfo.processInfo.environment[Self.missingImageEnvironmentKey] == "1"
            guard copyButton.isEnabled != expectsMissingImage else {
                self.fail("Copy action did not reflect image availability")
            }
            if let error = SmokeScreenshot.writeIfRequested(
                of: detailWindow.contentView,
                environmentKey: Self.detailScreenshotEnvironmentKey
            ) { self.fail(error) }
            self.detail.dismissForNewCapture()
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.1) {
                if NSApp.windows.contains(where: {
                    $0.isVisible &&
                    $0.title.hasPrefix("Capture ") &&
                    Int($0.title.dropFirst("Capture ".count)) != nil
                }) {
                    self.fail("Capture detail remained visible after a new capture began; windows=\(NSApp.windows.map(\.title))")
                }
                self.verifyEmptyState()
            }
        }
    }

    private func verifyEmptyState() {
        guard SmokeStoreSafety.hasTemporaryOverride() else {
            fail("Empty-state smoke requires a temporary LASSO_STORE_DIR")
        }
        do {
            let store = try Store(directory: Store.defaultDirectory())
            try store.clearRecent()
        } catch {
            fail("Could not prepare empty History state: \(error)")
        }
        history?.show()
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.2) {
            guard let historyWindow = NSApp.windows.first(where: { $0.title == "Capture History" }),
                  let content = historyWindow.contentView else {
                self.fail("History did not reopen for empty-state verification")
            }
            let buttons = self.descendants(of: NSButton.self, in: content)
            let labels = self.descendants(of: NSTextField.self, in: content).map(\.stringValue)
            guard let capture = buttons.first(where: { $0.title == "Capture a region" }),
                  labels.contains("No captures yet") else {
                self.fail("History did not render its useful empty state")
            }
            capture.performClick(nil)
            guard self.didRequestCapture else {
                self.fail("Empty-state capture action did not invoke its callback")
            }
            FileHandle.standardError.write(Data("\(Self.outputPrefix): PASS\n".utf8))
            exit(0)
        }
    }

    private func sendClick(to window: NSWindow, point: NSPoint, modifiers: NSEvent.ModifierFlags,
                           clickCount: Int, eventNumber: Int) {
        guard let event = NSEvent.mouseEvent(
            with: .leftMouseDown,
            location: point,
            modifierFlags: modifiers,
            timestamp: ProcessInfo.processInfo.systemUptime,
            windowNumber: window.windowNumber,
            context: nil,
            eventNumber: eventNumber,
            clickCount: clickCount,
            pressure: 0
        ) else {
            fail("Could not create a click event")
        }
        window.sendEvent(event)
    }

    private func descendant<T: NSView>(of type: T.Type, in root: NSView?) -> T? {
        guard let root else { return nil }
        if let match = root as? T { return match }
        for child in root.subviews {
            if let match = descendant(of: type, in: child) { return match }
        }
        return nil
    }

    private func descendants<T: NSView>(of type: T.Type, in root: NSView?) -> [T] {
        guard let root else { return [] }
        return (root as? T).map { [$0] } ?? [] + root.subviews.flatMap { descendants(of: type, in: $0) }
    }

    private func fail(_ message: String) -> Never {
        FileHandle.standardError.write(Data("\(Self.outputPrefix): FAIL: \(message)\n".utf8))
        exit(1)
    }
}

/// Debug-only regression harness for native History interactions that need the
/// real AppKit responder chain. Each mode is isolated so one failing behavior
/// cannot hide the signal for another.
final class HistoryUXSmokeApp: NSObject, NSApplicationDelegate {
    static let environmentKey = "LASSO_UI_SMOKE_HISTORY_UX"
    static let screenshotEnvironmentKey = "LASSO_UI_SMOKE_HISTORY_SCREENSHOT"
    private static let outputPrefix = "LASSO_UI_SMOKE_HISTORY_UX"

    private let mode: String
    private let detail = CaptureDetailController()
    private var history: CaptureHistoryController?
    private var onboarding: OnboardingController?
    private var focusWindow: NSWindow?
    private var conductor: ConductorApp?

    init(mode: String) {
        self.mode = mode
        super.init()
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        let destructiveModes = Set([
            "command-delete",
            "bulk-delete",
            "recently-deleted-permanent-delete",
            "detail-delete",
        ])
        if destructiveModes.contains(mode), !SmokeStoreSafety.hasTemporaryOverride() {
            fail("\(mode) smoke requires a temporary LASSO_STORE_DIR")
        }
        switch mode {
        case "capture-border": exerciseCaptureEncoding()
        case "button-pointer": exerciseButtonPointer()
        case "capture-window-lifecycle": exerciseCaptureWindowLifecycle()
        case "space-preview", "command-delete", "bulk-delete", "recently-deleted-permanent-delete",
             "compact-header", "detail-delete", "grid-spacing", "setup":
            showHistory()
        default:
            fail("Unknown mode: \(mode)")
        }
    }

    private func exerciseCaptureWindowLifecycle() {
        let conductor = ConductorApp()
        self.conductor = conductor
        let showHistory = NSSelectorFromString("showCaptureHistory")
        let toggleHistory = NSSelectorFromString("toggleCaptureHistory")
        let startCapture = NSSelectorFromString("startCaptureFromMenu")
        guard conductor.responds(to: showHistory),
              conductor.responds(to: toggleHistory),
              conductor.responds(to: startCapture) else {
            fail("Could not reach the production History and capture actions")
        }
        conductor.perform(showHistory)
        schedule(after: 0.2) {
            guard let historyWindow = NSApp.windows.first(where: { $0.title == "Capture History" }) else {
                self.fail("The production History action did not create its window")
            }
            historyWindow.orderOut(nil)
            guard conductor.applicationShouldHandleReopen(NSApp, hasVisibleWindows: false),
                  historyWindow.isVisible else {
                self.fail("Reopening Lasso did not present Capture History")
            }
            self.schedule(after: 0.1) {
                conductor.perform(toggleHistory)
                guard !historyWindow.isVisible else {
                    self.fail("The History shortcut did not hide the frontmost History window")
                }
                conductor.perform(toggleHistory)
                guard historyWindow.isVisible else {
                    self.fail("The History shortcut did not restore the History window")
                }
                let remainsVisibleWhenInactive = !historyWindow.hidesOnDeactivate
                conductor.perform(startCapture)
                self.schedule(after: 0.1) {
                    guard remainsVisibleWhenInactive else {
                        self.fail("History is configured to disappear when Lasso becomes inactive")
                    }
                    guard !historyWindow.isVisible else {
                        self.fail("Starting a capture left History visible behind the overlay")
                    }
                    self.pass()
                }
            }
        }
    }

    private func showHistory() {
        if mode == "recently-deleted-permanent-delete" {
            do {
                let store = try Store(directory: Store.defaultDirectory())
                for capture in try store.recent(limit: 100) {
                    try store.moveToTrash(id: capture.id)
                }
            } catch {
                fail("Could not prepare Recently Deleted: \(error)")
            }
        }
        let onboarding = OnboardingController(
            relay: nil,
            activeHotkey: { .defaultCapture },
            updateHotkey: { _ in true }
        )
        self.onboarding = onboarding
        let history = CaptureHistoryController(
            detail: detail,
            openExtensionSetup: { onboarding.showExtensionSetup() }
        )
        self.history = history
        history.show()
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) { [weak self] in
            guard let self else { return }
            if self.mode == "recently-deleted-permanent-delete" {
                guard let historyWindow = NSApp.windows.first(where: { $0.title == "Capture History" }),
                      let state = self.descendants(of: NSPopUpButton.self, in: historyWindow.contentView)
                        .first(where: { $0.itemTitles.contains(where: { $0.hasPrefix("Recently Deleted (") }) })
                else {
                    self.fail("History did not render its library filter")
                }
                state.selectItem(at: 3)
                guard let action = state.action else {
                    self.fail("History library filter has no action")
                }
                _ = NSApp.sendAction(action, to: state.target, from: state)
                self.schedule(after: 0.2) { self.exerciseHistory() }
            } else {
                self.exerciseHistory()
            }
        }
    }

    private func exerciseHistory() {
        guard let historyWindow = NSApp.windows.first(where: { $0.title == "Capture History" }),
              let collection = descendant(of: NSCollectionView.self, in: historyWindow.contentView),
              collection.numberOfSections > 0,
              collection.numberOfItems(inSection: 0) > 0,
              let first = collection.layoutAttributesForItem(at: IndexPath(item: 0, section: 0)) else {
            fail("History did not render a capture")
        }
        if mode == "recently-deleted-permanent-delete" {
            exercisePermanentBulkDelete(historyWindow: historyWindow, collection: collection)
            return
        }
        let firstPoint = collection.convert(
            NSPoint(x: first.frame.midX, y: first.frame.midY),
            to: nil
        )
        sendClick(to: historyWindow, point: firstPoint, clickCount: 1)
        guard collection.selectionIndexPaths == [IndexPath(item: 0, section: 0)] else {
            fail("History did not select the first capture")
        }

        switch mode {
        case "grid-spacing":
            guard let dayHeader = collection.supplementaryView(
                forElementKind: NSCollectionView.elementKindSectionHeader,
                at: IndexPath(item: 0, section: 0)
            ),
                  let dayLabel = descendants(of: NSTextField.self, in: dayHeader).first else {
                fail("History did not render its first day label")
            }
            collection.layoutSubtreeIfNeeded()
            let itemFrame = first.frame
            let labelFrame = collection.convert(dayLabel.bounds, from: dayLabel)
            guard abs(itemFrame.minX - labelFrame.minX) <= 1 else {
                fail(
                    "History day label and first capture use different leading edges: "
                    + "label \(labelFrame.minX), capture \(itemFrame.minX)"
                )
            }
            if let error = SmokeScreenshot.writeIfRequested(
                of: historyWindow.contentView,
                environmentKey: Self.screenshotEnvironmentKey
            ) {
                fail(error)
            }
            pass()
        case "space-preview":
            sendKey(to: historyWindow, keyCode: 49, characters: " ", modifiers: [])
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.2) {
                guard NSApp.windows.contains(where: {
                    $0.isVisible && $0.title.hasPrefix("Capture ") && $0.title != "Capture History"
                }) else {
                    self.fail("Space did not open the selected capture")
                }
                self.pass()
            }
        case "command-delete":
            guard let captureID = selectedCaptureID() else { fail("Could not identify selected capture") }
            sendKey(to: historyWindow, keyCode: 51, characters: "\u{7f}", modifiers: [.command])
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.2) {
                do {
                    let store = try Store(directory: Store.defaultDirectory(), access: .reader)
                    let hasVisibleItems = (0..<collection.numberOfSections)
                        .contains(where: { collection.numberOfItems(inSection: $0) > 0 })
                    guard try store.capture(id: captureID)?.libraryState == .recentlyDeleted,
                          !hasVisibleItems else {
                        self.fail("Command-Delete did not move and remove the selected capture")
                    }
                    guard let undo = self.descendants(of: NSButton.self, in: historyWindow.contentView)
                        .first(where: { $0.toolTip == "Undo moving 1 capture to Recently Deleted" }),
                          !undo.isHidden,
                          undo.isEnabled else {
                        self.fail("Moving a capture did not expose a brief non-modal Undo")
                    }
                    undo.performClick(nil)
                    self.schedule(after: 0.15) {
                        do {
                            let reader = try Store(directory: Store.defaultDirectory(), access: .reader)
                            guard try reader.capture(id: captureID)?.libraryState == .recent else {
                                self.fail("Undo did not restore the moved capture")
                            }
                            self.pass()
                        } catch {
                            self.fail("Could not verify History Undo: \(error)")
                        }
                    }
                } catch { self.fail("Could not verify Command-Delete: \(error)") }
            }
        case "bulk-delete":
            guard collection.numberOfItems(inSection: 0) > 1,
                  let second = collection.layoutAttributesForItem(at: IndexPath(item: 1, section: 0)) else {
                fail("Bulk delete requires two captures")
            }
            let secondPoint = collection.convert(
                NSPoint(x: second.frame.midX, y: second.frame.midY),
                to: nil
            )
            sendClick(to: historyWindow, point: secondPoint, modifiers: [.command], clickCount: 1, eventNumber: 2)
            guard collection.selectionIndexPaths.count == 2,
                  let trash = descendants(of: NSButton.self, in: historyWindow.contentView)
                    .first(where: { $0.toolTip == "Move 2 captures to Recently Deleted" }),
                  trash.isEnabled,
                  !trash.isHidden else {
                fail("History did not expose bulk delete for two selected captures")
            }
            let captureIDs: [Int64]
            do {
                captureIDs = try Store(directory: Store.defaultDirectory(), access: .reader)
                    .recent(limit: 2).map(\.id)
            } catch {
                fail("Could not read captures before bulk delete: \(error)")
            }
            trash.performClick(nil)
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.2) {
                do {
                    let store = try Store(directory: Store.defaultDirectory(), access: .reader)
                    let states = try captureIDs.compactMap { try store.capture(id: $0)?.libraryState }
                    let hasVisibleItems = (0..<collection.numberOfSections)
                        .contains(where: { collection.numberOfItems(inSection: $0) > 0 })
                    guard states.count == 2,
                          states.allSatisfy({ $0 == .recentlyDeleted }),
                          !hasVisibleItems else {
                        self.fail("Bulk delete did not move and remove both selected captures")
                    }
                    self.pass()
                } catch { self.fail("Could not verify bulk delete: \(error)") }
            }
        case "compact-header":
            let currentFrame = historyWindow.frame
            historyWindow.setFrame(
                NSRect(x: currentFrame.minX, y: currentFrame.minY, width: 1_000, height: currentFrame.height),
                display: true
            )
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.1) {
                let buttons = self.descendants(of: NSButton.self, in: historyWindow.contentView)
                let labeledExport = buttons.first(where: { $0.title == "Export" })
                let compactExport = buttons.first(where: {
                    $0.title.isEmpty && $0.toolTip == "Export selected captures"
                })
                let labels = self.descendants(of: NSTextField.self, in: historyWindow.contentView)
                let visibleZoomLabels = labels.contains(where: {
                    ($0.stringValue == "−" || $0.stringValue == "+") && !$0.isHidden
                })
                let contentBounds = historyWindow.contentView?.bounds ?? .zero
                let clippedButton = buttons.first(where: { button in
                    guard !button.isHidden, let superview = button.superview else { return false }
                    let frame = superview.convert(button.frame, to: historyWindow.contentView)
                    return frame.minX < contentBounds.minX || frame.maxX > contentBounds.maxX
                })
                guard labeledExport?.isHidden == true,
                      compactExport?.isHidden == false,
                      compactExport?.isEnabled == true,
                      !visibleZoomLabels,
                      clippedButton == nil else {
                    self.fail("Compact History header did not adapt to a 1000-point window")
                }
                self.pass()
            }
        case "detail-delete":
            sendClick(to: historyWindow, point: firstPoint, clickCount: 2, eventNumber: 2)
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.2) {
                self.exerciseDetailDelete(collection: collection)
            }
        case "setup":
            exerciseSetupFromInactiveHistory(historyWindow)
        default:
            fail("Unexpected history mode")
        }
    }

    private func exercisePermanentBulkDelete(
        historyWindow: NSWindow,
        collection: NSCollectionView
    ) {
        let captureIDs: [Int64]
        do {
            captureIDs = try Store(directory: Store.defaultDirectory(), access: .reader)
                .captures(in: .recentlyDeleted).map(\.id)
        } catch {
            fail("Could not read Recently Deleted before permanent erase: \(error)")
        }
        guard captureIDs.count > 1 else {
            fail("Permanent bulk delete requires at least two captures")
        }

        guard historyWindow.firstResponder === collection else {
            fail("Recently Deleted did not return keyboard focus to the capture grid")
        }
        sendKey(to: historyWindow, keyCode: 0, characters: "a", modifiers: [.command])
        guard collection.selectionIndexPaths.count == captureIDs.count,
              let trash = descendants(of: NSButton.self, in: historyWindow.contentView)
                .first(where: { $0.toolTip == "Permanently erase \(captureIDs.count) captures" }),
              trash.isEnabled,
              !trash.isHidden else {
            fail("Recently Deleted did not expose permanent erase for the full selection")
        }

        var confirmed = false
        schedule(after: 0.05) {
            let confirm = NSApp.windows.lazy.compactMap { window in
                self.descendants(of: NSButton.self, in: window.contentView)
                    .first(where: { $0.title == "Erase Permanently" })
            }.first
            guard let confirm else {
                self.fail("Permanent erase is missing its confirmation")
            }
            confirmed = true
            confirm.performClick(nil)
        }
        sendKey(to: historyWindow, keyCode: 51, characters: "\u{7f}", modifiers: [.command])

        schedule(after: 0.25) {
            do {
                let store = try Store(directory: Store.defaultDirectory(), access: .reader)
                let erased = try captureIDs.allSatisfy { try store.capture(id: $0) == nil }
                let hasVisibleItems = (0..<collection.numberOfSections)
                    .contains(where: { collection.numberOfItems(inSection: $0) > 0 })
                guard confirmed, erased, !hasVisibleItems else {
                    self.fail("Permanent bulk erase did not remove every selected capture")
                }
                self.pass()
            } catch {
                self.fail("Could not verify permanent bulk erase: \(error)")
            }
        }
    }

    private func exerciseDetailDelete(collection: NSCollectionView) {
        guard let detailWindow = NSApp.windows.first(where: {
            $0.isVisible && $0.title.hasPrefix("Capture ") && $0.title != "Capture History"
        }),
              let trash = descendants(of: NSButton.self, in: detailWindow.contentView)
                .first(where: { $0.toolTip == "Move to Recently Deleted" }) else {
            fail("Capture detail did not expose its delete action")
        }
        var confirmedFirstAlert = false
        schedule(after: 0.05) {
            let confirm = NSApp.windows.lazy.compactMap { window in
                self.descendants(of: NSButton.self, in: window.contentView)
                    .first(where: { $0.title == "Move to Recently Deleted" })
            }.first
            guard let confirm else {
                self.fail("Delete confirmation is missing its action")
            }
            confirmedFirstAlert = true
            confirm.performClick(nil)
        }
        schedule(after: 0.18) {
            let alertWindows = [NSApp.modalWindow].compactMap { $0 }
                + NSApp.windows.filter { $0.sheetParent != nil }
            let hasSecondAlert = alertWindows.contains { window in
                self.descendants(of: NSButton.self, in: window.contentView)
                    .contains(where: { $0.title == "Undo" })
            }
            if confirmedFirstAlert, hasSecondAlert {
                self.fail("Deleting a capture opened a second modal")
            }
        }
        trash.performClick(nil)
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.28) {
            let hasVisibleItems = (0..<collection.numberOfSections)
                .contains(where: { collection.numberOfItems(inSection: $0) > 0 })
            guard confirmedFirstAlert,
                  !detailWindow.isVisible,
                  !hasVisibleItems else {
                self.fail("History did not refresh after deleting from detail")
            }
            self.pass()
        }
    }

    private func exerciseSetupFromInactiveHistory(_ historyWindow: NSWindow) {
        guard let setup = descendants(of: NSButton.self, in: historyWindow.contentView)
            .first(where: { $0.toolTip == "Set up browser extension" }) else {
            fail("History did not render its Setup action")
        }
        let focus = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 120, height: 80),
            styleMask: [.titled], backing: .buffered, defer: false
        )
        focusWindow = focus
        focus.makeKeyAndOrderFront(nil)
        sendButtonClick(setup, in: historyWindow)
        schedule(after: 0.2) {
            guard let setupWindow = NSApp.windows.first(where: {
                $0.isVisible && $0.title == "Welcome to Lasso"
            }) else {
                self.fail("A first click from inactive History did not open Setup")
            }
            setupWindow.orderOut(nil)
            self.onboarding?.show()
            guard setupWindow.isVisible else {
                self.fail("The menu Setup route could not reopen onboarding")
            }
            setupWindow.close()
            self.onboarding?.show()
            guard setupWindow.isVisible else {
                self.fail("Setup could not reopen after its window was closed")
            }
            self.pass()
        }
    }

    private func exerciseCaptureEncoding() {
        guard let bitmap = NSBitmapImageRep(
            bitmapDataPlanes: nil, pixelsWide: 40, pixelsHigh: 30,
            bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true,
            isPlanar: false, colorSpaceName: .deviceRGB,
            bytesPerRow: 0, bitsPerPixel: 0
        ) else { fail("Could not create capture fixture") }
        for y in 0..<bitmap.pixelsHigh {
            for x in 0..<bitmap.pixelsWide {
                bitmap.setColor(NSColor(deviceRed: 0.1, green: 0.7, blue: 0.2, alpha: 1), atX: x, y: y)
            }
        }
        guard let image = bitmap.cgImage,
              let data = CaptureRegionEncoder.png(from: image),
              let output = NSBitmapImageRep(data: data) else {
            fail("Could not encode capture fixture")
        }
        let edgePoints = [(20, 0), (20, 29), (0, 15), (39, 15)]
        let edgeColors = edgePoints.compactMap {
            output.colorAt(x: $0.0, y: $0.1)?.usingColorSpace(.deviceRGB)
        }
        guard edgeColors.count == edgePoints.count,
              edgeColors.allSatisfy({ $0.greenComponent > $0.redComponent }) else {
            fail("Capture output added a colored border to the selected pixels")
        }
        pass()
    }

    private func exerciseButtonPointer() {
        let button = LassoButton("Setup", kind: .secondary) {}
        button.frame = NSRect(x: 0, y: 0, width: 100, height: 32)
        guard let event = NSEvent.mouseEvent(
            with: .mouseMoved, location: .zero, modifierFlags: [],
            timestamp: ProcessInfo.processInfo.systemUptime,
            windowNumber: 0, context: nil, eventNumber: 1,
            clickCount: 0, pressure: 0
        ) else { fail("Could not create pointer event") }
        guard button.acceptsFirstMouse(for: event) else {
            fail("Buttons do not accept the first click in an inactive window")
        }
        button.mouseEntered(with: event)
        guard NSCursor.current == .pointingHand else {
            fail("Buttons do not show a pointing cursor")
        }
        pass()
    }

    private func selectedCaptureID() -> Int64? {
        try? Store(directory: Store.defaultDirectory(), access: .reader).recent(limit: 1).first?.id
    }

    private func sendClick(to window: NSWindow, point: NSPoint,
                           modifiers: NSEvent.ModifierFlags = [],
                           clickCount: Int, eventNumber: Int = 1) {
        guard let event = NSEvent.mouseEvent(
            with: .leftMouseDown, location: point, modifierFlags: modifiers,
            timestamp: ProcessInfo.processInfo.systemUptime,
            windowNumber: window.windowNumber, context: nil,
            eventNumber: eventNumber, clickCount: clickCount, pressure: 0
        ) else { fail("Could not create click event") }
        window.sendEvent(event)
    }

    private func sendButtonClick(_ button: NSButton, in window: NSWindow) {
        let point = button.convert(NSPoint(x: button.bounds.midX, y: button.bounds.midY), to: nil)
        guard let down = NSEvent.mouseEvent(
            with: .leftMouseDown, location: point, modifierFlags: [],
            timestamp: ProcessInfo.processInfo.systemUptime,
            windowNumber: window.windowNumber, context: nil,
            eventNumber: 10, clickCount: 1, pressure: 0
        ), let up = NSEvent.mouseEvent(
            with: .leftMouseUp, location: point, modifierFlags: [],
            timestamp: ProcessInfo.processInfo.systemUptime + 0.01,
            windowNumber: window.windowNumber, context: nil,
            eventNumber: 11, clickCount: 1, pressure: 0
        ) else { fail("Could not create button click events") }
        NSApp.postEvent(up, atStart: false)
        window.sendEvent(down)
    }

    private func sendKey(to window: NSWindow, keyCode: UInt16, characters: String,
                         modifiers: NSEvent.ModifierFlags) {
        guard let event = NSEvent.keyEvent(
            with: .keyDown, location: .zero, modifierFlags: modifiers,
            timestamp: ProcessInfo.processInfo.systemUptime,
            windowNumber: window.windowNumber, context: nil,
            characters: characters, charactersIgnoringModifiers: characters,
            isARepeat: false, keyCode: keyCode
        ) else { fail("Could not create key event") }
        window.sendEvent(event)
    }

    private func schedule(after delay: TimeInterval, _ action: @escaping () -> Void) {
        let timer = Timer(timeInterval: delay, repeats: false) { _ in action() }
        RunLoop.main.add(timer, forMode: .common)
    }

    private func descendant<T: NSView>(of type: T.Type, in root: NSView?) -> T? {
        guard let root else { return nil }
        if let match = root as? T { return match }
        for child in root.subviews {
            if let match = descendant(of: type, in: child) { return match }
        }
        return nil
    }

    private func descendants<T: NSView>(of type: T.Type, in root: NSView?) -> [T] {
        guard let root else { return [] }
        return (root as? T).map { [$0] } ?? [] + root.subviews.flatMap { descendants(of: type, in: $0) }
    }

    private func pass() -> Never {
        FileHandle.standardError.write(Data("\(Self.outputPrefix)[\(mode)]: PASS\n".utf8))
        exit(0)
    }

    private func fail(_ message: String) -> Never {
        FileHandle.standardError.write(Data("\(Self.outputPrefix)[\(mode)]: FAIL: \(message)\n".utf8))
        exit(1)
    }
}

/// Debug-only visual harness for the Settings layout. It keeps the real window
/// open so native UI automation can inspect the rendered controls.
final class LibrarySettingsSmokeApp: NSObject, NSApplicationDelegate {
    static let environmentKey = "LASSO_UI_SMOKE_SETTINGS"
    static let screenshotEnvironmentKey = "LASSO_UI_SMOKE_SCREENSHOT"
    private static let outputPrefix = "LASSO_UI_SMOKE_SETTINGS"

    private var settings: LibrarySettingsController?
    private var didRequestHistory = false

    func applicationDidFinishLaunching(_ notification: Notification) {
        let settings = LibrarySettingsController(
            activeHotkey: { .defaultCapture },
            updateHotkey: { _ in true },
            openHistory: { [weak self] in self?.didRequestHistory = true }
        )
        self.settings = settings
        settings.show()
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) {
            guard let window = NSApp.windows.first(where: { $0.isVisible }),
                  let content = window.contentView else {
                self.fail("Settings window did not open")
            }
            guard window.contentLayoutRect.width <= 720 else {
                self.fail("Settings window is wider than its content requires: \(window.contentLayoutRect)")
            }
            let buttons = self.descendants(of: NSButton.self, in: content)
            let feedbackDestinations = FeedbackDestination.allCases.map {
                "\($0.title)|\($0.url.absoluteString)"
            }
            guard feedbackDestinations == [
                "Email Thomas|mailto:thomas.fevre@outlook.com?subject=Lasso%20feedback",
                "LinkedIn|https://www.linkedin.com/in/thomas-fevre-6853b51a1/",
                "X|https://x.com/finality",
            ] else {
                self.fail("Settings feedback destinations are incorrect: \(feedbackDestinations)")
            }
            guard let brandIcon = self.descendants(of: LassoBrandIconView.self, in: content).first,
                  brandIcon.image != nil else {
                self.fail("Settings did not render the Lasso brand icon")
            }
            let labels = self.descendants(of: NSTextField.self, in: content).map(\.stringValue)
            guard labels.contains("History shortcut"),
                  labels.contains("Fixed shortcut to show or hide Capture History from anywhere."),
                  labels.contains(HotkeyChord.captureHistory.description) else {
                self.fail("Settings did not explain the fixed History shortcut: \(labels)")
            }
            content.layoutSubtreeIfNeeded()
            let allViews = self.descendants(of: NSView.self, in: content)
            guard let captureShortcut = allViews.first(where: {
                      $0.accessibilityLabel() == "Capture shortcut"
                  }),
                  let historyShortcut = allViews.first(where: {
                      $0.accessibilityLabel() == "History shortcut"
                  }) else {
                self.fail("Settings shortcut controls were not accessible")
            }
            let captureShortcutFrame = captureShortcut.convert(captureShortcut.bounds, to: content)
            let historyShortcutFrame = historyShortcut.convert(historyShortcut.bounds, to: content)
            guard abs(captureShortcutFrame.maxX - historyShortcutFrame.maxX) <= 1 else {
                self.fail(
                    "Settings shortcut controls were not trailing-aligned: "
                    + "\(captureShortcutFrame), \(historyShortcutFrame)"
                )
            }
            guard let extensionTitle = self.descendants(of: NSTextField.self, in: content)
                      .first(where: { $0.stringValue == "BROWSER EXTENSION" }),
                  let extensionCard = self.descendants(of: GlassCard.self, in: content)
                      .first(where: { card in
                          self.descendants(of: NSTextField.self, in: card)
                              .contains(where: { $0 === extensionTitle })
                      }) else {
                self.fail("Settings browser-extension card was not found")
            }
            let extensionTitleFrame = extensionTitle.convert(extensionTitle.bounds, to: content)
            let extensionCardFrame = extensionCard.convert(extensionCard.bounds, to: content)
            let extensionTitleTopInset = extensionCardFrame.maxY - extensionTitleFrame.maxY
            guard extensionTitleTopInset <= 20 else {
                self.fail(
                    "Browser-extension title is too far from its top border: "
                    + "\(extensionTitleTopInset)"
                )
            }
            let expectedPrefixes = [
                "Feedback",
                "Clear Recents (",
                "Empty Recently Deleted (",
                "Set up browser extension",
                "Done",
            ]
            guard expectedPrefixes.allSatisfy({ prefix in buttons.contains(where: { $0.title.hasPrefix(prefix) }) }) else {
                self.fail("Missing cleanup controls: \(buttons.map(\.title))")
            }
            let frames = buttons
                .filter { button in expectedPrefixes.contains(where: { button.title.hasPrefix($0) }) }
                .map { $0.convert($0.bounds, to: content) }
            guard frames.allSatisfy({ content.bounds.contains($0) }),
                  !frames.indices.contains(where: { index in
                      frames.indices.contains(where: { other in
                          other > index && frames[index].intersects(frames[other])
                      })
                  }) else {
                self.fail("Cleanup controls overlap or escape the window: \(frames)")
            }
            if let error = SmokeScreenshot.writeIfRequested(of: content) { self.fail(error) }
            guard let back = buttons.first(where: { $0.toolTip == "Open capture history" }) else {
                self.fail("Settings did not render a capture-history control")
            }
            back.performClick(nil)
            guard self.didRequestHistory else {
                self.fail("Back to History did not invoke its action")
            }
            FileHandle.standardError.write(Data("\(Self.outputPrefix): READY\n".utf8))
        }
    }

    private func descendants<T: NSView>(of type: T.Type, in root: NSView) -> [T] {
        let current = (root as? T).map { [$0] } ?? []
        return current + root.subviews.flatMap { descendants(of: type, in: $0) }
    }

    private func fail(_ message: String) -> Never {
        FileHandle.standardError.write(Data("\(Self.outputPrefix): FAIL: \(message)\n".utf8))
        exit(1)
    }
}

/// Debug-only process smoke for shortcut editing. It sends the currently active
/// chord through the real AppKit recorder and verifies the global registration
/// is reported suspended before the candidate reaches the update callback.
final class ShortcutSettingsSmokeApp: NSObject, NSApplicationDelegate {
    static let environmentKey = "LASSO_UI_SMOKE_SHORTCUT"
    private static let outputPrefix = "LASSO_UI_SMOKE_SHORTCUT"

    private var settings: LibrarySettingsController?
    private var globalShortcutEnabled = true
    private var transitions: [Bool] = []
    private var receivedChord: HotkeyChord?
    private var focusTransferWindow: NSWindow?

    func applicationDidFinishLaunching(_ notification: Notification) {
        let settings = LibrarySettingsController(
            activeHotkey: { .defaultCapture },
            updateHotkey: { [weak self] chord in
                guard let self else { return false }
                guard !globalShortcutEnabled else {
                    fail("The global shortcut was still enabled while recording")
                }
                receivedChord = chord
                return true
            },
            hotkeyEditingChanged: { [weak self] editing in
                guard let self else { return }
                transitions.append(editing)
                globalShortcutEnabled = !editing
            })
        self.settings = settings
        settings.show()
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) { [weak self] in
            self?.exerciseRecorder()
        }
    }

    private func exerciseRecorder() {
        guard let window = NSApp.windows.first(where: { $0.isVisible }),
              let content = window.contentView,
              let recorder = descendants(of: NSControl.self, in: content).first(where: {
                  String(describing: type(of: $0)) == "HotkeyRecorder"
              }) else {
            fail("Shortcut recorder was not found")
        }

        let point = recorder.convert(NSPoint(x: recorder.bounds.midX, y: recorder.bounds.midY), to: nil)
        guard let click = NSEvent.mouseEvent(
            with: .leftMouseDown, location: point, modifierFlags: [],
            timestamp: ProcessInfo.processInfo.systemUptime,
            windowNumber: window.windowNumber, context: nil,
            eventNumber: 1, clickCount: 1, pressure: 0) else {
            fail("Could not create shortcut cancellation input")
        }
        window.sendEvent(click)
        guard transitions == [true], !globalShortcutEnabled else {
            fail("Shortcut did not suspend before closing: \(transitions)")
        }
        window.close()
        guard transitions == [true, false], globalShortcutEnabled else {
            fail("Closing Settings did not restore the shortcut: \(transitions)")
        }

        settings?.show()
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.1) { [weak self] in
            self?.exerciseAcceptedChord()
        }
    }

    private func exerciseAcceptedChord() {
        guard let window = NSApp.windows.first(where: { $0.isVisible }),
              let content = window.contentView,
              let recorder = descendants(of: NSControl.self, in: content).first(where: {
                  String(describing: type(of: $0)) == "HotkeyRecorder"
              }) else {
            fail("Shortcut recorder was not found after reopening Settings")
        }
        let point = recorder.convert(NSPoint(x: recorder.bounds.midX, y: recorder.bounds.midY), to: nil)
        guard let click = NSEvent.mouseEvent(
            with: .leftMouseDown, location: point, modifierFlags: [],
            timestamp: ProcessInfo.processInfo.systemUptime,
            windowNumber: window.windowNumber, context: nil,
            eventNumber: 2, clickCount: 1, pressure: 0),
              let key = NSEvent.keyEvent(
                with: .keyDown, location: point, modifierFlags: [.control, .option],
                timestamp: ProcessInfo.processInfo.systemUptime,
                windowNumber: window.windowNumber, context: nil,
                characters: " ", charactersIgnoringModifiers: " ",
                isARepeat: false, keyCode: 49) else {
            fail("Could not create shortcut input events")
        }
        window.sendEvent(click)
        window.sendEvent(key)

        guard transitions == [true, false, true, false],
              receivedChord == .defaultCapture,
              globalShortcutEnabled else {
            fail("transitions=\(transitions), chord=\(String(describing: receivedChord)), enabled=\(globalShortcutEnabled)")
        }

        window.sendEvent(click)
        guard transitions == [true, false, true, false, true], !globalShortcutEnabled else {
            fail("Shortcut did not suspend before focus transfer: \(transitions)")
        }
        let focusTransferWindow = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 120, height: 80),
            styleMask: [.titled],
            backing: .buffered,
            defer: false
        )
        self.focusTransferWindow = focusTransferWindow
        focusTransferWindow.makeKeyAndOrderFront(nil)
        window.resignKey()
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.1) { [weak self] in
            guard let self else { return }
            guard transitions == [true, false, true, false, true, false],
                  globalShortcutEnabled else {
                fail("Losing window focus did not restore the shortcut: \(transitions)")
            }
            FileHandle.standardError.write(Data("\(Self.outputPrefix): PASS\n".utf8))
            exit(0)
        }
    }

    private func descendants<T: NSView>(of type: T.Type, in root: NSView) -> [T] {
        let current = (root as? T).map { [$0] } ?? []
        return current + root.subviews.flatMap { descendants(of: type, in: $0) }
    }

    private func fail(_ message: String) -> Never {
        FileHandle.standardError.write(Data("\(Self.outputPrefix): FAIL: \(message)\n".utf8))
        exit(1)
    }
}

/// Debug-only smoke test for the native close control on the annotation prompt.
/// It verifies the titlebar spacing, the Return save shortcut, and that clicking
/// the red close button cancels the pending capture.
final class AnnotationPromptSmokeApp: NSObject, NSApplicationDelegate {
    static let environmentKey = "LASSO_UI_SMOKE_ANNOTATION_CLOSE"
    static let screenshotEnvironmentKey = "LASSO_UI_SMOKE_ANNOTATION_SCREENSHOT"
    private static let outputPrefix = "LASSO_UI_SMOKE_ANNOTATION_CLOSE"

    func applicationDidFinishLaunching(_ notification: Notification) {
        DispatchQueue.main.async {
            let image = NSImage(size: NSSize(width: 800, height: 500))
            let result = AnnotationPrompt.run(image: image) { [weak self] in
                let timer = Timer(timeInterval: 0.15, repeats: false) { _ in
                    self?.verifyAndClose()
                }
                RunLoop.main.add(timer, forMode: .modalPanel)
            }
            guard result == nil else {
                self.fail("Close did not cancel the pending capture")
            }
            let savedResult = AnnotationPrompt.run(image: image) { [weak self] in
                let timer = Timer(timeInterval: 0.15, repeats: false) { _ in
                    self?.verifyAndSaveWithReturn()
                }
                RunLoop.main.add(timer, forMode: .modalPanel)
            }
            guard savedResult != nil else {
                self.fail("Return did not save the pending capture")
            }
            FileHandle.standardError.write(Data("\(Self.outputPrefix): PASS\n".utf8))
            exit(0)
        }
    }

    private func verifyAndClose() {
        guard let window = NSApp.windows.first(where: { $0.title == "Annotate" && $0.isVisible }),
              let content = window.contentView,
              let close = window.standardWindowButton(.closeButton),
              close.isEnabled,
              let save = descendants(of: NSButton.self, in: content)
                .first(where: { $0.title == "Save capture" }),
              let captureNote = descendants(of: GlassTextArea.self, in: content).first,
              let brandIcon = descendants(of: LassoBrandIconView.self, in: content).first else {
            fail("Annotation prompt did not expose an enabled native close button")
        }
        guard save.keyEquivalent == "\r", save.keyEquivalentModifierMask.isEmpty else {
            fail("Save capture did not use Return as its direct shortcut")
        }
        content.layoutSubtreeIfNeeded()
        let closeFrame = close.convert(close.bounds, to: nil)
        let brandFrame = brandIcon.convert(brandIcon.bounds, to: nil)
        guard closeFrame.minY - brandFrame.maxY >= Glass.Space.xs else {
            fail("Annotation header is too close to the window controls: \(closeFrame), \(brandFrame)")
        }
        if let error = SmokeScreenshot.writeIfRequested(
            of: content,
            environmentKey: Self.screenshotEnvironmentKey
        ) {
            fail(error)
        }
        captureNote.stringValue = "This note must be discarded"
        close.performClick(nil)
    }

    private func verifyAndSaveWithReturn() {
        guard let window = NSApp.windows.first(where: { $0.title == "Annotate" && $0.isVisible }),
              let content = window.contentView,
              let save = descendants(of: NSButton.self, in: content)
                .first(where: { $0.title == "Save capture" }),
              save.keyEquivalent == "\r",
              save.keyEquivalentModifierMask.isEmpty,
              let key = NSEvent.keyEvent(
                with: .keyDown,
                location: .zero,
                modifierFlags: [],
                timestamp: ProcessInfo.processInfo.systemUptime,
                windowNumber: window.windowNumber,
                context: nil,
                characters: "\r",
                charactersIgnoringModifiers: "\r",
                isARepeat: false,
                keyCode: 36
              ),
              window.performKeyEquivalent(with: key) else {
            fail("Annotation prompt did not handle Return as Save capture")
        }
    }

    private func descendants<T: NSView>(of type: T.Type, in root: NSView) -> [T] {
        let current = (root as? T).map { [$0] } ?? []
        return current + root.subviews.flatMap { descendants(of: type, in: $0) }
    }

    private func fail(_ message: String) -> Never {
        FileHandle.standardError.write(Data("\(Self.outputPrefix): FAIL: \(message)\n".utf8))
        exit(1)
    }
}

private enum SmokeScreenshot {
    static func writeIfRequested(
        of view: NSView?,
        environmentKey: String = LibrarySettingsSmokeApp.screenshotEnvironmentKey
    ) -> String? {
        guard let view,
              let path = ProcessInfo.processInfo.environment[environmentKey],
              let bitmap = view.bitmapImageRepForCachingDisplay(in: view.bounds) else { return nil }
        view.cacheDisplay(in: view.bounds, to: bitmap)
        guard let png = bitmap.representation(using: .png, properties: [:]) else {
            return "Could not encode UI smoke screenshot"
        }
        do {
            try png.write(to: URL(fileURLWithPath: path), options: .atomic)
            return nil
        } catch {
            return "Could not write UI smoke screenshot: \(error)"
        }
    }
}
#endif
