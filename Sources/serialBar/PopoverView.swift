// PopoverView.swift
//
// The menu bar popover: header, device cards, empty state, footer and toast.
// Each device card shows the hardware name, the port path and quick actions:
// copy the port path, open the Serial Monitor, open Terminal with screen,
// run a reset sequence, and expand extra USB facts plus the Bootloader
// actions (1200-baud touch, reboot to bootloader) for boards that use them.
//
// Every control has a `.help(...)` tooltip.

import SwiftUI
import AppKit

/// Main content of the menu bar popover.
struct PopoverView: View {
    @EnvironmentObject private var model: AppModel
    @Environment(\.openSettings) private var openSettings

    /// Measured height of the cards inside the scroll view. The popover uses
    /// it to size itself exactly, so there is no empty gap and no card is cut
    /// off.
    @State private var listContentHeight: CGFloat = 0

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
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
    }

    private var subtitle: String {
        // Count the cards that are visible, not the menu bar badge, so the
        // header always matches what the list shows.
        let count = model.visibleDevices.count
        if count == 0 { return model.devices.isEmpty ? "No serial devices" : "No serial devices shown" }
        return count == 1 ? "1 serial device" : "\(count) serial devices"
    }

    // MARK: - Device list or empty state

    @ViewBuilder
    private var content: some View {
        if model.visibleDevices.isEmpty {
            emptyState
        } else {
            ScrollViewReader { proxy in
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
                                    // MonitorWindowManager opens (or raises) the
                                    // AppKit window for this port.
                                    model.openMonitor(device.path)
                                }
                            )
                            .id(device.path)
                        }
                    }
                    .padding(12)
                    // Report the real height of the cards to the popover.
                    .background(
                        GeometryReader { geometry in
                            Color.clear.preference(key: DeviceListHeightKey.self, value: geometry.size.height)
                        }
                    )
                }
                // A ScrollView inside a MenuBarExtra window has no natural height
                // and collapses to zero. Give it the measured card height, up to
                // the scroll limit.
                .frame(height: min(maxListHeight, max(120, listContentHeight)))
                .onPreferenceChange(DeviceListHeightKey.self) { height in
                    listContentHeight = height
                }
                // Bring a card that was just opened (or just plugged in) to the
                // top of the list so its details or its full card are visible.
                .onChange(of: model.expandedDevicePath) { _, path in
                    guard let path else { return }
                    scrollTo(path, with: proxy)
                }
                .onChange(of: model.focusDevicePath) { _, path in
                    guard let path else { return }
                    scrollTo(path, with: proxy)
                    model.focusDevicePath = nil
                }
                // A device that arrived while the popover was closed has no
                // change event on open, so scroll to it here.
                .onAppear {
                    if let path = model.focusDevicePath ?? model.expandedDevicePath {
                        scrollTo(path, with: proxy)
                        model.focusDevicePath = nil
                    }
                }
            }
        }
    }

    /// Scroll a card to the top of the list after a short layout delay, so
    /// the new card height is already in place.
    private func scrollTo(_ path: String, with proxy: ScrollViewProxy) {
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.06) {
            withAnimation(.easeInOut(duration: 0.18)) {
                proxy.scrollTo(path, anchor: .top)
            }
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


    private var emptyState: some View {
        VStack(spacing: 8) {
            Image(nsImage: StatusIcon.template)
                .renderingMode(.template)
                .resizable()
                .interpolation(.high)
                .frame(width: 36, height: 36)
                .foregroundStyle(.tertiary)
                .accessibilityHidden(true)
            if model.devices.isEmpty {
                Text("No serial devices connected")
                    .font(.system(size: 13, weight: .medium))
                Text("Plug in a USB-serial board or adapter. The list updates by itself when a serial port appears. USB devices without a serial port are not listed.")
                    .font(.system(size: 11.5))
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
            } else {
                Text("No serial devices shown")
                    .font(.system(size: 13, weight: .medium))
                Text("\(model.hiddenPorts.count) port\(model.hiddenPorts.count == 1 ? " is" : "s are") hidden by your filters. Turn on Bluetooth, virtual or system ports in Settings to see \(model.hiddenPorts.count == 1 ? "it" : "them").")
                    .font(.system(size: 11.5))
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
            }
        }
        .padding(28)
        .frame(maxWidth: .infinity, minHeight: 170)
    }

    // MARK: - Footer

    private var footer: some View {
        HStack(spacing: 12) {
            Toggle(isOn: $model.showSystemPorts) {
                // Show the hidden count only while the switch is off, so the
                // label does not count ports that are already on screen.
                Text(!model.showSystemPorts && model.hiddenSystemCount > 0
                     ? "Show system ports (\(model.hiddenSystemCount))"
                     : "Show system ports")
                    .font(.system(size: 11.5))
            }
            .toggleStyle(.checkbox)
            .help("Show built-in system ports, such as the debug console")
            Spacer()
            IconButton(systemName: "gearshape", help: "Open settings") {
                // Activate the accessory app first, or the Settings window opens
                // behind the frontmost app and looks like nothing happened.
                NSApp.activate(ignoringOtherApps: true)
                DispatchQueue.main.async {
                    openSettings()
                    // The popover is a floating panel, so it would cover a
                    // Settings window at the default place. Move Settings
                    // beside the popover instead of forcing the popover to
                    // close, which would eat the next menu bar click.
                    placeSettingsWindow()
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

extension PopoverView {
    /// Move the Settings window to the right (or left) of the open popover.
    /// The window may not exist yet, so try a few times over a short time.
    fileprivate func placeSettingsWindow() {
        for step in 0..<8 {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.06 * Double(step)) {
                guard let settings = NSApp.windows.first(where: { $0.title == "serialBar Settings" }) else { return }
                let visible = (settings.screen ?? NSScreen.main ?? NSScreen.screens.first)?.visibleFrame ?? CGRect(x: 0, y: 0, width: 1440, height: 900)
                let size = settings.frame.size
                var origin = CGPoint(x: visible.midX - size.width / 2, y: visible.midY - size.height / 2)
                if let popover = NSApp.windows.first(where: { $0.level.rawValue == 101 && $0.isVisible }) {
                    let rightX = popover.frame.maxX + 12
                    let leftX = popover.frame.minX - 12 - size.width
                    if rightX + size.width <= visible.maxX {
                        origin.x = rightX
                    } else if leftX >= visible.minX {
                        origin.x = leftX
                    }
                    origin.y = min(max(visible.minY + 20, popover.frame.maxY - size.height), visible.maxY - size.height - 20)
                }
                let target = NSRect(origin: origin, size: size)
                if settings.frame != target {
                    settings.setFrameOrigin(origin)
                }
            }
        }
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
            IconButton(systemName: expanded ? "chevron.up" : "chevron.down", help: expanded ? "Hide device details" : "Show device details and USB facts") {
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

    // MARK: Bootloader actions

    /// 1200-baud touch and Reboot to Bootloader, shown only for boards whose
    /// bootloader entry serialBar can select.
    @ViewBuilder
    private var bootloaderSection: some View {
        if let method = device.bootloaderMethod {
            Divider()
            Text("Bootloader")
                .font(.system(size: 11, weight: .semibold))
            HStack(spacing: 6) {
                if device.supportsTouch1200 {
                    ActionButton(
                        title: "1200-baud Touch",
                        systemImage: "waveform.path",
                        help: "Open the port at 1200 baud, drop DTR and close it. Arduino, SAMD, RP2040, nRF52 and ESP32 TinyUSB CDC boards reboot into their bootloader, and the port or drive changes."
                    ) {
                        touch1200()
                    }
                }
                ActionButton(
                    title: "Reboot to Bootloader",
                    systemImage: "arrow.triangle.2.circlepath",
                    help: rebootHelp(method)
                ) {
                    rebootToBootloader()
                }
            }
        }
    }

    /// Tooltip text for Reboot to Bootloader, per method.
    private func rebootHelp(_ method: BootloaderMethod) -> String {
        switch method {
        case .touch1200:
            return "Reboot into the bootloader with the 1200-baud touch that this board uses"
        case .espUSBJTAGReset:
            return "Send the esptool USB-JTAG reset sequence. The ESP32 stops its firmware and waits in download mode for a flash tool."
        }
    }

    private func touch1200() {
        actionError = nil
        if let error = BootloaderControl.touch1200(path: device.path) {
            actionError = error
        } else {
            model.showToast("1200-baud touch sent. Look for a new port or bootloader drive.")
        }
    }

    private func rebootToBootloader() {
        actionError = nil
        if let error = BootloaderControl.rebootToBootloader(device: device) {
            actionError = error
        } else {
            switch device.bootloaderMethod {
            case .touch1200:
                model.showToast("Rebooting into the bootloader (1200-baud touch). Look for a new port or drive.")
            case .espUSBJTAGReset:
                model.showToast("USB-JTAG download reset sent. Use Reset to boot firmware again.")
            case .none:
                break
            }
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
            bootloaderSection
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
                .lineLimit(1)
                // Wide enough for the longest label ("Interface endpoints")
                // so labels never wrap onto a second line.
                .frame(width: 110, alignment: .leading)
            Text(value)
                .font(.system(size: 10.5, design: .monospaced))
                .textSelection(.enabled)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
    }
}

/// Carries the measured card height from the scroll content up to the popover.
struct DeviceListHeightKey: PreferenceKey {
    static let defaultValue: CGFloat = 0
    static func reduce(value: inout CGFloat, nextValue: () -> CGFloat) {
        value = max(value, nextValue())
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
        // No blue focus halo around the first button when the popover opens.
        .focusEffectDisabled()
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
        .focusEffectDisabled()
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
