// SerialPort.swift
//
// Owns one open serial port for the built-in Serial Monitor. It sets raw mode
// (8N1, no flow control, no echo), reads bytes with a DispatchSource, keeps the
// text in `output`, and sends bytes back to the device.
//
// Two small helpers live here too:
//   - SerialControl.pulseRTS: toggles RTS for a reset pulse.
//   - TerminalLauncher: opens Terminal with `screen <port> <baud>`.

import Foundation
import Darwin
import AppKit

/// Open one serial device, read and send data, and control DTR/RTS.
final class SerialPort: ObservableObject {

    /// True while the device file is open.
    @Published private(set) var isOpen = false
    /// Text received from the device (capped so memory stays bounded).
    @Published private(set) var output = ""
    /// Number of bytes received since the port was opened or cleared.
    @Published private(set) var bytesReceived = 0
    /// Last error message, shown in the Monitor window.
    @Published var lastError: String?
    /// Add a time stamp at the start of each new received line.
    @Published var timestamps = false
    /// DTR handshake line state. Many boards wire DTR to reset.
    @Published var dtr = true {
        didSet { if dtr != oldValue { applyModemLines() } }
    }
    /// RTS handshake line state. Many boards wire RTS to EN / reset.
    @Published var rts = true {
        didSet { if rts != oldValue { applyModemLines() } }
    }

    /// Open monitor ports, keyed by device path. The Reset action uses the
    /// already open port instead of opening a second file handle, which would
    /// fail with "Resource busy" while the monitor is open.
    static var active: [String: SerialPort] = [:]

    private var fd: Int32 = -1
    private var currentPath: String?
    private var readSource: DispatchSourceRead?
    private let readQueue = DispatchQueue(label: "io.github.einnovoeg.serialbar.read")
    private let maxOutput = 400_000
    private var atLineStart = true

