// DeviceCatalog.swift
//
// Human readable identity for a serial port. The catalog maps USB vendor and
// product IDs (and a few product strings) to a device name, a short summary
// and firmware development tips.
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
    let notes: [String]
}

enum DeviceCatalog {

    /// One catalog entry. `notes` are shown in the expanded device card.
    private struct Entry {
        let name: String
        let summary: String
        let category: DeviceCategory
        let notes: [String]
    }

    /// Known USB IDs, keyed by `VVVV:PPPP` (upper case hex).
    private static let entries: [String: Entry] = [
        // MARK: Espressif built-in USB
        "303A:1001": Entry(
            name: "Espressif USB Serial/JTAG",
            summary: "Built-in USB Serial/JTAG controller on ESP32-C3, C6, H2, S3 and newer chips.",
            category: .espressif,
            notes: [
                "No USB-UART bridge is involved: this port is the chip's own USB Serial/JTAG block.",
                "Flash and monitor with: idf.py -p <port> flash monitor",
                "It also works as a JTAG debug target (OpenOCD / VS Code ESP-IDF extension).",
                "Use the Monitor window's DTR and RTS switches if a manual reset or download-mode entry is needed."
            ]
        ),
        "303A:0002": Entry(
            name: "Espressif USB CDC (TinyUSB)",
            summary: "Software USB CDC port from the ESP32-S2/S3 USB-OTG controller.",
            category: .espressif,
            notes: [
                "This port comes from the TinyUSB stack in your firmware, so it only exists while that firmware runs.",
                "It is absent in ROM download mode. Hold BOOT and tap RESET to recover a board that stops offering it.",
                "The first line after reset is often delayed while USB enumerates; reopen the monitor if output is missing."
            ]
        ),
        "303A:1002": Entry(
            name: "Espressif USB device",
            summary: "Espressif device with a built-in USB controller (PID 1002).",
            category: .espressif,
            notes: ["Vendor ID 303A belongs to Espressif Systems."]
        ),

        // MARK: Espressif vendor fallback IDs used by USB-OTG / other chips
        "303A:4001": Entry(
            name: "Espressif USB device",
            summary: "Espressif device with a built-in USB controller (PID 4001).",
            category: .espressif,
            notes: ["Vendor ID 303A belongs to Espressif Systems."]
        ),

        // MARK: Silicon Labs CP210x USB-UART bridges
        "10C4:EA60": Entry(
            name: "Silicon Labs CP210x USB-UART",
            summary: "CP2102 / CP2102N / CP2104 bridge. Common on ESP32 DevKit, NodeMCU and many dev boards.",
            category: .siliconLabs,
            notes: [
                "The bridge does not report which board it is soldered to; check the PCB label or the USB product string.",
                "DTR and RTS normally drive EN and GPIO0 on ESP32 boards, which gives automatic reset and download mode.",
                "On macOS the driver is built in (AppleUSBSerial); no kext install is needed."
            ]
        ),
        "10C4:EA70": Entry(
            name: "Silicon Labs CP2105 USB-UART",
            summary: "CP2105 dual-channel bridge. Two serial ports appear from one USB device.",
            category: .siliconLabs,
            notes: ["The standard and enhanced channels show up as separate serial ports."]
        ),
        "10C4:EA71": Entry(
            name: "Silicon Labs CP2108 USB-UART",
            summary: "CP2108 quad-channel bridge. Up to four serial ports appear from one USB device.",
            category: .siliconLabs,
            notes: ["Each channel is a separate serial port with its own port path."]
        ),
        "10C4:F001": Entry(
            name: "Silicon Labs CP210x device",
            summary: "Silicon Labs USB device (PID F001).",
            category: .siliconLabs,
            notes: ["Vendor ID 10C4 belongs to Silicon Labs."]
        ),

        // MARK: WCH CH34x / CH910x USB-UART bridges
        "1A86:7523": Entry(
            name: "WCH CH340 USB-UART",
            summary: "CH340G / CH340C / CH340N bridge. Very common on ESP32, ESP8266 and clone boards.",
            category: .wch,
            notes: [
                "The bridge does not report which board it is soldered to; check the PCB label or the USB product string.",
                "Some CH340 clones ignore the highest baud rates. 921600 and below is the safe range.",
                "The macOS driver is built in (AppleUSBCHCOM); no kext install is needed.",
                "DTR and RTS usually drive EN and GPIO0 on ESP32 boards, which gives automatic reset and download mode."
            ]
        ),
        "1A86:5523": Entry(
            name: "WCH CH341 USB-UART",
            summary: "CH341 bridge in UART mode.",
            category: .wch,
            notes: ["CH341 can also appear as a parallel port or I2C/SPI bridge on other hardware."]
        ),
        "1A86:55D3": Entry(
            name: "WCH CH343 USB-UART",
            summary: "CH343 high-speed USB-UART bridge.",
            category: .wch,
            notes: ["CH343 supports high baud rates (up to 6 Mbaud) and separates the UART from the USB pins."]
        ),
        "1A86:55D4": Entry(
            name: "WCH CH9102 USB-UART",
            summary: "CH9102F bridge. Drop-in replacement for CH340 with higher baud rates.",
            category: .wch,
            notes: ["The port path name is usually usbserial-XXXX or wchusbserialXXXX."]
        ),
        "1A86:55D2": Entry(
            name: "WCH CH342 USB-UART",
            summary: "CH342 dual-channel USB-UART bridge.",
            category: .wch,
            notes: ["Two UART channels appear as two serial ports."]
        ),

        // MARK: FTDI USB-UART bridges
        "0403:6001": Entry(
            name: "FTDI FT232R USB-UART",
            summary: "FT232R bridge, common on older Arduino clones, cables and debug adapters.",
            category: .ftdi,
            notes: [
                "The macOS FTDI driver is built in; no VCP kext install is needed.",
                "Genuine FTDI chips report a unique USB serial number; clones often leave it blank or reused.",
                "DTR and RTS drive the handshake pins and are often wired to reset and boot on dev boards."
            ]
        ),
        "0403:6010": Entry(
            name: "FTDI FT2232 USB-UART",
            summary: "FT2232C/D/H dual-channel bridge. Often used for JTAG, SWD or two UARTs.",
            category: .ftdi,
            notes: ["Each channel can appear as its own serial port; one channel may be used for JTAG instead."]
        ),
        "0403:6011": Entry(
            name: "FTDI FT4232 USB-UART",
            summary: "FT4232H quad-channel bridge.",
            category: .ftdi,
            notes: ["Up to four channels; the first two can be multipurpose and may not show as serial ports."]
        ),
        "0403:6014": Entry(
            name: "FTDI FT232H USB-UART",
            summary: "FT232H single high-speed multipurpose bridge.",
            category: .ftdi,
            notes: ["Can be used as UART, FIFO, I2C, SPI or JTAG depending on the wiring."]
        ),
        "0403:6015": Entry(
            name: "FTDI FT230X USB-UART",
            summary: "FT230X / FT231X small USB-UART bridge.",
            category: .ftdi,
            notes: ["Common on small adapter boards and some microcontroller dev kits."]
        ),

        // MARK: Prolific
        "067B:2303": Entry(
            name: "Prolific PL2303 USB-UART",
            summary: "PL2303 bridge, found on older USB-serial cables and adapters.",
            category: .prolific,
            notes: [
                "Very old PL2303 chips (H/HX) can reject the newer macOS driver; a newer PL2303GC/SA is more reliable.",
                "Useful for firmware logs and AT-command modems; not usually wired for ESP auto-reset."
            ]
        ),

        // MARK: Raspberry Pi RP2040 / RP2350
        "2E8A:000A": Entry(
            name: "Raspberry Pi Pico USB CDC",
            summary: "USB CDC port of an RP2040 / RP2350 board (Pico, Pico 2 and derivatives).",
            category: .raspberryPi,
            notes: [
                "This port exists only while firmware runs USB CDC; it is not the ROM bootloader.",
                "For BOOTSEL mode, hold the BOOTSEL button while plugging in, then look for the RPI-RP2 drive.",
                "Flashing tools: picotool, probe-rs, or copy a .uf2 file onto the RPI-RP2 drive."
            ]
        ),
        "2E8A:0003": Entry(
            name: "Raspberry Pi RP2040 BOOTSEL",
            summary: "RP2040 ROM bootloader in mass-storage mode (normally no serial port).",
            category: .raspberryPi,
            notes: ["Copy a .uf2 file onto the RPI-RP2 drive to flash the board."]
        ),
        "2E8A:0005": Entry(
            name: "Raspberry Pi Pico (USB CDC)",
            summary: "USB CDC port of an RP2040 board.",
            category: .raspberryPi,
            notes: ["Flashing tools: picotool, probe-rs, or the BOOTSEL drive."]
        ),

        // MARK: Arduino
        "2341:0043": Entry(
            name: "Arduino Uno (USB-serial)",
            summary: "Arduino Uno with the ATmega16U2 USB-serial converter.",
            category: .arduino,
            notes: [
                "Upload with arduino-cli or the Arduino IDE at 115200 baud.",
                "DTR is wired to reset, so opening the port at 115200 baud restarts the sketch."
            ]
        ),
        "2341:0042": Entry(
            name: "Arduino Mega 2560 (USB-serial)",
            summary: "Arduino Mega 2560 with the ATmega16U2 USB-serial converter.",
            category: .arduino,
            notes: [
                "Upload with arduino-cli or the Arduino IDE at 115200 baud.",
                "DTR is wired to reset, so opening the port restarts the sketch."
            ]
        ),
        "2341:8036": Entry(
            name: "Arduino Leonardo (USB CDC)",
            summary: "Arduino Leonardo with native USB CDC.",
            category: .arduino,
            notes: ["The 1200-baud touch on the port restarts the bootloader for a new upload."]
        ),
        "2341:003D": Entry(
            name: "Arduino Due (programming port)",
            summary: "Arduino Due native USB programming port.",
            category: .arduino,
            notes: ["The Due has two USB ports: the programming port (this one) and the native port."]
        ),

        // MARK: micro:bit
        "0D28:0204": Entry(
            name: "BBC micro:bit (DAPLink)",
            summary: "micro:bit DAPLink interface: USB drive, serial port and CMSIS-DAP debugger.",
            category: .microbit,
            notes: [
                "The serial port is the micro:bit's DAPLink virtual UART. Firmware must use it to print there.",
                "Copy a .hex file onto the MICROBIT drive to flash the board."
            ]
        ),

        // MARK: STM32
        "0483:5740": Entry(
            name: "STM32 Virtual COM Port",
            summary: "USB CDC virtual serial port from a standalone STM32 device or STM32 board.",
            category: .stm32,
            notes: [
                "The port only appears while firmware enables the USB CDC class.",
                "Flashing usually goes through ST-LINK (SWD) or the chip's ROM DFU bootloader, not this port.",
                "To enter ROM DFU mode: hold BOOT0, tap NRST, then release BOOT0."
            ]
        ),
        "0483:374B": Entry(
            name: "ST-LINK/V2.1 debugger",
            summary: "STMicroelectronics ST-LINK debug probe (serial port is its VCP).",
            category: .stm32,
            notes: ["The VCP is a UART bridge to the target's USART; SWD is on the same probe."]
        ),

        // MARK: Teensy
        "16C0:0483": Entry(
            name: "Teensy USB serial",
            summary: "PJRC Teensy native USB serial port.",
            category: .teensy,
            notes: [
                "Opening the port can reset a Teensy that waits for serial; that is normal for Teensyduino sketches.",
                "Teensy uses its own loader (Teensy Loader or teensy-cli), not a UART bootloader."
            ]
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
                return DeviceIdentity(name: entry.name, summary: entry.summary, category: entry.category, notes: entry.notes)
            }
            // 2. Known vendor, unknown product.
            if let fallback = vendorFallback[vid] {
                let product = usb.productName?.trimmingCharacters(in: .whitespacesAndNewlines)
                let displayProduct = (product?.isEmpty == false) ? product! : String(format: "PID %04X", pid)
                return DeviceIdentity(
                    name: "\(fallback.vendor) \(displayProduct)",
                    summary: "\(fallback.vendor) USB device (not in the device catalog yet).",
                    category: fallback.category,
                    notes: [
                        "Copy the device report and open an issue to add this USB ID to the catalog.",
                        "Use the port path with your build or flashing tool."
                    ]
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
            return DeviceIdentity(
                name: name,
                summary: summary,
                category: .usbUart,
                notes: [
                    "Copy the device report and open an issue to add this USB ID to the catalog.",
                    "Use the port path with your build or flashing tool."
                ]
            )
        }

        // 4. No USB parent: Bluetooth serial or a built-in port.
        if isBluetooth {
            let name = (bluetoothName?.isEmpty == false) ? bluetoothName! : "Bluetooth serial port"
            return DeviceIdentity(
                name: name,
                summary: "Serial port provided by a Bluetooth device. Not a USB-serial bridge.",
                category: .bluetooth,
                notes: [
                    "Bluetooth serial ports do not appear in USB info and have no USB vendor or product ID.",
                    "The port appears only while the Bluetooth serial connection exists."
                ]
            )
        }

        return DeviceIdentity(
            name: node,
            summary: "Serial port with no USB parent device. This is a built-in or virtual port.",
            category: .systemPort,
            notes: ["Built-in and virtual ports usually belong to the Mac itself or to a pseudo-terminal."]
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
