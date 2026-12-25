// MonitorWindowManager.swift
//
// Owns the Serial Monitor windows: one NSWindow for each port path.
//
// The monitor used to live in a SwiftUI `WindowGroup(for: String.self)` scene.
// SwiftUI owns the lifetime of those value-based windows and can dismiss one
// without any close command, for example when the scene body is re-evaluated
// after the device list changes while an automation or accessibility client is
// driving the app. The monitor window must stay open until the user closes it
// (or quits serialBar), so the windows are created and kept here in AppKit.
// The content is still the SwiftUI `MonitorWindowView`.

import AppKit
import SwiftUI

/// Creates and tracks the Serial Monitor windows.
@MainActor
final class MonitorWindowManager: NSObject, NSWindowDelegate {

    /// Shared manager used by the popover.
    static let shared = MonitorWindowManager()

    /// Open windows, keyed by the port path they show.
    private var windows: [String: NSWindow] = [:]
    /// Frame of the last opened window, used to cascade the next one.
    private var lastFrame: NSRect?
    /// Windows for which AppKit asked `windowShouldClose` (close button or
    /// Cmd+W). A close without this flag came from code or the system.
    private var closeRequestedByUser: Set<ObjectIdentifier> = []
    /// True while the app is quitting, so its window closes are expected.
    private var isTerminating = false

    /// Mark the start of a quit. `AppDelegate.applicationShouldTerminate`
    /// calls this on the main thread before AppKit closes the windows, so
    /// `windowWillClose` can tell a quit from an unexpected close. A system
    /// restart or shutdown also asks to terminate, so it is covered too.
    func markQuitting() {
        isTerminating = true
        AppLog.monitor.notice("app is quitting: window closes are expected")
    }

    // MARK: - Open

    /// Show the Serial Monitor for `path`. If a window for the same port is
    /// already open, bring that window to the front instead of opening a
    /// second one.
    func open(path: String, model: AppModel) {
        if let existing = windows[path] {
            AppLog.monitor.notice("monitor open: raising existing window number=\(existing.windowNumber)")
            show(existing)
            return
        }

        // The SwiftUI view inside the window, with the shared app state.
        let root = MonitorWindowView(path: path)
            .environmentObject(model)
        let hosting = NSHostingController(rootView: root)

        // A normal titled window with the standard traffic lights. It is not
        // released when closed because the manager keeps the reference and
        // drops it in windowWillClose.
        let window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 800, height: 560),
            styleMask: [.titled, .closable, .miniaturizable, .resizable],
            backing: .buffered,
            defer: false
        )
        window.title = "Serial Monitor"
        window.contentViewController = hosting
        window.contentMinSize = NSSize(width: 720, height: 440)
        // The view's minimum size shrinks the new window; restore the
        // intended default frame (800 x 560 including the title bar).
        window.setFrame(NSRect(x: 0, y: 0, width: 800, height: 560), display: false)
        window.isReleasedWhenClosed = false
        // Each port has its own window; do not merge windows into tabs.
        window.tabbingMode = .disallowed
        window.delegate = self

        // Place the first window in the middle of the screen. Put later
        // windows a little lower and to the right so they do not fully cover
        // each other.
        if let lastFrame {
            window.setFrameTopLeftPoint(NSPoint(x: lastFrame.minX + 26, y: lastFrame.maxY - 26))
            // Keep the window fully on screen if the cascade runs off the edge.
            if let visible = (window.screen ?? NSScreen.main)?.visibleFrame, !visible.contains(window.frame) {
                window.center()
            }
        } else {
            window.center()
        }
        lastFrame = window.frame

        windows[path] = window
        AppLog.monitor.notice("monitor open: new window number=\(window.windowNumber) frame=\(NSStringFromRect(window.frame), privacy: .public)")
        show(window)
    }

    /// Bring a monitor window to the front and make it the key window.
    private func show(_ window: NSWindow) {
        // serialBar is an accessory app, so activate it explicitly or the
        // window can open behind the frontmost app.
        NSApp.activate(ignoringOtherApps: true)
        window.makeKeyAndOrderFront(nil)
    }

    // MARK: - Close

    /// AppKit asks this for a user close: the red close button or Cmd+W.
    /// `NSWindow.close()` (for example a scene teardown by the system) skips
    /// this method. Returning true lets the window close.
    func windowShouldClose(_ sender: NSWindow) -> Bool {
        closeRequestedByUser.insert(ObjectIdentifier(sender))
        AppLog.monitor.notice("windowShouldClose: user close requested window number=\(sender.windowNumber)")
        return true
    }

    /// Forget a window after it closes. The content view's `onDisappear`
    /// closes the serial port.
    ///
    /// Every close is logged with its origin. A close with
    /// `userRequested=false` and `terminating=false` did not come from the
    /// user; the stack frames show what closed the window.
    func windowWillClose(_ notification: Notification) {
        guard let closing = notification.object as? NSWindow else { return }
        let userRequested = closeRequestedByUser.remove(ObjectIdentifier(closing)) != nil
        let caller = Self.callerFrames()
        AppLog.monitor.notice(
            "windowWillClose: window number=\(closing.windowNumber) userRequested=\(userRequested, privacy: .public) terminating=\(self.isTerminating, privacy: .public) appActive=\(NSApp.isActive, privacy: .public) stack=\(caller, privacy: .public)"
        )
        // The loop works on a copy of the dictionary, so removing the entry
        // for this window here is safe. Normally this drops exactly one path.
        for (path, window) in windows where window === closing {
            windows[path] = nil
        }
    }

    /// Record a minimized window. A minimized window is not gone, but it
    /// looks missing, so it is logged too.
    func windowDidMiniaturize(_ notification: Notification) {
        if let window = notification.object as? NSWindow {
            AppLog.monitor.notice("windowDidMiniaturize: window number=\(window.windowNumber)")
        }
    }

    /// Record a window that comes back from the Dock.
    func windowDidDeminiaturize(_ notification: Notification) {
        if let window = notification.object as? NSWindow {
            AppLog.monitor.notice("windowDidDeminiaturize: window number=\(window.windowNumber)")
        }
    }

    // MARK: - Logging helpers

    /// Shorten the top stack frames of the current call. Addresses and module
    /// load addresses are dropped so the log line stays readable.
    private static func callerFrames(_ limit: Int = 16) -> String {
        let frames = Thread.callStackSymbols.prefix(limit).map { line in
            let parts = line.split(separator: " ", omittingEmptySubsequences: true)
            // Format: index, image, address, symbol..., +, offset.
            guard parts.count >= 4 else { return String(line.prefix(80)) }
            return parts.dropFirst(3).joined(separator: " ")
        }
        let joined = frames.joined(separator: " <- ")
        // Keep the log line readable; the first frames name the caller.
        return joined.count > 1400 ? String(joined.prefix(1400)) + " ..." : joined
    }
}
