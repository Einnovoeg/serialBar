// SerialDiscovery.swift
//
// Finds every serial port on the Mac with IOKit and collects the hardware
// facts behind it. IOKit keeps the facts in a tree: the IOSerialBSDClient node
// gives the `/dev/cu.*` path, and its parent chain holds the USB device
// (vendor ID, product ID, serial number, speed) and the kernel driver.
//
// The discovery code only reports what the registry says. It never invents a
// board name; `DeviceCatalog` turns the raw facts into readable text.

import Foundation
import IOKit

enum SerialDiscovery {

    /// Classes that are part of the plumbing and never the driver we want to
    /// show. They sit between the port node and the real driver.
    private static let skipClasses: Set<String> = [
        "IOSerialBSDClient",
        "IOSerialStreamSync",
        "IOSerialFamily",
        "IOUSBHostInterface",
        "IOUSBInterface",
        "IOUSBHostDevice",
        "IOUSBDevice",
        "IOUSBHostDevice",
        "IOUSBFamily",
        "IOService",
        "IOPCIDevice",
        // Generic DriverKit serial classes. The real driver name is in the
        // IOUserClass property of the same node.
        "IOUserSerial",
        "IOUserPseudoSerial",
        "IOUserService",
        "IOUserUserClient"
    ]

    /// Lower-case parts of a class or bundle name that look like a serial driver.
    private static let driverHints: [String] = [
        "serial", "usbcdc", "acm", "chcom", "ch34", "ftdi", "cp210",
        "prolific", "usbserial", "usbmodem", "usbuart", "silabs"
    ]

    /// Return all serial ports, sorted with real devices first.
    static func allDevices() -> [SerialDevice] {
        guard let matching = IOServiceMatching("IOSerialBSDClient") else { return [] }

        var iterator: io_iterator_t = 0
        guard IOServiceGetMatchingServices(kIOMainPortDefault, matching, &iterator) == KERN_SUCCESS else {
            return []
        }
        defer { IOObjectRelease(iterator) }

        var devices: [SerialDevice] = []
        var seenPaths = Set<String>()

        while true {
            let service = IOIteratorNext(iterator)
            if service == 0 { break }
            // The iterator gives us one reference to each service.
            defer { IOObjectRelease(service) }

            guard let device = readDevice(service), !seenPaths.contains(device.path) else { continue }
            seenPaths.insert(device.path)
            devices.append(device)
        }

        devices.sort { lhs, rhs in
            if lhs.isSystem != rhs.isSystem { return !lhs.isSystem }
            if lhs.name != rhs.name { return lhs.name.localizedCaseInsensitiveCompare(rhs.name) == .orderedAscending }
            return lhs.path < rhs.path
        }
        return devices
    }