    /// Time stamp format for received lines.
    private static let stampFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.dateFormat = "HH:mm:ss.SSS"
        return formatter
    }()

    // MARK: - Open and close

    /// Open the port at the given baud rate. Errors go to `lastError`.
    func open(path: String, baud: Int) {
        close()
        lastError = nil

        let descriptor = Darwin.open(path, O_RDWR | O_NOCTTY | O_NONBLOCK)
        if descriptor < 0 {
            lastError = SerialPortError.describe(path: path, code: errno)
            return
        }

        // Ask for exclusive access so other programs do not fight for bytes.
        _ = ioctl(descriptor, UInt(TIOCEXCL))

        var options = termios()
        if tcgetattr(descriptor, &options) != 0 {
            let code = errno
            Darwin.close(descriptor)
            lastError = "Cannot read port settings: \(String(cString: strerror(code)))."
            return
        }

        // Raw mode: 8 data bits, no parity, 1 stop bit, no flow control.
        cfmakeraw(&options)
        options.c_cflag |= tcflag_t(CLOCAL | CREAD)
        options.c_cflag &= ~tcflag_t(CSTOPB | PARENB | CRTSCTS)
        options.c_cflag &= ~tcflag_t(CSIZE)
        options.c_cflag |= tcflag_t(CS8)
        options.c_iflag &= ~tcflag_t(IXON | IXOFF | IXANY | INLCR | ICRNL | IGNCR | ISTRIP)
        options.c_oflag &= ~tcflag_t(OPOST)
        options.c_lflag &= ~tcflag_t(ECHO | ECHONL | ICANON | ISIG | IEXTEN)

        // Non-blocking read: return at once when no bytes are waiting.
        withUnsafeMutablePointer(to: &options.c_cc) { pointer in
            pointer.withMemoryRebound(to: cc_t.self, capacity: Int(NCCS)) { controlCharacters in
                controlCharacters[Int(VMIN)] = 0
                controlCharacters[Int(VTIME)] = 0
            }
        }

        guard cfsetspeed(&options, speed_t(baud)) == 0 else {
            let code = errno
            Darwin.close(descriptor)
            lastError = "Cannot set \(baud) baud: \(String(cString: strerror(code)))."
            return
        }
        guard tcsetattr(descriptor, TCSANOW, &options) == 0 else {
            let code = errno
            Darwin.close(descriptor)
            lastError = "Cannot apply port settings: \(String(cString: strerror(code)))."
            return
        }
        tcflush(descriptor, TCIOFLUSH)

        fd = descriptor
        currentPath = path
        SerialPort.active[path] = self
        isOpen = true
        atLineStart = output.isEmpty || output.hasSuffix("\n")
        applyModemLines()

        let source = DispatchSource.makeReadSource(fileDescriptor: descriptor, queue: readQueue)
        source.setEventHandler { [weak self] in
            self?.readAvailable()
        }
        // Closing the descriptor in the cancel handler avoids closing it while
        // the read queue is still using it.
        source.setCancelHandler {
            Darwin.close(descriptor)
        }
        readSource = source
        source.resume()
    }

    /// Close the port and stop reading.
    func close() {
        if let source = readSource {
            readSource = nil
            source.cancel()
        }
        fd = -1
        isOpen = false
        if let path = currentPath {
            if SerialPort.active[path] === self {
                SerialPort.active[path] = nil
            }
            currentPath = nil
        }
    }

    /// Pulse the RTS line on the open port: low for 120 ms, then high again.
    /// DTR is asserted first so ESP32 boards boot their firmware, not their
    /// download mode. Returns nil on success or an error message on failure.
    func pulseRTS() -> String? {
        guard fd >= 0 else { return "The port is not open." }
        setLine(TIOCM_DTR, on: true)
        if !dtr { dtr = true }
        setLine(TIOCM_RTS, on: false)
        usleep(120_000)
        setLine(TIOCM_RTS, on: true)
        // Keep the RTS switch in the window in sync with the line state.
        if !rts { rts = true }
        return nil
    }

    // MARK: - Reading

    /// Called on the read queue when bytes are ready.
    private func readAvailable() {
        guard fd >= 0 else { return }
        var buffer = [UInt8](repeating: 0, count: 4096)
        while true {
            let count = buffer.withUnsafeMutableBytes { raw -> Int in
                guard let base = raw.baseAddress else { return 0 }
                return Darwin.read(fd, base, raw.count)
            }
            if count > 0 {
                let data = Data(buffer[0..<count])
                let text = String(decoding: data, as: UTF8.self)
                DispatchQueue.main.async { [weak self] in
                    self?.receive(text)
                }
            } else if count == 0 {
                break
            } else {
                let code = errno
                if code == EAGAIN || code == EWOULDBLOCK || code == EINTR {
                    break
                }
                DispatchQueue.main.async { [weak self] in
                    self?.handleDisconnect(code: code)
                }
                break
            }
        }
    }

    /// Append received text on the main thread.
    private func receive(_ text: String) {
        guard !text.isEmpty else { return }
        var processed = text
        if timestamps && atLineStart {
            processed = "[\(Self.stampFormatter.string(from: Date()))] " + processed
        }
        atLineStart = text.hasSuffix("\n")
        bytesReceived += text.utf8.count
        output += processed
        trimOutput()
    }

    /// Keep only the newest part of a very long log.
    private func trimOutput() {
        guard output.count > maxOutput else { return }
        let cutIndex = output.index(output.startIndex, offsetBy: output.count - 300_000)
        if let newline = output[cutIndex...].firstIndex(of: "\n") {
            output = String(output[output.index(after: newline)...])
        } else {
            output = String(output[cutIndex...])
        }
    }

    /// The device file disappeared or stopped working.
    private func handleDisconnect(code: Int32) {
        let reason = String(cString: strerror(code))
        output += "\n[serialBar] Connection lost: \(reason)\n"
        lastError = "Connection lost: \(reason). The device may have been unplugged or reset."
        close()
    }

    // MARK: - Sending

    /// Send text to the device. A write failure is reported in `lastError`.
    func send(_ text: String) {
        guard fd >= 0 else {
            lastError = "The port is not open."
            return
        }
        let bytes = Array(text.utf8)
        guard !bytes.isEmpty else { return }

        var offset = 0
        var retries = 0
        while offset < bytes.count {
            let written = bytes.withUnsafeBytes { raw -> Int in
                guard let base = raw.baseAddress else { return 0 }
                return Darwin.write(fd, base + offset, bytes.count - offset)
            }
            if written > 0 {
                offset += written
                retries = 0
            } else if written < 0 && errno == EINTR {
                continue
            } else if written < 0 && (errno == EAGAIN || errno == EWOULDBLOCK) && retries < 200 {
                // Non-blocking descriptor is full. Wait briefly and retry.
                retries += 1
                usleep(2_000)
            } else {
                lastError = "Send failed: \(String(cString: strerror(errno)))."
                return
            }
        }
    }

    /// Clear the received text and byte count.
    func clear() {
        output = ""
        bytesReceived = 0
        atLineStart = true
        lastError = nil
    }

    // MARK: - Modem control lines

    /// Push the current DTR and RTS values to the port.
    private func applyModemLines() {
        guard fd >= 0 else { return }
        setLine(TIOCM_DTR, on: dtr)
        setLine(TIOCM_RTS, on: rts)
    }

    /// Set or clear one modem control line.
    private func setLine(_ bit: Int32, on: Bool) {
        guard fd >= 0 else { return }
        var value = bit
        _ = ioctl(fd, on ? UInt(TIOCMBIS) : UInt(TIOCMBIC), &value)
    }
}

