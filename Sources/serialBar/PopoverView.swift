// PopoverView.swift
//
// The menu bar popover: header, device cards, empty state, footer and toast.
// Each device card shows the hardware name, the port path and quick actions:
// copy the port path, open the Serial Monitor, open Terminal with screen,
// pulse RTS to reset, and expand details with firmware tips.
//
// Every control has a `.help(...)` tooltip.

import SwiftUI
import AppKit

/// Main content of the menu bar popover.
struct PopoverView: View {
    @EnvironmentObject private var model: AppModel
    @Environment(\.openWindow) private var openWindow
    @Environment(\.openSettings) private var openSettings

    var body: some View {
        ZStack(alignment: .bottom) {
            VStack(spacing: 0) {
                header
                Divider()
                content
                Divider()
                footer
            }

            if let toast = model.toast {
                Text(toast)
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(.white)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 7)
                    .background(Capsule().fill(Color.black.opacity(0.82)))
                    .padding(.bottom, 50)
                    .transition(.opacity.combined(with: .move(edge: .bottom)))
            }
        }
        .frame(width: Theme.popoverWidth)
        .animation(.easeInOut(duration: 0.18), value: model.toast)
        // Check once more when the popover opens. The list also updates by
        // itself through IOKit notifications and a 2-second poll.
        .onAppear {
            model.refresh()
        }
    }

    // MARK: - Header

    private var header: some View {
        HStack(spacing: 10) {
            Image(nsImage: StatusIcon.template)
                .renderingMode(.template)
                .resizable()
                .interpolation(.high)
                .frame(width: 24, height: 24)
                .foregroundStyle(Theme.accent)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 1) {
                Text("serialBar")
                    .font(.system(size: 14, weight: .semibold))
                Text(subtitle)
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)
            }
            Spacer()
            IconButton(systemName: "arrow.clockwise", help: "Check for serial devices now. The list also updates by itself when a device is plugged in.") {
                model.refresh()
                model.showToast("Device list refreshed")
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
    }

    private var subtitle: String {
        let count = model.badgeCount
        if count == 0 { return "No serial devices" }
        return count == 1 ? "1 serial device" : "\(count) serial devices"
    }

    // MARK: - Device list or empty state

    @ViewBuilder
    private var content: some View {
        if model.visibleDevices.isEmpty {
            emptyState
        } else {
            ScrollView {
                LazyVStack(spacing: 8) {
                    ForEach(model.visibleDevices) { device in
                        DeviceCard(
                            device: device,
                            expandedPath: $model.expandedDevicePath,
                            onCopy: {
                                model.copy(device.path, confirmation: "Port path copied")
                            },
                            onMonitor: {
                                // Bring serialBar forward so the new window is on top.
                                NSApp.activate(ignoringOtherApps: true)
                                openWindow(id: "monitor", value: device.path)
                            }
                        )
                    }
                }
                .padding(12)
            }
            // A ScrollView inside a MenuBarExtra window has no natural height
            // and collapses to zero. Give it an explicit height that fits the
            // visible cards, up to the scroll limit.
            .frame(height: listHeight)
        }
    }

    /// Largest height the device list may use. The popover grows with its
    /// content, but never past about the middle of the screen.
    private var maxListHeight: CGFloat {
        let screenHeight = NSScreen.main?.visibleFrame.height ?? 900
        // The popover starts at the top of the screen. Keep its bottom edge
        // near the middle: subtract the header, footer and dividers.
        return max(220, screenHeight / 2 - 110)
    }

    /// Height of the device list area. Each card is about 160 points tall.
    /// An expanded card adds its details, so the popover grows with the text
    /// up to `maxListHeight`; only content that is longer scrolls.
    private var listHeight: CGFloat {
        let rows = CGFloat(model.visibleDevices.count)
        if let expanded = model.expandedDevicePath,
           model.visibleDevices.contains(where: { $0.path == expanded }) {
            let expandedEstimate: CGFloat = 700
            return min(maxListHeight, max(200, (rows - 1) * 164 + expandedEstimate + 24))
        }
        return min(maxListHeight, max(160, rows * 164 + 24))
    }

    private var emptyState: some View {
        VStack(spacing: 8) {
            Image(nsImage: StatusIcon.template)
                .renderingMode(.template)
                .resizable()
                .interpolation(.high)
                .frame(width: 36, height: 36)
                .foregroundStyle(.tertiary)
                .accessibilityHidden(true)
            Text("No serial devices connected")
                .font(.system(size: 13, weight: .medium))
            Text("Plug in a USB-serial board or adapter. The list updates by itself when a serial port appears. USB devices without a serial port are not listed.")
                .font(.system(size: 11.5))
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
        }
        .padding(28)
        .frame(maxWidth: .infinity, minHeight: 170)
    }

    // MARK: - Footer

    private var footer: some View {
        HStack(spacing: 12) {
            Toggle(isOn: $model.showSystemPorts) {
                Text(model.hiddenSystemCount > 0 ? "Show system ports (\(model.hiddenSystemCount))" : "Show system ports")
                    .font(.system(size: 11.5))
            }
            .toggleStyle(.checkbox)
            .help("Show built-in and virtual ports, such as the debug console and the Bluetooth incoming port")
            Spacer()
            IconButton(systemName: "gearshape", help: "Open settings") {
                // Activate the accessory app first, or the Settings window opens
                // behind the frontmost app and looks like nothing happened.
                NSApp.activate(ignoringOtherApps: true)
                DispatchQueue.main.async {
                    openSettings()
                }
            }
            Link(destination: URL(string: "https://buymeacoffee.com/einnovoeg")!) {
                Image(systemName: "cup.and.saucer")
                    .font(.system(size: 12.5, weight: .medium))
                    .foregroundStyle(Theme.accent)
                    .frame(width: 24, height: 24)
            }
            .help("Open Buy Me a Coffee in your browser to support serialBar")
            IconButton(systemName: "power", help: "Quit serialBar") {
                NSApp.terminate(nil)
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 8)
    }
}