    /// Read one port node and walk up its parent chain.
    private static func readDevice(_ service: io_object_t) -> SerialDevice? {
        guard let path = string(service, "IOCalloutDevice") else { return nil }
        let ttyPath = string(service, "IODialinDevice") ?? path
        let node = string(service, "IOTTYDevice") ?? (path as NSString).lastPathComponent

        var usb: USBInfoSnapshot?
        var driver: String?
        var firstParentClass: String?
        var isBluetooth = false
        var isOnboard = false
        var bluetoothName: String?
        var classNames: [String] = []

        var current = service
        var owned = false
        var depth = 0

        while depth < 24 {
            depth += 1
            let rawClassName = IOObjectCopyClass(current)?.takeRetainedValue() as String? ?? ""
            let bundle = string(current, "CFBundleIdentifier")
            // DriverKit nodes report a generic IOClass such as IOUserService.
            // The property IOUserClass carries the real driver class name.
            var className = rawClassName
            if ["IOUserService", "IOUserSerial", "IOUserUserClient"].contains(rawClassName),
               let userClass = string(current, "IOUserClass"), !userClass.isEmpty {
                className = userClass
            }
            classNames.append(className)

            // Bluetooth serial ports are provided by a Bluetooth driver.
            if className.localizedCaseInsensitiveContains("bluetooth") || bundle?.localizedCaseInsensitiveContains("bluetooth") == true {
                isBluetooth = true
            }
            if bluetoothName == nil, let name = string(current, "BTTTYName") {
                bluetoothName = name
                isBluetooth = true
            }
            if className.contains("OnboardSerial") || bundle?.contains("OnboardSerial") == true {
                isOnboard = true
            }

            // USB device facts.
            if className == "IOUSBHostDevice" || className == "IOUSBDevice" {
                if usb == nil {
                    usb = USBInfoSnapshot(
                        vendorID: number(current, "idVendor"),
                        productID: number(current, "idProduct"),
                        vendorName: string(current, "USB Vendor Name").map(cleanUSBName),
                        productName: string(current, "USB Product Name").map(cleanUSBName),
                        serial: string(current, "USB Serial Number"),
                        speed: USBSpeed(code: number(current, "Device Speed")),
                        bcdDevice: number(current, "bcdDevice"),
                        locationID: number(current, "locationID")
                    )
                }
            }

            // Candidate driver: the first class that looks like a serial driver.
            if driver == nil, !skipClasses.contains(className) {
                let lower = className.lowercased()
                let lowerBundle = bundle?.lowercased() ?? ""
                let isFamilyBundle = lowerBundle == "com.apple.iokit.ioserialfamily"
                let looksLikeDriver = driverHints.contains { lower.contains($0) }
                if looksLikeDriver && !isFamilyBundle {
                    driver = className
                }
            }

            // Remember the class right above the port node as a last resort.
            if depth == 2, firstParentClass == nil {
                firstParentClass = className
            }

            // Move to the parent. The parent we get back is owned by us.
            var parent: io_registry_entry_t = 0
            let result = IORegistryEntryGetParentEntry(current, kIOServicePlane, &parent)
            if owned {
                IOObjectRelease(current)
                owned = false
            }
            if result != KERN_SUCCESS { break }
            current = parent
            owned = true
        }
        if owned { IOObjectRelease(current) }

        // Bluetooth description can also be in "BTTTYName" on a parent, or in a
        // "Bluetooth ..." device name. Fall back to the node when nothing else.
        if isBluetooth && bluetoothName == nil {
            bluetoothName = node
        }

        let identity = DeviceCatalog.identify(usb: usb, node: node, isBluetooth: isBluetooth, bluetoothName: bluetoothName)

        let isSystem = isOnboard
            || node == "debug-console"
            || node == "Bluetooth-Incoming-Port"

        // A virtual port is a software pseudo serial port: no USB parent, not
        // Bluetooth and not a built-in system port. It is hidden by default.
        let isVirtual = usb == nil && !isBluetooth && !isSystem

        return SerialDevice(
            path: path,
            ttyPath: ttyPath,
            node: node,
            name: identity.name,
            summary: identity.summary,
            category: identity.category,
            vendorID: usb?.vendorID,
            productID: usb?.productID,
            vendorName: usb?.vendorName,
            productName: usb?.productName,
            usbSerial: usb?.serial,
            usbSpeed: usb?.speed,
            bcdDevice: usb?.bcdDevice,
            locationID: usb?.locationID,
            driver: driver ?? firstParentClass,
            isBluetooth: isBluetooth,
            isSystem: isSystem,
            isVirtual: isVirtual,
            notes: identity.notes
        )
    }

    // MARK: - Registry property helpers

    /// USB strings often use underscores for spaces (for example
    /// `USB JTAG_serial debug unit`). Show them the way people write them.
    private static func cleanUSBName(_ value: String) -> String {
        value.replacingOccurrences(of: "_", with: " ")
    }

    /// Copy one registry property as a Core Foundation object and own it.
    private static func property(_ entry: io_registry_entry_t, _ key: String) -> AnyObject? {
        IORegistryEntryCreateCFProperty(entry, key as CFString, kCFAllocatorDefault, 0)?.takeRetainedValue()
    }

    /// Read a non-empty string property.
    private static func string(_ entry: io_registry_entry_t, _ key: String) -> String? {
        guard let value = property(entry, key) as? String else { return nil }
        let trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? nil : trimmed
    }

    /// Read an integer property.
    private static func number(_ entry: io_registry_entry_t, _ key: String) -> Int? {
        property(entry, key) as? Int
    }
}
