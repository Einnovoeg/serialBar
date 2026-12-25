// Bootloader.swift
//
// 1200-baud touch and reboot-to-bootloader support.
//
// Some boards reboot into their bootloader when the host opens their serial
// port at 1200 baud, drops DTR and closes the port again. This is the
// "1200-baud touch" that Arduino, RP2040 and nRF52 tooling uses. ESP32 chips
// with the built-in USB Serial/JTAG controller use a DTR/RTS pulse train
// instead (the sequence esptool calls "usb-reset"). Boards behind a USB-UART
// bridge (CH340, CP210x, FTDI, ...) cannot be identified, so serialBar does
// not guess a bootloader entry for them.
//
// README.md ("Bootloader entry") lists which boards use which method.

import Foundation
import Darwin

/// Host-side method that puts a board into its bootloader.
enum BootloaderMethod: String {
    /// 1200-baud touch: open at 1200 baud 8N1, drop DTR, close, wait.
    case touch1200
    /// esptool USB-JTAG reset for chips with built-in USB Serial/JTAG.
    case espUSBJTAGReset

    /// Drive one modem control line on an open descriptor (`on` = asserted).
    private func setLine(_ fd: Int32, _ bit: Int32, on: Bool) {
        var value = bit
        _ = ioctl(fd, on ? UInt(TIOCMBIS) : UInt(TIOCMBIC), &value)
    }

    /// Run the method on an open descriptor. The 1200-baud touch is not here:
    /// it works by changing the baud rate and closing the port.
    func apply(to fd: Int32) {
        guard self == .espUSBJTAGReset else { return }
        // Same order and 100 ms steps as esptool's USBJTAGSerialReset:
        // idle, DTR asserted (IO0), RTS asserted (reset), then both lines
        // released so the chip leaves reset in download mode.
        setLine(fd, TIOCM_DTR, on: false)
        setLine(fd, TIOCM_RTS, on: false)
        usleep(100_000)
        setLine(fd, TIOCM_DTR, on: true)
        usleep(100_000)
        setLine(fd, TIOCM_RTS, on: true)
        setLine(fd, TIOCM_DTR, on: false)
        // esptool writes RTS again so Windows forwards the DTR change. It is
        // harmless on macOS and keeps the sequence identical.
        setLine(fd, TIOCM_RTS, on: true)
        usleep(100_000)
        setLine(fd, TIOCM_DTR, on: false)
        setLine(fd, TIOCM_RTS, on: false)
    }
}

extension SerialDevice {
    /// Bootloader entry method for this device, or nil when serialBar cannot
    /// tell how to reach the bootloader. USB-UART bridges, Bluetooth and
    /// virtual ports return nil, and so do families that use another
    /// mechanism (Teensy uses 134 baud, STM32 needs BOOT0, micro:bit uses
    /// drag-and-drop).
    var bootloaderMethod: BootloaderMethod? {
        guard let vidPid, !isBluetooth, !isVirtual else { return nil }
        switch vidPid {
        case "303A:1001":
            // Built-in USB Serial/JTAG (ESP32-C3, C6, H2, S3 and newer).
            return .espUSBJTAGReset
        case "303A:0002":
            // ESP32 USB-OTG CDC (TinyUSB), for example arduino-esp32 CDC mode.
            return .touch1200
        case "2341:8036", "2E8A:000A", "2E8A:0005":
            // Arduino Leonardo (Caterina) and Raspberry Pi Pico USB CDC.
            return .touch1200
        case "16C0:0483":   // Teensy: 134 baud or the Program button.
            return nil
        case "0483:5740":   // STM32 VCP: BOOT0 pin or ST-Link.
            return nil
        case "0D28:0204":   // micro:bit DAPLink: drag-and-drop or BREAK reset.
            return nil
        case "2341:003D":   // Arduino Due: erase/reset in its bootloader.
            return nil
        default:
            break
        }
        // Do not guess for other Espressif product IDs.
        if vidPid.hasPrefix("303A:") { return nil }
        // Other native USB CDC devices use the Apple CDC ACM driver. Most
        // boards that appear this way (SAMD21/SAMD51 Arduino and Adafruit
        // boards, nRF52840 boards, RP2040 boards) use the 1200-baud touch.
        // USB-UART bridges (CH340, CP210x, FTDI, ...) have their own drivers
        // and are not matched here.
        if driver == "AppleUSBACMData" { return .touch1200 }
        return nil
    }

    /// True when the board belongs to a family that uses the 1200-baud touch.
    var supportsTouch1200: Bool { bootloaderMethod == .touch1200 }
}

/// Actions that reboot a board into its bootloader.
enum BootloaderControl {

    /// Run the best known bootloader entry for this device. Returns nil on
    /// success or an error message for the UI.
    static func rebootToBootloader(device: SerialDevice) -> String? {
        guard let method = device.bootloaderMethod else {
            return "serialBar does not know the bootloader entry for this device. With a USB-UART bridge, choose a reset sequence in Settings and use Reset."
        }
        return rebootToBootloader(path: device.path, method: method)
    }

    /// Run one bootloader method on a port path. Returns nil on success or an
    /// error message.
    static func rebootToBootloader(path: String, method: BootloaderMethod) -> String? {
        switch method {
        case .touch1200:
            return touch1200(path: path)
        case .espUSBJTAGReset:
            // Use the open monitor port when there is one, so the port stays
            // open and the DTR/RTS switches follow the final line states.
            if let open = SerialPort.active[path] {
                AppLog.bootloader.notice("rebooting to bootloader: method=usb-jtag (open monitor port)")
                return open.applyBootloaderReset()
            }
            AppLog.bootloader.notice("rebooting to bootloader: method=usb-jtag")
            let descriptor = Darwin.open(path, O_RDWR | O_NOCTTY | O_NONBLOCK)
            if descriptor < 0 {
                let code = errno
                AppLog.bootloader.notice("bootloader reset failed: cannot open port, errno=\(code)")
                return SerialPortError.describe(path: path, code: code)
            }
            defer { Darwin.close(descriptor) }
            method.apply(to: descriptor)
            AppLog.bootloader.notice("USB-JTAG bootloader reset sent")
            return nil
        }
    }

    /// 1200-baud touch on a port: open at 1200 baud 8N1, drop DTR, close, and
    /// wait 500 ms so the board can leave firmware.
    static func touch1200(path: String) -> String? {
        AppLog.bootloader.notice("rebooting to bootloader: method=1200-baud-touch")
        if let open = SerialPort.active[path] {
            return open.touch1200()
        }
        let descriptor = Darwin.open(path, O_RDWR | O_NOCTTY | O_NONBLOCK)
        if descriptor < 0 {
            let code = errno
            AppLog.bootloader.notice("1200-baud touch failed: cannot open port, errno=\(code)")
            return SerialPortError.describe(path: path, code: code)
        }
        if let error = SerialPort.configureRaw(fd: descriptor, baud: 1200) {
            Darwin.close(descriptor)
            AppLog.bootloader.notice("1200-baud touch failed: cannot set port settings")
            return error
        }
        // Drop DTR after the port is at 1200 baud, hold briefly so the device
        // sees the state, then close. The wait after close lets the watchdog
        // reset (about 120-250 ms) finish before anything reopens the port.
        var bit = TIOCM_DTR
        _ = ioctl(descriptor, UInt(TIOCMBIC), &bit)
        usleep(100_000)
        Darwin.close(descriptor)
        usleep(500_000)
        AppLog.bootloader.notice("1200-baud touch sent: port closed and board reset requested")
        return nil
    }
}
