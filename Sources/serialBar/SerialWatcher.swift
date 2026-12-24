// SerialWatcher.swift
//
// Watches the IOKit registry for serial ports that appear or go away. IOKit
// sends a notification as soon as an IOSerialBSDClient node is published or
// terminated, so the menu bar list updates at once instead of waiting for the
// next timer tick. AppModel still keeps a 2-second poll as a safety net.
//
// The notifications arrive on the main run loop. The callback drains the
// iterator (IOKit requires this) and calls `onChanged`.

import Foundation
import IOKit

final class SerialWatcher {

    private var notifyPort: IONotificationPortRef?
    private var publishIterator: io_iterator_t = 0
    private var terminateIterator: io_iterator_t = 0
    private let onChanged: () -> Void

    /// Start watching for serial port changes. Keep this object alive.
    init(onChanged: @escaping () -> Void) {
        self.onChanged = onChanged

        guard let port = IONotificationPortCreate(kIOMainPortDefault) else { return }
        notifyPort = port
        if let source = IONotificationPortGetRunLoopSource(port)?.takeUnretainedValue() {
            CFRunLoopAddSource(CFRunLoopGetMain(), source, .commonModes)
        }

        let context = Unmanaged.passUnretained(self).toOpaque()

        // Called by IOKit when a serial port node appears or disappears.
        let callback: IOServiceMatchingCallback = { refCon, iterator in
            guard let refCon else { return }
            let watcher = Unmanaged<SerialWatcher>.fromOpaque(refCon).takeUnretainedValue()
            watcher.drain(iterator)
            watcher.fire()
        }

        // Port added.
        if let matching = IOServiceMatching("IOSerialBSDClient") {
            let result = IOServiceAddMatchingNotification(
                port, kIOPublishNotification, matching, callback, context, &publishIterator
            )
            if result == KERN_SUCCESS {
                // The first call returns the ports that already exist. Drain
                // them so the notification stays armed for new ports.
                drain(publishIterator)
            }
        }

        // Port removed.
        if let matching = IOServiceMatching("IOSerialBSDClient") {
            let result = IOServiceAddMatchingNotification(
                port, kIOTerminatedNotification, matching, callback, context, &terminateIterator
            )
            if result == KERN_SUCCESS {
                drain(terminateIterator)
            }
        }
    }

    deinit {
        if publishIterator != 0 { IOObjectRelease(publishIterator) }
        if terminateIterator != 0 { IOObjectRelease(terminateIterator) }
        if let notifyPort {
            IONotificationPortDestroy(notifyPort)
        }
    }

    /// Consume every object in an iterator so the notification can fire again.
    private func drain(_ iterator: io_iterator_t) {
        while true {
            let service = IOIteratorNext(iterator)
            if service == 0 { break }
            IOObjectRelease(service)
        }
    }

    /// Tell the owner that the list may have changed.
    private func fire() {
        DispatchQueue.main.async { [onChanged] in
            onChanged()
        }
    }
}
