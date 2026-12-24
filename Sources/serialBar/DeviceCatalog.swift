// DeviceCatalog.swift
//
// Human readable identity for a serial port. The catalog maps USB vendor and
// product IDs (and a few product strings) to a device name, a short summary
// and a device family.
//
// Rules of the catalog:
//   - Never claim more than the hardware reports. A CH340 or CP2102 bridge can
//     sit on dozens of different boards, so the summary names the bridge and
//     says that the board itself cannot be read from USB.
//   - When the ID is not known, show the USB vendor/product string as it comes
//     from the device and say that it is not in the catalog.
//   - Vendor IDs come from usb.ids and the chip vendors' public documentation.

import Foundation

/// What the catalog knows about a port.
struct DeviceIdentity {
    let name: String
    let summary: String
    let category: DeviceCategory
}

enum DeviceCatalog {

    /// One catalog entry.
    private struct Entry {
        let name: String
        let summary: String
        let category: DeviceCategory
    }

    /// Known USB IDs, keyed by `VVVV:PPPP` (upper case hex).
    private static let entries: [String: Entry] = [
        // MARK: Espressif built-in USB
        "303A:1001": Entry(
            name: "Espressif USB Serial/JTAG",
            summary: "Built-in USB Serial/JTAG controller on ESP32-C3, C6, H2, S3 and newer chips.",
            category: .espressif
        ),
        "303A:0002": Entry(
            name: "Espressif USB CDC (TinyUSB)",
            summary: "Software USB CDC port from the ESP32-S2/S3 USB-OTG controller.",
            category: .espressif
        ),
        "303A:1002": Entry(
            name: "Espressif USB device",
            summary: "Espressif device with a built-in USB controller (PID 1002).",
            category: .espressif
        ),

        // MARK: Espressif vendor fallback IDs used by USB-OTG / other chips
        "303A:4001": Entry(
            name: "Espressif USB device",
            summary: "Espressif device with a built-in USB controller (PID 4001).",
            category: .espressif
        ),

        // MARK: Silicon Labs CP210x USB-UART bridges
        "10C4:EA60": Entry(
            name: "Silicon Labs CP210x USB-UART",
            summary: "CP2102 / CP2102N / CP2104 bridge. Common on ESP32 DevKit, NodeMCU and many dev boards.",
            category: .siliconLabs
        ),
        "10C4:EA70": Entry(
            name: "Silicon Labs CP2105 USB-UART",
            summary: "CP2105 dual-channel bridge. Two serial ports appear from one USB device.",
            category: .siliconLabs
        ),
        "10C4:EA71": Entry(
            name: "Silicon Labs CP2108 USB-UART",
            summary: "CP2108 quad-channel bridge. Up to four serial ports appear from one USB device.",
            category: .siliconLabs
        ),
        "10C4:F001": Entry(
            name: "Silicon Labs CP210x device",
            summary: "Silicon Labs USB device (PID F001).",
            category: .siliconLabs
        ),

        // MARK: WCH CH34x / CH910x USB-UART bridges
        "1A86:7523": Entry(
            name: "WCH CH340 USB-UART",
            summary: "CH340G / CH340C / CH340N bridge. Very common on ESP32, ESP8266 and clone boards.",
            category: .wch
        ),
        "1A86:5523": Entry(
            name: "WCH CH341 USB-UART",
            summary: "CH341 bridge in UART mode.",
            category: .wch
        ),
        "1A86:55D3": Entry(
            name: "WCH CH343 USB-UART",
            summary: "CH343 high-speed USB-UART bridge.",
            category: .wch
        ),
        "1A86:55D4": Entry(
            name: "WCH CH9102 USB-UART",
            summary: "CH9102F bridge. Drop-in replacement for CH340 with higher baud rates.",
            category: .wch
        ),
        "1A86:55D2": Entry(
            name: "WCH CH342 USB-UART",
            summary: "CH342 dual-channel USB-UART bridge.",
            category: .wch
        ),

        // MARK: FTDI USB-UART bridges
        "0403:6001": Entry(
            name: "FTDI FT232R USB-UART",
            summary: "FT232R bridge, common on older Arduino clones, cables and debug adapters.",
            category: .ftdi
        ),
        "0403:6010": Entry(
            name: "FTDI FT2232 USB-UART",
            summary: "FT2232C/D/H dual-channel bridge. Often used for JTAG, SWD or two UARTs.",
            category: .ftdi
        ),
        "0403:6011": Entry(
            name: "FTDI FT4232 USB-UART",
            summary: "FT4232H quad-channel bridge.",
            category: .ftdi
        ),
        "0403:6014": Entry(
            name: "FTDI FT232H USB-UART",
            summary: "FT232H single high-speed multipurpose bridge.",
            category: .ftdi
        ),
        "0403:6015": Entry(
            name: "FTDI FT230X USB-UART",
            summary: "FT230X / FT231X small USB-UART bridge.",
            category: .ftdi
        ),

        // MARK: Prolific
        "067B:2303": Entry(
            name: "Prolific PL2303 USB-UART",
            summary: "PL2303 bridge, found on older USB-serial cables and adapters.",
            category: .prolific
        ),

        // MARK: Raspberry Pi RP2040 / RP2350
        "2E8A:000A": Entry(
            name: "Raspberry Pi Pico USB CDC",
            summary: "USB CDC port of an RP2040 / RP2350 board (Pico, Pico 2 and derivatives).",
            category: .raspberryPi
        ),
        "2E8A:0003": Entry(
            name: "Raspberry Pi RP2040 BOOTSEL",
            summary: "RP2040 ROM bootloader in mass-storage mode (normally no serial port).",
            category: .raspberryPi
        ),
        "2E8A:0005": Entry(
            name: "Raspberry Pi Pico (USB CDC)",
            summary: "USB CDC port of an RP2040 board.",
            category: .raspberryPi
        ),

        // MARK: Arduino
        "2341:0043": Entry(
            name: "Arduino Uno (USB-serial)",
            summary: "Arduino Uno with the ATmega16U2 USB-serial converter.",
            category: .arduino
        ),
        "2341:0042": Entry(
            name: "Arduino Mega 2560 (USB-serial)",
            summary: "Arduino Mega 2560 with the ATmega16U2 USB-serial converter.",
            category: .arduino
        ),
        "2341:8036": Entry(
            name: "Arduino Leonardo (USB CDC)",
            summary: "Arduino Leonardo with native USB CDC.",
            category: .arduino
        ),
        "2341:003D": Entry(
            name: "Arduino Due (programming port)",
            summary: "Arduino Due native USB programming port.",
            category: .arduino
        ),

        // MARK: micro:bit
        "0D28:0204": Entry(
            name: "BBC micro:bit (DAPLink)",
            summary: "micro:bit DAPLink interface: USB drive, serial port and CMSIS-DAP debugger.",
            category: .microbit
        ),

        // MARK: STM32
        "0483:5740": Entry(
            name: "STM32 Virtual COM Port",
            summary: "USB CDC virtual serial port from a standalone STM32 device or STM32 board.",
            category: .stm32
        ),
        "0483:374B": Entry(
            name: "ST-LINK/V2.1 debugger",
            summary: "STMicroelectronics ST-LINK debug probe (serial port is its VCP).",
            category: .stm32
        ),

        // MARK: Teensy
        "16C0:0483": Entry(
            name: "Teensy USB serial",
            summary: "PJRC Teensy native USB serial port.",
            category: .teensy
        )
    ]

