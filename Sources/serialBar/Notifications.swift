// Notifications.swift
//
// System notification when a new serial device appears. serialBar uses the
// UserNotifications framework. A banner is shown even while serialBar is the
// frontmost app (for example when the popover is open).
//
// Notifications only work from the .app bundle. When the bare binary runs
// from a terminal, the calls are skipped.

import Foundation
import UserNotifications

final class DeviceNotifier: NSObject, UNUserNotificationCenterDelegate {

    static let shared = DeviceNotifier()

    private var didStart = false

    /// True when the process runs from a .app bundle with a bundle identifier.
    private var hasBundle: Bool {
        Bundle.main.bundleURL.pathExtension == "app" && Bundle.main.bundleIdentifier != nil
    }

    /// Set the delegate and ask for permission once. Safe to call more than once.
    func start() {
        guard hasBundle, !didStart else { return }
        didStart = true
        let center = UNUserNotificationCenter.current()
        center.delegate = self
        center.requestAuthorization(options: [.alert, .sound]) { _, _ in
            // The user decides. No action is needed here.
        }
    }

    /// Show a notification for a newly connected serial device.
    func notifyNewDevice(_ device: SerialDevice) {
        guard hasBundle, didStart else { return }
        let content = UNMutableNotificationContent()
        content.title = "New serial device"
        content.body = "\(device.name)\n\(device.path)"
        content.sound = .default

        let request = UNNotificationRequest(
            identifier: "serialBar.new.\(device.path)",
            content: content,
            trigger: nil
        )
        UNUserNotificationCenter.current().add(request)
    }

    /// Show the banner and play the sound even when serialBar is active.
    func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        willPresent notification: UNNotification,
        withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void
    ) {
        completionHandler([.banner, .sound])
    }
}
