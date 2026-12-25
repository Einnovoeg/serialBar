// AppLog.swift
//
// Structured system loggers for serialBar. macOS keeps these messages in the
// unified log, so a window that closes without a click leaves a visible record.
//
// Read them in Terminal:
//   log show --last 1h --predicate 'subsystem == "io.github.einnovoeg.serialbar"'
// or watch them live:
//   log stream --predicate 'subsystem == "io.github.einnovoeg.serialbar"'
// They also appear in Console.app under "serialBar".
//
// Only app events are logged. No device serial numbers, paths that identify a
// person, or other private data are written.

import os

/// Loggers shared by the app.
enum AppLog {
    /// Monitor window lifecycle and serial port events.
    static let monitor = Logger(subsystem: "io.github.einnovoeg.serialbar", category: "monitor")
    /// 1200-baud touch and reboot-to-bootloader actions.
    static let bootloader = Logger(subsystem: "io.github.einnovoeg.serialbar", category: "bootloader")
}
