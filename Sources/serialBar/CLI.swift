// CLI.swift
//
// Command line flags handled before the SwiftUI app starts:
//   serialBar --list    plain text list of ports and hardware facts
//   serialBar --json    the same facts as JSON (one object per port)
//   serialBar --version print the version
//   serialBar --help    print usage
//
// The window app starts with no arguments, or when macOS launches it as an app.

import Foundation

enum CLI {
    /// App version shown by `--version` and the About area.
    static let version = "1.0"

    /// Check the command line. Returns true when the arguments were handled
    /// and the process should exit right away.
    static func runIfRequested() -> Bool {
        let arguments = Array(CommandLine.arguments.dropFirst())
        guard let first = arguments.first else { return false }

        switch first {
        case "--help", "-h":
            print(helpText)
            return true
        case "--version", "-v":
            print("serialBar \(version)")
            return true
        case "--list":
            printList(asJSON: false)
            return true
        case "--json":
            printList(asJSON: true)
            return true
        default:
            if first.hasPrefix("-") {
                FileHandle.standardError.write(Data("Unknown option: \(first)\nRun serialBar --help for usage.\n".utf8))
                exit(2)
            }
            return false
        }
    }

    // MARK: - Output

    private static func printList(asJSON: Bool) {
        let devices = SerialDiscovery.allDevices()

        if asJSON {
            let encoder = JSONEncoder()
            encoder.outputFormatting = [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
            if let data = try? encoder.encode(devices), let text = String(data: data, encoding: .utf8) {
                print(text)
            } else {
                FileHandle.standardError.write(Data("Could not encode the device list as JSON.\n".utf8))
                exit(1)
            }
            return
        }

        if devices.isEmpty {
            print("No serial devices found.")
            return
        }

        for device in devices {
            print(describe(device))
            print("")
        }
    }

    /// Multi-line plain text block for one device.
    private static func describe(_ device: SerialDevice) -> String {
        var tags: [String] = []
        if device.isSystem { tags.append("system") }
        if device.isVirtual { tags.append("virtual") }
        if device.isBluetooth { tags.append("bluetooth") }
        let tagText = tags.isEmpty ? "" : " [" + tags.joined(separator: ", ") + "]"

        var lines: [String] = []
        lines.append("\(device.path)\(tagText)")
        lines.append("  Name:    \(device.name)")
        lines.append("  What:    \(device.summary)")
        if let vidPid = device.vidPid {
            var usbLine = "  USB:     \(vidPid)"
            if let vendor = device.vendorName {
                usbLine += "  vendor: \(vendor)"
            }
            if let product = device.productName {
                usbLine += "  product: \(product)"
            }
            lines.append(usbLine)
        }
        lines.append("  TTY:     \(device.ttyPath)")
        if let serial = device.usbSerial {
            lines.append("  Serial:  \(serial)")
        }
        if let speed = device.usbSpeed, speed != .unknown {
            lines.append("  Speed:   \(speed.title)")
        }
        if let driver = device.driver {
            lines.append("  Driver:  \(driver)")
        }
        if let location = device.locationText {
            lines.append("  Where:   USB location \(location)")
        }
        if !device.facts.isEmpty {
            lines.append("  More info:")
            for fact in device.facts {
                lines.append("    \(fact.label): \(fact.value)")
            }
        }
        return lines.joined(separator: "\n")
    }

    private static let helpText = """
    serialBar \(version) - serial devices in your menu bar

    USAGE:
      serialBar                 Start the menu bar app
      serialBar --list          List all serial ports and their USB hardware
      serialBar --json          Print the same list as JSON
      serialBar --version       Print the version
      serialBar --help          Print this help text

    The --list and --json flags work from a terminal and in scripts. Ports marked
    [system], [virtual] or [bluetooth] are hidden in the app by default; turn
    them on in Settings.
    """
}
