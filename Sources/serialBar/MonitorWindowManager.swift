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

    private override init() {
        super.init()
    }

    // MARK: - Open

    /// Show the Serial Monitor for `path`. If a window for the same port is
    /// already open, bring that window to the front instead of opening a
    /// second one.
    func open(path: String, model: AppModel) {
        if let existing = windows[path] {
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

    /// Forget a window after the user closes it. The content view's
    /// `onDisappear` closes the serial port.
    func windowWillClose(_ notification: Notification) {
        guard let closing = notification.object as? NSWindow else { return }
        for (path, window) in windows where window === closing {
            windows[path] = nil
        }
    }
}