// MARK: - Device card

/// One port with its identity and quick actions.
struct DeviceCard: View {
    let device: SerialDevice
    @Binding var expandedPath: String?
    let onCopy: () -> Void
    let onMonitor: () -> Void

    @EnvironmentObject private var model: AppModel
    @State private var actionError: String?

    private var tint: Color { Theme.tint(for: device.category) }

    /// True when this card is the one showing its details.
    private var expanded: Bool { expandedPath == device.path }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            topRow
            if !chips.isEmpty {
                FlowLayout(spacing: 5) {
                    ForEach(chips, id: \.self) { chip in
                        InfoChip(text: chip)
                    }
                }
            }
            actionRow
            if let actionError {
                Text(actionError)
                    .font(.system(size: 11))
                    .foregroundStyle(.red)
                    .fixedSize(horizontal: false, vertical: true)
            }
            if expanded {
                details
            }
        }
        .padding(10)
        .background(
            RoundedRectangle(cornerRadius: Theme.cardCornerRadius)
                .fill(Color.primary.opacity(0.05))
        )
        .overlay(
            RoundedRectangle(cornerRadius: Theme.cardCornerRadius)
                .strokeBorder(Color.primary.opacity(0.09))
        )
    }

    // MARK: Top row: icon, name, summary, path

    private var topRow: some View {
        HStack(alignment: .top, spacing: 10) {
            ZStack {
                RoundedRectangle(cornerRadius: 8)
                    .fill(tint.opacity(0.16))
                    .frame(width: 34, height: 34)
                Image(systemName: device.category.symbolName)
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(tint)
            }
            VStack(alignment: .leading, spacing: 2) {
                Text(device.name)
                    .font(.system(size: 13, weight: .semibold))
                    .lineLimit(1)
                    .help(device.name)
                Text(device.summary)
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                    .lineLimit(expanded ? nil : 2)
                Text(device.path)
                    .font(.system(size: 10.5, design: .monospaced))
                    .foregroundStyle(.secondary)
                    .textSelection(.enabled)
                    .lineLimit(1)
                    .truncationMode(.middle)
                    .padding(.top, 1)
                    .help("Port path: \(device.path)")
            }
            Spacer(minLength: 0)
        }
    }

    // MARK: Info chips

    private var chips: [String] {
        var result: [String] = []
        if let vidPid = device.vidPid { result.append(vidPid) }
        if let speed = device.usbSpeed, speed != .unknown { result.append(speed.shortTitle) }
        if let driver = device.driver { result.append(driver) }
        if device.isBluetooth { result.append("Bluetooth") }
        if device.isSystem { result.append("System port") }
        return result
    }

    // MARK: Action buttons

    private var actionRow: some View {
        HStack(spacing: 6) {
            ActionButton(title: "Copy Port", systemImage: "doc.on.doc", help: "Copy the port path, for example for a flashing tool", prominent: true, action: onCopy)
            ActionButton(title: "Monitor", systemImage: "waveform.path", help: "Open the built-in Serial Monitor for this port", action: onMonitor)
            ActionButton(title: "Terminal", systemImage: "terminal", help: "Open Terminal with screen on this port", action: openTerminal)
            ActionButton(title: "Reset", systemImage: "arrow.counterclockwise", help: "Run the reset sequence chosen in Settings: \(model.resetSequence.title)", action: resetBoard)
            Spacer(minLength: 0)
            IconButton(systemName: expanded ? "chevron.up" : "chevron.down", help: expanded ? "Hide details and tips" : "Show details, USB facts and tips") {
                expandedPath = expanded ? nil : device.path
            }
        }
    }

    private func openTerminal() {
        actionError = nil
        TerminalLauncher.openScreen(path: device.path, baud: model.defaultBaud) { error in
            if let error { actionError = error }
        }
    }

    private func resetBoard() {
        actionError = nil
        if let error = SerialControl.performReset(path: device.path, sequence: model.resetSequence) {
            actionError = error
        } else {
            model.showToast("Reset sent: \(model.resetSequence.title)")
        }
    }

    // MARK: Expanded details

    private var details: some View {
        VStack(alignment: .leading, spacing: 6) {
            Divider()
            DetailRow(label: "Port path", value: device.path)
            DetailRow(label: "TTY path", value: device.ttyPath)
            if let vidPid = device.vidPid {
                DetailRow(label: "USB ID", value: vidPid)
            }
            if let vendor = device.vendorName {
                DetailRow(label: "USB vendor", value: vendor)
            }
            if let product = device.productName {
                DetailRow(label: "USB product", value: product)
            }
            if let serial = device.usbSerial {
                DetailRow(label: "USB serial", value: serial)
            }
            if let speed = device.usbSpeed {
                DetailRow(label: "USB speed", value: speed.title)
            }
            if let bcd = device.bcdDevice {
                DetailRow(label: "Device release", value: String(format: "%04X", bcd))
            }
            if let location = device.locationText {
                DetailRow(label: "USB location", value: location)
            }
            if let driver = device.driver {
                DetailRow(label: "Driver", value: driver)
            }
            if !device.facts.isEmpty {
                Text("More device info")
                    .font(.system(size: 11, weight: .semibold))
                    .padding(.top, 4)
                // The two full registry paths are very long. Keep them in
                // Copy Report and --json, not in the card. The USB node name
                // already ends with the unique USB location.
                ForEach(device.facts.filter { !$0.label.hasSuffix("registry path") }, id: \.self) { fact in
                    DetailRow(label: fact.label, value: fact.value)
                }
            }
            if !device.notes.isEmpty {
                Text("Firmware tips")
                    .font(.system(size: 11, weight: .semibold))
                    .padding(.top, 4)
                ForEach(device.notes, id: \.self) { note in
                    HStack(alignment: .top, spacing: 6) {
                        Image(systemName: "lightbulb")
                            .font(.system(size: 9.5))
                            .foregroundStyle(Theme.accent)
                            .padding(.top, 2)
                        Text(note)
                            .font(.system(size: 11))
                            .foregroundStyle(.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
            }
            HStack(spacing: 6) {
                ActionButton(title: "Copy Report", systemImage: "doc.on.doc", help: "Copy a plain text report of this device for an issue or a script") {
                    model.copy(device.reportText, confirmation: "Device report copied")
                }
                ActionButton(title: "Copy TTY Path", systemImage: "doc.on.clipboard", help: "Copy the dial-in tty path, for example for pyserial or picocom") {
                    model.copy(device.ttyPath, confirmation: "TTY path copied")
                }
            }
            .padding(.top, 4)
        }
    }
}

// MARK: - Small reusable views

/// Compact pill that shows one fact, for example `303A:1001` or `12 Mbps`.
struct InfoChip: View {
    let text: String

    var body: some View {
        Text(text)
            .font(.system(size: 10, weight: .medium, design: .monospaced))
            .foregroundStyle(.secondary)
            .lineLimit(1)
            .padding(.horizontal, 6)
            .padding(.vertical, 2)
            .background(Capsule().fill(Color.primary.opacity(0.07)))
            .help(text)
    }
}

/// One labelled row in the expanded details.
struct DetailRow: View {
    let label: String
    let value: String

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            Text(label)
                .font(.system(size: 10.5, weight: .medium))
                .foregroundStyle(.secondary)
                .frame(width: 84, alignment: .leading)
            Text(value)
                .font(.system(size: 10.5, design: .monospaced))
                .textSelection(.enabled)
                .fixedSize(horizontal: false, vertical: true)
        }
    }
}

