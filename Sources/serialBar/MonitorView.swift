// MonitorView.swift
//
// The Serial Monitor window. It opens the selected port at the default baud
// rate, shows incoming text, lets the user send text with a chosen line
// ending, toggles DTR/RTS and timestamps, copies or saves the log, runs the
// reset sequence, and offers the Bootloader actions (1200-baud touch, reboot
// to bootloader) for boards that use them.
//
// Every control has a `.help(...)` tooltip.

import SwiftUI
import AppKit
import UniformTypeIdentifiers

/// Line ending appended to sent text.
enum LineEnding: String, CaseIterable, Identifiable {
    case none = "No line ending"
    case newline = "New line (LF)"
    case carriageReturn = "Carriage return (CR)"
    case both = "CR + LF"

    var id: String { rawValue }

    var suffix: String {
        switch self {
        case .none: return ""
        case .newline: return "\n"
        case .carriageReturn: return "\r"
        case .both: return "\r\n"
        }
    }
}

/// Window content for one serial port.
struct MonitorWindowView: View {
    let path: String

    @EnvironmentObject private var model: AppModel
    @StateObject private var port = SerialPort()
    @State private var baud = 115200
    @State private var didStart = false
    @State private var sendText = ""
    @State private var lineEnding: LineEnding = .newline
    @State private var autoscroll = true
    /// Short green status line shown after Reset or a bootloader action.
    @State private var notice: String?
    @State private var noticeWorkItem: DispatchWorkItem?

    private var device: SerialDevice? {
        model.devices.first { $0.path == path }
    }

    private var deviceName: String {
        device?.name ?? (path as NSString).lastPathComponent
    }

    var body: some View {
        VStack(spacing: 0) {
            header
            Divider()
            toolbar
            Divider()
            outputArea
            if let notice {
                Divider()
                HStack(spacing: 6) {
                    Image(systemName: "checkmark.circle.fill")
                        .foregroundStyle(.green)
                        .font(.system(size: 11))
                    Text(notice)
                        .font(.system(size: 11.5))
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                    Spacer()
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 6)
                .background(Color.green.opacity(0.08))
            }
            if let error = port.lastError {
                Divider()
                HStack(spacing: 6) {
                    Image(systemName: "exclamationmark.triangle.fill")
                        .foregroundStyle(.orange)
                        .font(.system(size: 11))
                    Text(error)
                        .font(.system(size: 11.5))
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                    Spacer()
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 6)
                .background(Color.orange.opacity(0.08))
            }
            Divider()
            sendBar
        }
        .frame(minWidth: 720, minHeight: 440)
        .onAppear(perform: start)
        .onDisappear {
            AppLog.monitor.notice("monitor view disappeared: closing the port")
            port.close()
        }
    }

    private func start() {
        guard !didStart else { return }
        didStart = true
        baud = model.defaultBaud
        port.open(path: path, baud: baud)
    }

    // MARK: - Header

