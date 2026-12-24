// SerialDevice.swift
//
// Data model for one discovered serial port and everything serialBar knows
// about the hardware behind it. The model is a plain Codable value type so the
// command line (`serialBar --json`) and the UI show exactly the same facts.

import Foundation

/// Broad device family. It selects the card icon and tint, and gives the user a
/// quick visual cue about what kind of board is attached.
enum DeviceCategory: String, Codable, CaseIterable {
    case espressif
    case arduino
    case raspberryPi
    case stm32
    case microbit
    case teensy
    case ftdi
    case siliconLabs
    case wch
    case prolific
    case usbUart
    case bluetooth
    case systemPort
    case generic

    /// SF Symbol shown in the device card. All names exist in SF Symbols 5
    /// (macOS 14 and later).
    var symbolName: String {
        switch self {
        case .espressif:   return "cpu"
        case .arduino:     return "bolt.horizontal.circle"
        case .raspberryPi: return "circle.hexagongrid"
        case .stm32:       return "square.stack.3d.up"
        case .microbit:    return "square.grid.3x3"
        case .teensy:      return "hare"
        case .ftdi:        return "waveform.path"
        case .siliconLabs: return "waveform.path.ecg"
        case .wch:         return "waveform.path"
        case .prolific:    return "waveform.path"
        case .usbUart:     return "waveform.path"
        case .bluetooth:   return "wave.3.right"
        case .systemPort:  return "gearshape"
        case .generic:     return "waveform.path"
        }
    }
}

/// Speed the device negotiated on the USB bus. Useful when checking a cable:
/// an ESP32-S3 native USB port normally runs at full speed (12 Mbps).
enum USBSpeed: String, Codable {
    case low
    case full
    case high
    case superSpeed
    case unknown

    /// IOKit `Device Speed` codes: 0 low, 1 full, 2 high, 3 super speed.
    init(code: Int?) {
        switch code {
        case 0: self = .low
        case 1: self = .full
        case 2: self = .high
        case 3: self = .superSpeed
        default: self = .unknown
        }
    }

    /// Long form, shown in the expanded details table.
    var title: String {
        switch self {
        case .low:        return "Low-speed (1.5 Mbps)"
        case .full:       return "Full-speed (12 Mbps)"
        case .high:       return "High-speed (480 Mbps)"
        case .superSpeed: return "SuperSpeed (5 Gbps)"
        case .unknown:    return "Unknown"
        }
    }

    /// Short form, shown as an info chip.
    var shortTitle: String {
        switch self {
        case .low:        return "1.5 Mbps"
        case .full:       return "12 Mbps"
        case .high:       return "480 Mbps"
        case .superSpeed: return "5 Gbps"
        case .unknown:    return "Unknown speed"
        }
    }
}

/// One extra hardware fact read from the IOKit registry. These facts help tell
/// two identical boards apart (for example USB address, interface class or
/// the registry node name with its USB location).
struct DeviceFact: Codable, Hashable {
    let label: String
    let value: String
}

/// One serial port together with the USB device that provides it.
struct SerialDevice: Identifiable, Codable, Hashable {
    /// The callout device path, for example `/dev/cu.usbmodem123401`. The path
    /// is unique on the system, so it also serves as the identity of the card
    /// and the value passed to the Serial Monitor window.
    let path: String
    /// The dial-in device path, for example `/dev/tty.usbmodem123401`.
    let ttyPath: String
    /// The short device node name, for example `usbmodem123401`.
    let node: String
    /// Best name for the device or bridge chip, for example
    /// "Espressif USB Serial/JTAG".
    let name: String
    /// One line that explains what the device is and where it is found.
    let summary: String
    /// Device family, used for the icon and tint.
    let category: DeviceCategory

    // USB facts reported by the device itself. All are optional because some
    // ports (built-in UART, Bluetooth serial) have no USB parent.
    let vendorID: Int?
    let productID: Int?
    let vendorName: String?
    let productName: String?
    let usbSerial: String?
    let usbSpeed: USBSpeed?
    let bcdDevice: Int?
    let locationID: Int?

    /// Kernel driver class that owns the port, for example `AppleUSBCHCOM`.
    let driver: String?
    /// True when the port is provided by a Bluetooth serial service.
    let isBluetooth: Bool
    /// True for built-in ports the user normally does not want to see, such as
    /// `debug-console` and the Bluetooth incoming port.
    let isSystem: Bool
    /// True for software-created pseudo serial ports (no USB device, no
    /// Bluetooth link). They are hidden by default.
    let isVirtual: Bool
    /// Short firmware development tips for this device family.
    let notes: [String]
    /// More facts from the registry: USB address, USB version, device and
    /// interface class, endpoints, power draw, registry paths and driver
    /// bundle. Shown in the expanded card and included in JSON output.
    let facts: [DeviceFact]

    var id: String { path }

    /// USB vendor and product ID as `VVVV:PPPP`. Nil when there is no USB parent.
    var vidPid: String? {
        guard let vendorID, let productID else { return nil }
        return String(format: "%04X:%04X", vendorID, productID)
    }

    /// Location ID of the USB device in hex, for example `0x00123400`.
    var locationText: String? {
        guard let locationID else { return nil }
        return String(format: "0x%08X", locationID)
    }

    /// Text used by the "Copy device report" action. Plain text so it can be
    /// pasted into an issue, a chat or a build script comment.
    var reportText: String {
        var lines: [String] = []
        lines.append("Device: \(name)")
        lines.append("Port: \(path)")
        lines.append("TTY: \(ttyPath)")
        if let vidPid {
            lines.append("USB: \(vidPid)" + (vendorName.map { " (\($0)" + (productName.map { " / \($0)" } ?? "") + ")" } ?? ""))
        }
        if let usbSerial { lines.append("USB serial: \(usbSerial)") }
        if let usbSpeed { lines.append("USB speed: \(usbSpeed.title)") }
        if let driver { lines.append("Driver: \(driver)") }
        if let locationText { lines.append("USB location: \(locationText)") }
        if !facts.isEmpty {
            lines.append("More device info:")
            for fact in facts {
                lines.append("  \(fact.label): \(fact.value)")
            }
        }
        return lines.joined(separator: "\n")
    }
}