    /// Fallback names for vendors that are common but have no specific entry.
    private static let vendorFallback: [Int: (vendor: String, category: DeviceCategory)] = [
        0x303A: ("Espressif", .espressif),
        0x2341: ("Arduino", .arduino),
        0x2E8A: ("Raspberry Pi", .raspberryPi),
        0x0483: ("STMicroelectronics", .stm32),
        0x0D28: ("micro:bit", .microbit),
        0x16C0: ("PJRC / Teensy", .teensy),
        0x10C4: ("Silicon Labs", .siliconLabs),
        0x1A86: ("WCH", .wch),
        0x0403: ("FTDI", .ftdi),
        0x067B: ("Prolific", .prolific)
    ]

    /// Identify a device from the facts read by `SerialDiscovery`.
    static func identify(usb: USBInfoSnapshot?, node: String, isBluetooth: Bool, bluetoothName: String?) -> DeviceIdentity {
        // 1. Known USB ID.
        if let usb, let vid = usb.vendorID, let pid = usb.productID {
            let key = String(format: "%04X:%04X", vid, pid)
            if let entry = entries[key] {
                return DeviceIdentity(name: entry.name, summary: entry.summary, category: entry.category)
            }
            // 2. Known vendor, unknown product.
            if let fallback = vendorFallback[vid] {
                let product = usb.productName?.trimmingCharacters(in: .whitespacesAndNewlines)
                let displayProduct = (product?.isEmpty == false) ? product! : String(format: "PID %04X", pid)
                return DeviceIdentity(
                    name: "\(fallback.vendor) \(displayProduct)",
                    summary: "\(fallback.vendor) USB device (not in the device catalog yet).",
                    category: fallback.category
                )
            }
            // 3. Unknown vendor with a USB product string.
            let product = usb.productName?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            let vendor = usb.vendorName?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            let name = !product.isEmpty ? product.replacingOccurrences(of: "_", with: " ") : String(format: "USB serial device %04X:%04X", vid, pid)
            let summary: String
            if !vendor.isEmpty {
                summary = "\(vendor) USB device (not in the device catalog yet)."
            } else {
                summary = "USB-serial device (not in the device catalog yet)."
            }
            return DeviceIdentity(name: name, summary: summary, category: .usbUart)
        }

        // 4. No USB parent: Bluetooth serial or a built-in port.
        if isBluetooth {
            let name = (bluetoothName?.isEmpty == false) ? bluetoothName! : "Bluetooth serial port"
            return DeviceIdentity(
                name: name,
                summary: "Serial port provided by a Bluetooth device. Not a USB-serial bridge.",
                category: .bluetooth
            )
        }

        return DeviceIdentity(
            name: node,
            summary: "Serial port with no USB parent device. This is a built-in or virtual port.",
            category: .systemPort
        )
    }
}

/// The USB facts the catalog needs. `SerialDiscovery` fills this in from IOKit.
struct USBInfoSnapshot {
    let vendorID: Int?
    let productID: Int?
    let vendorName: String?
    let productName: String?
    let serial: String?
    let speed: USBSpeed?
    let bcdDevice: Int?
    let locationID: Int?
}