/// Small text + icon button with a hover highlight and a tooltip.
struct ActionButton: View {
    let title: String
    let systemImage: String
    let help: String
    var prominent = false
    let action: () -> Void

    @State private var hovering = false

    var body: some View {
        Button(action: action) {
            HStack(spacing: 4) {
                Image(systemName: systemImage)
                    .font(.system(size: 10.5, weight: .semibold))
                Text(title)
                    .font(.system(size: 11, weight: .medium))
                    .lineLimit(1)
            }
            // Keep the label on one line so buttons never wrap ("Termin al").
            .fixedSize(horizontal: true, vertical: false)
            .padding(.horizontal, 7)
            .padding(.vertical, 5)
            .foregroundStyle(prominent ? Color.white : Color.primary)
            .background(
                RoundedRectangle(cornerRadius: 6)
                    .fill(background)
            )
        }
        .buttonStyle(.plain)
        .help(help)
        .onHover { hovering = $0 }
    }

    private var background: Color {
        if prominent {
            return hovering ? Theme.accent.opacity(0.85) : Theme.accent
        }
        return hovering ? Color.primary.opacity(0.14) : Color.primary.opacity(0.07)
    }
}

/// Icon-only button with a rounded hover background and a tooltip.
struct IconButton: View {
    let systemName: String
    let help: String
    let action: () -> Void

