# serialBar

serialBar is a small macOS menu bar app that shows the serial devices
connected to your Mac and what they really are. It is like
[whatcable](https://github.com/darrylmorley/whatcable) by Darryl Morley, but
for serial ports, with extra tools for firmware development.

When you plug in a board, serialBar shows:

- Which port path it got, for example `/dev/cu.usbmodem2123401`
- The bridge chip or board family, for example "Espressif USB Serial/JTAG",
  "WCH CH340 USB-UART" or "FTDI FT232R USB-UART"
- USB vendor and product ID (`303A:1001`), manufacturer, product name and
  USB serial number
- USB link speed, so a bad cable or hub is easy to spot
- The kernel driver that owns the port
- The USB location ID
- Bluetooth serial ports, marked as not USB. They are hidden by default.

serialBar never invents a board name. A CH340 or CP2102 bridge can sit on
many different boards, so the card names the bridge and says that the board
cannot be read from USB.

## Features for firmware development

- **Copy Port**: one click copies the port path for `idf.py`, `arduino-cli`,
  `pio`, `esptool`, `avrdude`, `picotool` and other tools. The expanded card
  also has "Copy TTY Path" and "Copy Report".
- **Serial Monitor**: a built-in monitor window with a baud picker, DTR and
  RTS switches, time stamps, autoscroll, clear, copy log, save log, and a
  send field with a line ending choice (none, LF, CR, CRLF).
- **Terminal**: opens Terminal.app with `screen <port> <baud>` in one click.
  No Automation permission prompt. The script asks Terminal to close its
  window when screen exits; this closes the window on macOS but was only
  partly checked (an old window from a test stayed open).
- **Reset**: pulses the RTS line to reset most ESP32 and similar boards.
  DTR/RTS can also be toggled by hand in the monitor.
- **Firmware tips**: each device family lists short tips, such as how to
  enter download mode or which tool flashes the board.
- **Menu bar count**: the menu bar item is a DB9 serial port icon and shows
  how many serial devices are visible.
- **New device alert**: when a new serial device appears, you get a system
  notification and a toast in the popover. Turn it off in Settings.
- **Quit**: the power button in the popover footer quits serialBar.
- **Command line**: `serialBar --list` and `serialBar --json` print the same
  facts for scripts and bug reports. Run `serialBar --help` for usage.
- **Settings**: turn system ports, virtual ports and Bluetooth serial ports
  on or off (all off by default to keep the list clean), choose the default
  baud rate, turn new-device notifications on or off, and start serialBar at
  login.

Every control has a tooltip on hover.

## Install

### Download

1. Download `serialBar-1.0-macOS.zip` from the
   [Releases](https://github.com/Einnovoeg/serialBar/releases) page.
2. Unzip it and move `serialBar.app` to your `Applications` folder.
3. Open serialBar. It has no Dock icon: look for the connector icon in the
   menu bar.
4. The release is signed ad-hoc, not with an Apple Developer ID. On first
   launch, right-click the app and choose **Open**, or allow it under
   System Settings > Privacy & Security.

serialBar needs macOS 14 or later.

### Build from source

You need Xcode command line tools (Swift 5.9 or later).

```sh
git clone https://github.com/Einnovoeg/serialBar.git
cd serialBar
./scripts/build-app.sh
open build/serialBar.app
```

The build script draws the app icon, builds the app bundle and signs it
ad-hoc. To make the release zip, run `./scripts/package-app.sh`.

## Command line use

```sh
serialBar --list       # plain text list of all ports
serialBar --json       # the same facts as JSON
serialBar --version    # print the version
serialBar --help       # print usage
```

`--list` marks built-in ports with `[system]`, software pseudo ports with
`[virtual]` and Bluetooth ports with `[bluetooth]`. The app hides all three
groups by default. Turn them on in Settings, or use the "Show system ports"
switch in the popover footer.

## Privacy and security

- No network access. serialBar does not send any data anywhere.
- No telemetry, no analytics, no accounts.
- The only link opens `buymeacoffee.com/einnovoeg` in your browser when you
  click it.
- serialBar only reads the IOKit registry and opens serial device files that
  you choose.
- The Terminal action writes a small `.command` file to the temporary folder
  and opens it with Terminal.app.

## What does not work yet, and what needs work

This is version 1.0. Several things are limited or not tested yet. Help to
fix them is welcome: open an issue or a pull request on
[GitHub](https://github.com/Einnovoeg/serialBar/issues).

- **Not tested on real USB-UART bridges in this build.** Discovery was
  checked on an ESP32-S3 native USB port and on Bluetooth serial ports.
  CP210x, CH340/CH9102, FTDI, PL2303, RP2040, Arduino, micro:bit, STM32 and
  Teensy entries exist in the catalog, but the live check covered only the
  ESP32-S3. Reports from other boards are very useful.
- **The board behind a bridge cannot be identified.** USB only reports the
  bridge chip. serialBar says so instead of guessing.
- **Release and production signing.** The app is signed ad-hoc, not
  notarized. Every user must allow it on first launch. A Developer ID build
  and notarization are still needed.
- **Reset pulse is a guess for some boards.** The Reset button pulses RTS.
  Boards that wire DTR to reset need the DTR switch in the monitor instead.
  A configurable reset sequence (for example "DTR low, RTS low, release")
  is not built yet.
- **No data plotter or protocol decoders.** The monitor shows text only.
  There is no graph view, no hex view and no decoder.
- **No 1200-baud touch or bootloader helpers.** The monitor does not offer
  an automatic "restart into bootloader" action.
- **Hot-plug detection uses a 2-second poll.** The list can take up to two
  seconds to update. USB notifications may be faster on some Macs.
- **The list opens on the device cards.** The popover and the Settings window
  were checked on one Mac with an ESP32-S3 and Bluetooth ports. Other Macs
  and other boards still need testing.
- **Monitor text is not virtualized.** Very long logs are capped at about
  400,000 characters. Reading very high baud rates (over 1 Mbaud) without
  gaps is not verified.
- **Bluetooth serial ports and virtual ports** are listed only when you turn
  them on in Settings. They were not tested with a live Bluetooth serial
  session or with a live virtual port.
- **The device catalog can be incomplete.** New USB IDs are added by hand.
  Copy the device report from the app and open an issue to add yours.
- **Accessibility and localisation.** Labels are English only. Screen reader
  labels exist for links and buttons, but were not tested with VoiceOver.
- **New-device notifications.** The permission prompt and the Settings switch
  work. The banner itself was not seen with a freshly plugged device yet.
- **Monitor window close.** The Serial Monitor window closed by itself twice
  during testing on macOS 27.3 when the app was driven by accessibility tools;
  the cause was not found. Normal use was not checked.

Please open an [issue](https://github.com/Einnovoeg/serialBar/issues) with
your Mac model, macOS version and the "Copy Report" text. You can also fix a
problem and send a pull request.

## Dependencies

None beyond Apple frameworks that ship with macOS: SwiftUI, AppKit, IOKit,
ServiceManagement, UniformTypeIdentifiers and Foundation. See
`THIRD_PARTY_NOTICES.md`.

## Support

serialBar is free and open source. If it saves you time, you can
[buy me a coffee](https://buymeacoffee.com/einnovoeg).

## License

MIT License. See `LICENSE` and `THIRD_PARTY_NOTICES.md`.
