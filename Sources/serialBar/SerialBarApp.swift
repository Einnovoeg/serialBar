// SerialBarApp.swift
//
// App entry point. Defines the menu bar item, the Serial Monitor window
// (one window per port path) and the Settings scene. Command line flags are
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

        // Serial Monitor window, one for each port path passed as the value.
        WindowGroup("Serial Monitor", id: "monitor", for: String.self) { $path in
            if let path {
                MonitorWindowView(path: path)
                    .environmentObject(model)
            } else {
                Text("Select a port from the serialBar menu.")
                    .padding(40)
            }
        }
        .defaultSize(width: 780, height: 560)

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

    // Do not restore the Settings or Monitor window on the next launch. A menu
    // bar utility should start with only its menu bar item.
    func applicationShouldSaveSecureApplicationState(_ app: NSApplication) -> Bool {
        false
    }

    func applicationShouldRestoreSecureApplicationState(_ app: NSApplication) -> Bool {
        false
    }
}