    @State private var hovering = false

    var body: some View {
        Button(action: action) {
            Image(systemName: systemName)
                .font(.system(size: 12, weight: .medium))
                .foregroundStyle(Color.primary.opacity(0.8))
                .frame(width: 24, height: 24)
                .background(
                    RoundedRectangle(cornerRadius: 6)
                        .fill(hovering ? Color.primary.opacity(0.12) : Color.clear)
                )
        }
        .buttonStyle(.plain)
        .help(help)
        .onHover { hovering = $0 }
    }
}

/// Lays out chips left to right and wraps them to the next line.
struct FlowLayout: Layout {
    var spacing: CGFloat = 6

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let maxWidth = proposal.width ?? .infinity
        var x: CGFloat = 0
        var y: CGFloat = 0
        var rowHeight: CGFloat = 0
        var maxX: CGFloat = 0

        for view in subviews {
            let size = view.sizeThatFits(.unspecified)
            if x > 0 && x + size.width > maxWidth {
                x = 0
                y += rowHeight + spacing
                rowHeight = 0
            }
            x += size.width + spacing
            rowHeight = max(rowHeight, size.height)
            maxX = max(maxX, x - spacing)
        }
        return CGSize(width: maxX, height: y + rowHeight)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        let maxWidth = bounds.width
        var x: CGFloat = 0
        var y: CGFloat = 0
        var rowHeight: CGFloat = 0

        for view in subviews {
            let size = view.sizeThatFits(.unspecified)
            if x > 0 && x + size.width > maxWidth {
                x = 0
                y += rowHeight + spacing
                rowHeight = 0
            }
            view.place(at: CGPoint(x: bounds.minX + x, y: bounds.minY + y), proposal: ProposedViewSize(size))
            x += size.width + spacing
            rowHeight = max(rowHeight, size.height)
        }
    }
}