/// Human friendly messages for `open(2)` failures.
enum SerialPortError {
    static func describe(path: String, code: Int32) -> String {
        let name = (path as NSString).lastPathComponent
        switch code {
        case EBUSY:
            return "\(name) is busy. Another program has the port open. Close it and try again."
        case EACCES, EPERM:
            return "No permission to open \(name). Check the port permissions."
        case ENOENT:
            return "\(name) does not exist any more. The device was unplugged."
        case ENXIO:
            return "\(name) is not available. The device may have reset; wait a moment and try again."
        default:
            return "Cannot open \(name): \(String(cString: strerror(code)))."
        }
    }
}

/// Small hardware control helpers that do not need an open SerialPort.
enum SerialControl {

    /// Pulse the RTS line: low for 120 ms, then high again. On most ESP32 and
    /// similar boards RTS is wired to EN, so this resets the chip.
    /// Uses an open Serial Monitor port when one exists for this path.
    /// Returns nil on success or an error message on failure.
    static func pulseRTS(path: String) -> String? {
        if let openPort = SerialPort.active[path] {
            return openPort.pulseRTS()
        }
        let descriptor = Darwin.open(path, O_RDWR | O_NOCTTY | O_NONBLOCK)
        if descriptor < 0 {
            let code = errno
            return "Cannot open \((path as NSString).lastPathComponent): \(String(cString: strerror(code)))."
        }
        defer { Darwin.close(descriptor) }

        // Assert DTR first: on ESP32 USB-Serial/JTAG this selects normal boot
        // mode, so the following RTS pulse resets into firmware, not download.
        var dtrBit = Int32(TIOCM_DTR)
        _ = ioctl(descriptor, UInt(TIOCMBIS), &dtrBit)

        var low = Int32(TIOCM_RTS)
        _ = ioctl(descriptor, UInt(TIOCMBIC), &low)
        usleep(120_000)
        var high = Int32(TIOCM_RTS)
        _ = ioctl(descriptor, UInt(TIOCMBIS), &high)
        return nil
    }
}

/// Opens Terminal.app with a `screen` session on a serial port.
enum TerminalLauncher {

    /// Write a small `.command` file and open it with Terminal. This avoids
    /// AppleScript Automation permission prompts.
    static func openScreen(path: String, baud: Int, completion: @escaping (String?) -> Void) {
        let node = (path as NSString).lastPathComponent.replacingOccurrences(of: "/", with: "_")
        let fileURL = FileManager.default.temporaryDirectory
            .appendingPathComponent("serialBar-\(node)-\(baud).command")
        let escapedPath = "'" + path.replacingOccurrences(of: "'", with: "'\\''") + "'"

        let script = """
        #!/bin/zsh
        # Created by serialBar. Opens a screen session on the selected serial port.
        clear
        echo "serialBar: screen \(escapedPath) \(baud)"
        echo "To quit screen: press Ctrl-A, then K, then Y."
        screen \(escapedPath) \(baud)
        # screen has ended: close this Terminal window. After screen exits the
        # window title shows this script name, which contains "serialBar-".
        osascript -e 'tell application "Terminal" to close (every window whose name contains "serialBar-")' >/dev/null 2>&1 &
        exit 0
        """

        do {
            try script.write(to: fileURL, atomically: true, encoding: .utf8)
            try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: fileURL.path)
        } catch {
            completion("Could not create the Terminal script: \(error.localizedDescription)")
            return
        }

        guard let terminalURL = NSWorkspace.shared.urlForApplication(withBundleIdentifier: "com.apple.Terminal") else {
            completion("Terminal.app was not found on this Mac.")
            return
        }

        let configuration = NSWorkspace.OpenConfiguration()
        configuration.createsNewApplicationInstance = false
        NSWorkspace.shared.open([fileURL], withApplicationAt: terminalURL, configuration: configuration) { _, error in
            DispatchQueue.main.async {
                if let error {
                    completion("Could not open Terminal: \(error.localizedDescription)")
                } else {
                    completion(nil)
                }
            }
        }
    }
}