    private var header: some View {
        HStack(spacing: 10) {
            Image(systemName: device?.category.symbolName ?? "waveform.path")
                .font(.system(size: 16, weight: .semibold))
                .foregroundStyle(Theme.accent)
            VStack(alignment: .leading, spacing: 1) {
                Text(deviceName)
                    .font(.system(size: 13, weight: .semibold))
                Text(path)
                    .font(.system(size: 10.5, design: .monospaced))
                    .foregroundStyle(.secondary)
                    .textSelection(.enabled)
            }
            Spacer()
            Circle()
                .fill(port.isOpen ? Color.green : Color.secondary.opacity(0.5))
                .frame(width: 8, height: 8)
            Text(port.isOpen ? "Connected" : "Closed")
                .font(.system(size: 11, weight: .medium))
                .foregroundStyle(port.isOpen ? Color.primary : Color.secondary)
            ActionButton(title: port.isOpen ? "Reconnect" : "Open", systemImage: "arrow.clockwise", help: "Open the port again at the selected baud rate") {
                port.open(path: path, baud: baud)
            }
            ActionButton(title: "Close", systemImage: "xmark.circle", help: "Close the port and stop reading data") {
                port.close()
            }
            ActionButton(title: "Reset", systemImage: "arrow.counterclockwise", help: "Run the reset sequence chosen in Settings: \(model.resetSequence.title)") {
                port.lastError = nil
                if let error = SerialControl.performReset(path: path, sequence: model.resetSequence) {
                    port.lastError = error
                } else {
                    showNotice("Reset sent: \(model.resetSequence.title)")
                }
            }
            // Bootloader actions appear only for boards whose entry method
            // serialBar can select from the USB identity.
            if let device, let method = device.bootloaderMethod {
                Menu {
                    if device.supportsTouch1200 {
                        Button("1200-baud Touch") { runTouch1200() }
                    }
                    Button("Reboot to Bootloader") { runRebootToBootloader(method) }
                } label: {
                    HStack(spacing: 4) {
                        Image(systemName: "arrow.triangle.2.circlepath")
                            .font(.system(size: 10.5, weight: .semibold))
                        Text("Bootloader")
                            .font(.system(size: 11, weight: .medium))
                        Image(systemName: "chevron.down")
                            .font(.system(size: 8, weight: .semibold))
                    }
                    .fixedSize(horizontal: true, vertical: false)
                    .padding(.horizontal, 7)
                    .padding(.vertical, 5)
                    .background(RoundedRectangle(cornerRadius: 6).fill(Color.primary.opacity(0.07)))
                }
                .menuStyle(.borderlessButton)
                .menuIndicator(.hidden)
                .fixedSize()
                .help(method == .espUSBJTAGReset
                      ? "Bootloader actions: send the USB-JTAG reset so the chip waits in download mode"
                      : "Bootloader actions: 1200-baud touch or reboot to bootloader")
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
    }

    // MARK: - Toolbar

    private var toolbar: some View {
        HStack(spacing: 10) {
            // The picker shows the rate itself; the tooltip names it, so no
            // separate "Baud" label is needed (it used to wrap vertically).
            Picker("Baud rate", selection: $baud) {
                ForEach(AppModel.baudRates, id: \.self) { rate in
                    Text(String(rate)).tag(rate)
                }
            }
            .labelsHidden()
            .frame(width: 110)
            .help("Baud rate. Changing it reopens the port.")
            .onChange(of: baud) { _, newValue in
                if port.isOpen {
                    port.open(path: path, baud: newValue)
                }
            }

            Toggle("DTR", isOn: $port.dtr)
                .toggleStyle(.switch)
                .controlSize(.mini)
                .fixedSize()
                .help("Set the DTR handshake line. Many boards use it for reset.")
            Toggle("RTS", isOn: $port.rts)
                .toggleStyle(.switch)
                .controlSize(.mini)
                .fixedSize()
                .help("Set the RTS handshake line. It is often wired to EN or reset.")
            Toggle("Timestamps", isOn: $port.timestamps)
                .toggleStyle(.switch)
                .controlSize(.mini)
                .fixedSize()
                .help("Add the time to the start of each new line of received data.")
            Toggle("Autoscroll", isOn: $autoscroll)
                .toggleStyle(.switch)
                .controlSize(.mini)
                .fixedSize()
                .help("Scroll to the newest data as it arrives.")

            Spacer()

            ActionButton(title: "Copy Log", systemImage: "doc.on.doc", help: "Copy the whole received log to the clipboard") {
                model.copy(port.output, confirmation: port.output.isEmpty ? "Nothing to copy yet" : "Log copied")
            }
            ActionButton(title: "Clear", systemImage: "trash", help: "Clear the received data") {
                port.clear()
            }
            ActionButton(title: "Save Log", systemImage: "square.and.arrow.down", help: "Save the received data to a text file") {
                saveLog()
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 8)
    }

    // MARK: - Output

    private var outputArea: some View {
        ScrollViewReader { proxy in
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    if port.output.isEmpty {
                        Text("Waiting for data. Power the board or press its reset button.")
                            .font(.system(size: 12))
                            .foregroundStyle(.secondary)
                            .padding(12)
                    }
                    Text(port.output)
                        .font(.system(size: 12, design: .monospaced))
                        .textSelection(.enabled)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 8)
                    Color.clear
                        .frame(height: 1)
                        .id("bottom")
                }
            }
            .background(Color(nsColor: .textBackgroundColor))
            .onChange(of: port.output) { _, _ in
                if autoscroll {
                    proxy.scrollTo("bottom", anchor: .bottom)
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    // MARK: - Send bar

    private var sendBar: some View {
        HStack(spacing: 8) {
            TextField("Send text to the device", text: $sendText)
                .textFieldStyle(.roundedBorder)
                .font(.system(size: 12, design: .monospaced))
                .help("Text to send to the device. Press Return to send.")
                .onSubmit(send)
            Picker("Line ending", selection: $lineEnding) {
                ForEach(LineEnding.allCases) { ending in
                    Text(ending.rawValue).tag(ending)
                }
            }
            .labelsHidden()
            .frame(width: 150)
            .help("Line ending added after the sent text")
            ActionButton(title: "Send", systemImage: "paperplane", help: "Send the text with the selected line ending. The port must be open.", prominent: true, action: send)
                .disabled(!port.isOpen)
                .opacity(port.isOpen ? 1 : 0.45)
            Text("\(port.bytesReceived) B")
                .font(.system(size: 10.5))
                .foregroundStyle(.secondary)
                .help("Bytes received since the port was opened or cleared")
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 9)
    }

    private func send() {
        guard !sendText.isEmpty || !lineEnding.suffix.isEmpty else { return }
        port.send(sendText + lineEnding.suffix)
        sendText = ""
    }

    // MARK: - Bootloader actions

    /// 1200-baud touch. When the monitor holds the port open, the touch runs
    /// on that handle and closes it; the board then comes back on a new port.
    private func runTouch1200() {
        port.lastError = nil
        // Remember whether the monitor held the port: the touch closes an
        // open monitor port, but leaves a closed one untouched.
        let hadOpenPort = port.isOpen
        if let error = BootloaderControl.touch1200(path: path) {
            port.lastError = error
        } else if hadOpenPort {
            showNotice("1200-baud touch sent. The board reboots into its bootloader and the monitor port closed.")
        } else {
            showNotice("1200-baud touch sent. Look for a new port or a bootloader drive.")
        }
    }

    /// Run the bootloader method for the detected board: the 1200-baud touch,
    /// or the USB-JTAG download reset for ESP32 chips with built-in USB
    /// Serial/JTAG.
    private func runRebootToBootloader(_ method: BootloaderMethod) {
        switch method {
        case .touch1200:
            runTouch1200()
        case .espUSBJTAGReset:
            guard let device else { return }
            port.lastError = nil
            if let error = BootloaderControl.rebootToBootloader(device: device) {
                port.lastError = error
            } else {
                showNotice("USB-JTAG download reset sent. The chip waits in download mode; press Reset to boot the firmware again.")
            }
        }
    }

    /// Show a green status line under the log for four seconds.
    private func showNotice(_ message: String) {
        noticeWorkItem?.cancel()
        notice = message
        let work = DispatchWorkItem { self.notice = nil }
        noticeWorkItem = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 4, execute: work)
    }

    // MARK: - Save log

    private func saveLog() {
        let panel = NSSavePanel()
        // Device names can contain "/" (for example "USB Serial/JTAG"), which
        // is not allowed in a file name. Replace it and other separators.
        let baseName = deviceName
            .replacingOccurrences(of: "/", with: "-")
            .replacingOccurrences(of: ":", with: "-")
            .replacingOccurrences(of: " ", with: "-")
        panel.nameFieldStringValue = "\(baseName).log"
        panel.allowedContentTypes = [.plainText]
        panel.canCreateDirectories = true
        panel.title = "Save Serial Log"
        if panel.runModal() == .OK, let url = panel.url {
            do {
                try port.output.write(to: url, atomically: true, encoding: .utf8)
                model.showToast("Log saved")
            } catch {
                port.lastError = "Could not save the log: \(error.localizedDescription)"
            }
        }
    }
}
