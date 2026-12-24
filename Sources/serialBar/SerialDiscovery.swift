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
        var driverBundle: String?
        var firstParentClass: String?
        var isBluetooth = false
        var isOnboard = false
        var bluetoothName: String?
        var classNames: [String] = []

        // Extra facts for the expanded card. All are optional.
        let serialType = string(service, "IOSerialBSDClientType")
        let servicePath = registryPath(service)
        var usbNodeName: String?
        var usbDevicePath: String?
        var usbAddress: Int?
        var usbVersion: Int?
        var usbPowerDraw: Int?
        var usbConfiguration: Int?
        var usbConfigurationCount: Int?
        var usbMaxPacketSize0: Int?
        var deviceClassCode: Int?
        var deviceSubClass: Int?
        var deviceProtocol: Int?
        var interfaceNumber: Int?
        var interfaceClass: Int?
        var interfaceSubClass: Int?
        var interfaceProtocol: Int?
        var interfaceEndpoints: Int?
        var interfaceCaptured = false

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
                    usbNodeName = entryName(current)
                    usbDevicePath = registryPath(current)
                    usbAddress = number(current, "USB Address")
                    usbVersion = number(current, "bcdUSB")
                    usbPowerDraw = number(current, "UsbPowerSinkAllocation")
                    usbConfiguration = number(current, "kUSBCurrentConfiguration")
                    usbConfigurationCount = number(current, "bNumConfigurations")
                    usbMaxPacketSize0 = number(current, "bMaxPacketSize0")
                    deviceClassCode = number(current, "bDeviceClass")
                    deviceSubClass = number(current, "bDeviceSubClass")
                    deviceProtocol = number(current, "bDeviceProtocol")
                }
            }

            // The USB interface that the serial driver uses (the first one on
            // the way up from the port node).
            if !interfaceCaptured && (className == "IOUSBHostInterface" || className == "IOUSBInterface") {
                interfaceCaptured = true
                interfaceNumber = number(current, "bInterfaceNumber")
                interfaceClass = number(current, "bInterfaceClass")
                interfaceSubClass = number(current, "bInterfaceSubClass")
                interfaceProtocol = number(current, "bInterfaceProtocol")
                interfaceEndpoints = number(current, "bNumEndpoints")
            }

            // Candidate driver: the first class that looks like a serial driver.
            if driver == nil, !skipClasses.contains(className) {
                let lower = className.lowercased()
                let lowerBundle = bundle?.lowercased() ?? ""
                let isFamilyBundle = lowerBundle == "com.apple.iokit.ioserialfamily"
                let looksLikeDriver = driverHints.contains { lower.contains($0) }
                if looksLikeDriver && !isFamilyBundle {
                    driver = className
                    driverBundle = bundle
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

        // Extra facts, in a fixed order. Empty values are skipped.
        var facts: [DeviceFact] = []
        if let usbNodeName { facts.append(DeviceFact(label: "USB node", value: usbNodeName)) }
        if let usbAddress { facts.append(DeviceFact(label: "USB address", value: "\(usbAddress)")) }
        if let usbVersion {
            facts.append(DeviceFact(label: "USB version", value: bcdText(usbVersion)))
        }
        if let deviceClassCode, let deviceSubClass, let deviceProtocol {
            facts.append(DeviceFact(
                label: "Device class",
                value: usbClassText(classCode: deviceClassCode, subclass: deviceSubClass, protocolCode: deviceProtocol)
            ))
        }
        if let usbMaxPacketSize0 {
            facts.append(DeviceFact(label: "Max packet size", value: "\(usbMaxPacketSize0) bytes (endpoint 0)"))
        }
        if let usbPowerDraw, usbPowerDraw > 0 {
            facts.append(DeviceFact(label: "Power draw", value: "\(usbPowerDraw) mA (requested)"))
        }
        if let usbConfiguration {
            let total = usbConfigurationCount.map { " of \($0)" } ?? ""
            facts.append(DeviceFact(label: "Configuration", value: "\(usbConfiguration)\(total)"))
        }
        if let interfaceNumber {
            facts.append(DeviceFact(label: "USB interface", value: "#\(interfaceNumber)"))
        }
        if let interfaceClass {
            let sub = interfaceSubClass ?? 0
            let proto = interfaceProtocol ?? 0
            facts.append(DeviceFact(
                label: "Interface class",
                value: usbClassText(classCode: interfaceClass, subclass: sub, protocolCode: proto)
            ))
        }
        if let interfaceEndpoints {
            facts.append(DeviceFact(label: "Interface endpoints", value: "\(interfaceEndpoints)"))
        }
        if let serialType { facts.append(DeviceFact(label: "Serial type", value: serialType)) }
        if let driverBundle { facts.append(DeviceFact(label: "Driver bundle", value: driverBundle)) }
        if let usbDevicePath { facts.append(DeviceFact(label: "USB registry path", value: usbDevicePath)) }
        if let servicePath { facts.append(DeviceFact(label: "Port registry path", value: servicePath)) }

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
            notes: identity.notes,
            facts: facts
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

    /// Full path of a node in the IOService plane.
    private static func registryPath(_ entry: io_registry_entry_t) -> String? {
        var buffer = [CChar](repeating: 0, count: 1024)
        guard IORegistryEntryGetPath(entry, kIOServicePlane, &buffer) == KERN_SUCCESS else { return nil }
        let value = String(cString: buffer)
        return value.isEmpty ? nil : value
    }

    /// Node name in the registry, for example `USB JTAG/serial debug unit@02123400`.
    private static func entryName(_ entry: io_registry_entry_t) -> String? {
        var buffer = [CChar](repeating: 0, count: 256)
        guard IORegistryEntryGetName(entry, &buffer) == KERN_SUCCESS else { return nil }
        let value = String(cString: buffer)
        return value.isEmpty ? nil : value
    }

    /// Readable USB class name plus the raw class:subclass:protocol bytes.
    private static func usbClassText(classCode: Int, subclass: Int, protocolCode: Int) -> String {
        let names: [Int: String] = [
            0x00: "Defined by interface",
            0x01: "Audio",
            0x02: "CDC Communications",
            0x03: "HID",
            0x07: "Printer",
            0x08: "Mass Storage",
            0x09: "Hub",
            0x0A: "CDC Data",
            0x0E: "Video",
            0xE0: "Wireless controller",
            0xEF: "Miscellaneous / composite",
            0xFF: "Vendor specific"
        ]
        let name = names[classCode] ?? String(format: "Class 0x%02X", classCode)
        return String(format: "%@ (0x%02X:0x%02X:0x%02X)", name, classCode, subclass, protocolCode)
    }

    /// BCD version such as 0x0200 shown as `2.00`.
    private static func bcdText(_ value: Int) -> String {
        String(format: "%X.%02X", (value >> 8) & 0xFF, value & 0xFF)
    }
}
