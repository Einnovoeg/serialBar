// SettingsView.swift
//
// Settings window: system port visibility, default baud rate, launch at login,
// links and version info. Every control has a `.help(...)` tooltip.

import SwiftUI

struct SettingsView: View {
    @EnvironmentObject private var model: AppModel

    var body: some View {
        Form {
            Section("General") {
                Toggle("Show system ports", isOn: $model.showSystemPorts)
                    .help("Show built-in system ports such as the debug console. Bluetooth serial ports have their own switch.")

                Toggle("Show virtual ports", isOn: $model.showVirtualPorts)
                    .help("Show software-created pseudo serial ports that have no USB or Bluetooth device. Off by default to keep the list clean.")

                Toggle("Show Bluetooth serial ports", isOn: $model.showBluetoothPorts)
                    .help("Show serial ports that come from Bluetooth devices. Off by default: USB serial devices are the main focus.")

                Picker("Default baud rate", selection: $model.defaultBaud) {
                    ForEach(AppModel.baudRates, id: \.self) { rate in
                        Text(String(rate)).tag(rate)
                    }
                }
                .help("Baud rate used when the Serial Monitor opens a port")

                Toggle("Launch at login", isOn: Binding(
                    get: { model.launchAtLogin },
                    set: { model.setLaunchAtLogin($0) }
                ))
                .help("Start serialBar automatically when you log in")

                Toggle("Notify when a new serial device connects", isOn: $model.notifyOnNewDevice)
                    .help("Show a system notification and a toast when a new serial port appears. macOS asks for notification permission the first time.")

                Picker("Reset sequence", selection: $model.resetSequence) {
                    ForEach(ResetSequence.allCases) { sequence in
                        Text(sequence.title).tag(sequence)
                    }
                }
                .help("Line sequence used by the Reset button in the popover and the Monitor. Pick the one that matches how your board wires DTR and RTS.")
                Text(model.resetSequence.summary)
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)

                if let error = model.launchAtLoginError {
                    Text(error)
                        .font(.system(size: 11))
                        .foregroundStyle(.red)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }

            Section("Links") {
                LinkRow(
                    title: "Buy me a coffee",
                    subtitle: "buymeacoffee.com/einnovoeg",
                    systemImage: "cup.and.saucer",
                    url: "https://buymeacoffee.com/einnovoeg",
                    help: "Open Buy Me a Coffee in your browser to support serialBar"
                )
                LinkRow(
                    title: "Source code and issues",
                    subtitle: "github.com/Einnovoeg/serialBar",
                    systemImage: "chevron.left.forwardslash.chevron.right",
                    url: "https://github.com/Einnovoeg/serialBar",
                    help: "Open the serialBar GitHub repository"
                )
            }

            Section("About") {
                HStack {
                    Text("serialBar")
                        .font(.system(size: 13, weight: .semibold))
                    Spacer()
                    Text("Version \(CLI.version)")
                        .foregroundStyle(.secondary)
                }
                Text("MIT License. Built with Apple frameworks only.")
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)
            }
        }
        .formStyle(.grouped)
        // Tall enough to show every section without cutting off the About text.
        .frame(width: 440, height: 680)
    }
}

/// A link row with title, subtitle and icon.
struct LinkRow: View {
    let title: String
    let subtitle: String
    let systemImage: String
    let url: String
    let help: String

    var body: some View {
        Link(destination: URL(string: url)!) {
            HStack(spacing: 8) {
                Image(systemName: systemImage)
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(Theme.accent)
                    .frame(width: 18)
                VStack(alignment: .leading, spacing: 1) {
                    Text(title)
                        .font(.system(size: 12.5, weight: .medium))
                        .foregroundStyle(.primary)
                    Text(subtitle)
                        .font(.system(size: 11))
                        .foregroundStyle(.secondary)
                }
                Spacer()
                Image(systemName: "arrow.up.right")
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundStyle(.secondary)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .focusEffectDisabled()
        .help(help)
    }
}
