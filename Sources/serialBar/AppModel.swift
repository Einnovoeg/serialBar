// AppModel.swift
//
// Shared state for the menu bar popover, the Serial Monitor window and the
// Settings window. It holds the device list, refreshes it every two seconds,
// saves the user preferences and controls the login item.

import Foundation
import AppKit
import Combine
import ServiceManagement

@MainActor
final class AppModel: ObservableObject {

    /// All ports found on the last refresh, including system ports.
    @Published private(set) var devices: [SerialDevice] = []

    /// Show built-in and virtual ports in the list. Off by default.
    @Published var showSystemPorts: Bool {
        didSet {
            guard oldValue != showSystemPorts else { return }
            UserDefaults.standard.set(showSystemPorts, forKey: Keys.showSystemPorts)
        }
    }

    /// Baud rate the Serial Monitor uses when it opens a port.
    @Published var defaultBaud: Int {
        didSet {
            guard oldValue != defaultBaud else { return }
            UserDefaults.standard.set(defaultBaud, forKey: Keys.defaultBaud)
        }
    }

    /// Short message shown at the bottom of the popover for two seconds.
    @Published var toast: String?

    /// True when serialBar is registered to start at login.
    @Published var launchAtLogin = false
    /// Error text from the last login item change.
    @Published var launchAtLoginError: String?

    /// Baud rates offered in the Monitor window and in Settings.
    static let baudRates: [Int] = [
        1200, 2400, 4800, 9600, 19200, 38400, 57600, 74880,
        115200, 230400, 250000, 460800, 500000, 921600,
        1000000, 1500000, 2000000
    ]

    private enum Keys {
        static let showSystemPorts = "showSystemPorts"
        static let defaultBaud = "defaultBaud"
    }

    private var timer: Timer?
    private var toastWorkItem: DispatchWorkItem?
    private var isSyncingLoginItem = false

    init() {
        let defaults = UserDefaults.standard
        showSystemPorts = defaults.bool(forKey: Keys.showSystemPorts)
        let savedBaud = defaults.integer(forKey: Keys.defaultBaud)
        defaultBaud = savedBaud > 0 ? savedBaud : 115200

        refresh()

        // Poll IOKit every two seconds. USB-serial devices can appear and
        // disappear without a notification that is reliable for all drivers.
        let newTimer = Timer(timeInterval: 2.0, repeats: true) { [weak self] _ in
            Task { @MainActor [weak self] in
                self?.refresh()
            }
        }
        RunLoop.main.add(newTimer, forMode: .common)
        timer = newTimer

        syncLoginItemState()
    }

    // MARK: - Derived device lists

    /// Devices shown in the popover.
    var visibleDevices: [SerialDevice] {
        showSystemPorts ? devices : devices.filter { !$0.isSystem }
    }

    /// Number shown in the menu bar: real (non-system) ports only.
    var badgeCount: Int {
        devices.filter { !$0.isSystem }.count
    }

    /// Number of system ports hidden by the current filter.
    var hiddenSystemCount: Int {
        devices.filter { $0.isSystem }.count
    }

    // MARK: - Refresh

    /// Read the current port list from IOKit.
    func refresh() {
        let found = SerialDiscovery.allDevices()
        if found != devices {
            devices = found
        }
    }

    // MARK: - Feedback and clipboard

    /// Show a short message in the popover.
    func showToast(_ message: String) {
        toastWorkItem?.cancel()
        toast = message
        let work = DispatchWorkItem { [weak self] in
            self?.toast = nil
        }
        toastWorkItem = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 2.0, execute: work)
    }

    /// Copy text to the clipboard and show a confirmation.
    func copy(_ text: String, confirmation: String) {
        let pasteboard = NSPasteboard.general
        pasteboard.clearContents()
        pasteboard.setString(text, forType: .string)
        showToast(confirmation)
    }

    // MARK: - Launch at login

    /// Register or unregister the main app as a login item.
    func setLaunchAtLogin(_ enabled: Bool) {
        guard !isSyncingLoginItem else { return }
        launchAtLoginError = nil
        do {
            if enabled {
                try SMAppService.mainApp.register()
            } else {
                try SMAppService.mainApp.unregister()
            }
            launchAtLogin = enabled
        } catch {
            launchAtLoginError = error.localizedDescription
            launchAtLogin = SMAppService.mainApp.status == .enabled
        }
    }

    /// Read the current login item state without changing it.
    private func syncLoginItemState() {
        isSyncingLoginItem = true
        launchAtLogin = SMAppService.mainApp.status == .enabled
        isSyncingLoginItem = false
    }
}
