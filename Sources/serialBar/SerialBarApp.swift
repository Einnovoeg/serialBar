// SerialBarApp.swift
//
// App entry point. Defines the menu bar item and the Settings scene. Serial
// Monitor windows are created by MonitorWindowManager (AppKit) so their
// lifetime does not depend on SwiftUI scene updates. Command line flags are
// handled first so `serialBar --list` works without starting the UI.

import SwiftUI
import AppKit

@main
struct SerialBarApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate
    @StateObject private var model = AppModel()

    init() {
        if CLI.runIfRequested() {
            exit(0)
        }
    }

    var body: some Scene {
        // Menu bar item with a custom label: a serial port icon drawn by
        // StatusIcon (it covers USB, Bluetooth and virtual ports, so a USB
        // logo would be too narrow), plus the number of connected devices.
        MenuBarExtra {
            PopoverView()
                .environmentObject(model)
        } label: {
            HStack(spacing: 2) {
                Image(nsImage: StatusIcon.template)
                if model.badgeCount > 0 {
                    Text("\(model.badgeCount)")
                }
            }
        }
        .menuBarExtraStyle(.window)

        Settings {
            SettingsView()
                .environmentObject(model)
        }
    }
}

/// Keeps serialBar as a menu bar accessory app with no Dock icon.
final class AppDelegate: NSObject, NSApplicationDelegate {
    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.accessory)
        // Ask for notification permission once (for new-device alerts).
        DeviceNotifier.shared.start()
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        false
    }

    /// Runs for a Quit from the menu, Cmd+Q, or a system restart or shutdown.
    /// Mark the quit before AppKit closes the monitor windows so their close
    /// log lines say the quit was expected.
    func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
        MonitorWindowManager.shared.markQuitting()
        return .terminateNow
    }

    // Do not restore the Settings or Monitor window on the next launch. A menu
    // bar utility should start with only its menu bar item.
    func applicationShouldSaveSecureApplicationState(_ app: NSApplication) -> Bool {
        false
    }

    func applicationShouldRestoreSecureApplicationState(_ app: NSApplication) -> Bool {
        false
    }
}
