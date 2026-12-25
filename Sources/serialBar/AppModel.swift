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

    /// Show virtual (software pseudo) serial ports in the list. Off by default.
    @Published var showVirtualPorts: Bool {
        didSet {
            guard oldValue != showVirtualPorts else { return }
            UserDefaults.standard.set(showVirtualPorts, forKey: Keys.showVirtualPorts)
        }
    }

    /// Show Bluetooth serial ports in the list. Off by default.
    @Published var showBluetoothPorts: Bool {
        didSet {
            guard oldValue != showBluetoothPorts else { return }
            UserDefaults.standard.set(showBluetoothPorts, forKey: Keys.showBluetoothPorts)
        }
    }

    /// Show a notification when a new serial device appears. On by default.
    @Published var notifyOnNewDevice: Bool {
        didSet {
            guard oldValue != notifyOnNewDevice else { return }
            UserDefaults.standard.set(notifyOnNewDevice, forKey: Keys.notifyOnNewDevice)
        }
    }

    /// Sequence used by the Reset action in the popover and the Monitor.
    @Published var resetSequence: ResetSequence {
        didSet {
            guard oldValue != resetSequence else { return }
            UserDefaults.standard.set(resetSequence.rawValue, forKey: Keys.resetSequence)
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
    /// Path of the device card whose details are open. Lifting this state lets
    /// the popover grow so the details are visible without a tiny scroll area.
    @Published var expandedDevicePath: String?
    /// Path of a newly connected device. The popover scrolls the card into
    /// view once and then clears this value.
    @Published var focusDevicePath: String?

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
        static let showVirtualPorts = "showVirtualPorts"
        static let showBluetoothPorts = "showBluetoothPorts"
        static let defaultBaud = "defaultBaud"
        static let notifyOnNewDevice = "notifyOnNewDevice"
        static let resetSequence = "resetSequence"
    }

    private var timer: Timer?
    /// IOKit notifications for serial ports that appear or go away.
    private var watcher: SerialWatcher?
    private var toastWorkItem: DispatchWorkItem?
    private var isSyncingLoginItem = false
    /// Paths seen on the last refresh. Nil before the first refresh, so the
    /// ports that already exist at launch do not trigger a notification.
    private var knownPaths: Set<String>?

    init() {
        let defaults = UserDefaults.standard
        showSystemPorts = defaults.bool(forKey: Keys.showSystemPorts)
        showVirtualPorts = defaults.bool(forKey: Keys.showVirtualPorts)
        showBluetoothPorts = defaults.bool(forKey: Keys.showBluetoothPorts)
        let savedBaud = defaults.integer(forKey: Keys.defaultBaud)
        defaultBaud = savedBaud > 0 ? savedBaud : 115200
        let savedSequence = defaults.string(forKey: Keys.resetSequence) ?? ""
        resetSequence = ResetSequence(rawValue: savedSequence) ?? .rtsPulse
        // Notifications are on by default; respect an explicit "off".
        if let savedNotify = defaults.object(forKey: Keys.notifyOnNewDevice) as? Bool {
            notifyOnNewDevice = savedNotify
        } else {
            notifyOnNewDevice = true
        }

        refresh()

        // Refresh the moment a serial port node appears or goes away.
        watcher = SerialWatcher { [weak self] in
            Task { @MainActor [weak self] in
                self?.refresh()
            }
        }

        // Keep a 2-second poll as a safety net for drivers that do not post
        // registry notifications for every change.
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

    /// True when the device passes the user's filters.
    private func passesFilters(_ device: SerialDevice) -> Bool {
        if device.isSystem && !showSystemPorts { return false }
        if device.isVirtual && !showVirtualPorts { return false }
        if device.isBluetooth && !showBluetoothPorts { return false }
        return true
    }

    /// Devices shown in the popover.
    var visibleDevices: [SerialDevice] {
        devices.filter(passesFilters)
    }

    /// Number shown in the menu bar: visible non-system ports only.
    var badgeCount: Int {
        devices.filter { passesFilters($0) && !$0.isSystem }.count
    }

    /// Number of hidden ports that are system, virtual or Bluetooth.
    var hiddenSystemCount: Int {
        devices.filter { $0.isSystem && !$0.isBluetooth }.count
    }

    /// Ports that exist but are hidden by the current filters.
    var hiddenPorts: [SerialDevice] {
        devices.filter { !passesFilters($0) }
    }

    // MARK: - Refresh

    /// Read the current port list from IOKit. New visible devices get a toast
    /// in the popover and, when enabled, a system notification.
    func refresh() {
        let found = SerialDiscovery.allDevices()

        if let known = knownPaths {
            let newDevices = found.filter { !known.contains($0.path) && passesFilters($0) }
            if let firstNew = newDevices.first {
                // Collapse any open card and scroll to the new device so a
                // hot-plugged board is visible at once.
                expandedDevicePath = nil
                focusDevicePath = firstNew.path
            }
            for device in newDevices {
                showToast("New device: \(device.name)")
                if notifyOnNewDevice {
                    DeviceNotifier.shared.notifyNewDevice(device)
                }
            }
        }
        knownPaths = Set(found.map { $0.path })

        // Forget an open card whose port has gone away.
        if let expanded = expandedDevicePath, !found.contains(where: { $0.path == expanded }) {
            expandedDevicePath = nil
        }

        if found != devices {
            devices = found
        }
    }

    // MARK: - Serial Monitor window

    /// Open the Serial Monitor window for a port path, or bring its existing
    /// window to the front.
    func openMonitor(_ path: String) {
        MonitorWindowManager.shared.open(path: path, model: self)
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
