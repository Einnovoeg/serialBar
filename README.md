# serialBar

serialBar is a small macOS menu bar app that shows the serial devices
connected to your Mac and what they really are. It is like
[whatcable](https://github.com/darrylmorley/whatcable) by Darryl Morley, but
for serial ports, with extra tools for firmware development.

serialBar lists serial ports only. A USB device with no serial port (for
example a Bluetooth audio adapter, a phone or a card reader) does not
appear in the list, because it has no `/dev/cu.*` port.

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
  send field with a line ending choice (none, LF, CR, CRLF). Each port has its
  own monitor window. The window stays open until you close it, even when the
  port is closed or the device is unplugged.
- **Terminal**: opens Terminal.app with `screen <port> <baud>` in one click.
  No Automation permission prompt. The script asks Terminal to close its
  window when screen exits; this closes the window on macOS but was only
  partly checked (an old window from a test stayed open).
- **Reset**: runs a reset sequence on the DTR and RTS lines. Choose the
  sequence in Settings: RTS pulse, DTR pulse, DTR + RTS reset, or DTR + RTS
  download mode. DTR/RTS can also be toggled by hand in the monitor.
- **Bootloader entry**: for boards with native USB, the open device card and
  the Serial Monitor offer **1200-baud touch** and **Reboot to Bootloader**.
  Reboot to Bootloader picks the method for the detected board: the 1200-baud
  touch for Arduino, SAMD, RP2040, nRF52 and ESP32 TinyUSB CDC boards, or the
  esptool USB-JTAG reset for ESP32 chips with built-in USB Serial/JTAG. USB-UART
  bridges are not offered these actions because the bridge hides the board;
  use Reset with the matching sequence there.
- **More device info**: the expanded card also lists extra facts from the
  IOKit registry: USB node name (which ends with the USB location), USB
  address, USB version, device class, max packet size, power draw,
  configuration, interface number, interface class, endpoint count, serial
  type and driver bundle. They help tell two identical boards apart. The full
  registry paths are in Copy Report and `--json` (and in `--list`).
- **Automatic updates**: there is no refresh button. The list updates by
  itself when a serial port appears or goes away (IOKit notifications, with
  a 2-second poll as a safety net), and each time the popover opens. When a
  new serial device connects, an open details card closes and the list
  scrolls to the new card.
- **List sizing**: the popover grows to fit the cards and the open details,
  up to about the middle of the screen, then scrolls.
- **Settings window**: opens beside the popover so the popover does not
  cover it, and is tall enough to show every section without scrolling.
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

## Reset sequences

The Reset button in a device card and in the Serial Monitor sends a short
pulse on the DTR and RTS modem control lines. Boards wire these lines in
different ways, so pick the sequence that matches your board in
**Settings > General > Reset sequence**. The choice is saved and applies to
both Reset buttons.

| Sequence | What it does | Use it for |
| --- | --- | --- |
| **RTS pulse** (default) | Sets DTR high, then pulses RTS low for 120 ms and back high. | ESP32-S3 and other chips with a built-in USB Serial/JTAG port. Boards that use RTS as reset. |
| **DTR pulse** | Sets RTS high, then pulses DTR low for 120 ms and back high. | Boards that wire DTR to the reset (EN) pin. |
| **DTR + RTS reset** | Sets DTR low, pulses RTS low for 120 ms, then leaves both lines low. | Classic ESP32 boards with a USB-UART bridge. Boots the firmware. |
| **DTR + RTS download mode** | esptool timing: DTR low and RTS high for 100 ms, then DTR high and RTS low for 50 ms, then DTR low. | Puts classic ESP32 boards with a USB-UART bridge into download mode for flashing. |

Notes:

- When the Serial Monitor is open, Reset uses the open port. It does not open
a second handle, so it does not fail with "Resource busy".
- The DTR and RTS switches in the Monitor show the line states after the
  sequence.
- **DTR + RTS download mode** leaves the chip in its bootloader, waiting for a
  flash tool. Run **RTS pulse** or **DTR + RTS reset**, or press the board's
  reset button, to return to firmware. On ESP32-S3 USB Serial/JTAG, **RTS
  pulse** sets DTR high first for the same reason.
- Only **RTS pulse** was checked on real hardware here (ESP32-S3). The other
  sequences use the same timings as common ESP32 tools but still need a test
  on real boards.

## Bootloader entry: 1200-baud touch and reboot to bootloader

Two actions put a board into its bootloader for flashing. Open the device
card (chevron) and use the **Bootloader** buttons, or use the **Bootloader**
menu in the Serial Monitor header. The actions appear only when serialBar
can tell how the device enters its bootloader from its USB ID or its CDC ACM
driver.

- **1200-baud touch**: opens the port at 1200 baud 8N1, drops DTR, closes the
  port and waits 500 ms. Boards with this bootloader reset and show up again
  on a new port or as a bootloader drive.
- **Reboot to Bootloader**: runs the method the detected board uses. On
  1200-baud-touch boards this is the same touch. On ESP32 chips with built-in
  USB Serial/JTAG it sends the esptool USB-JTAG reset sequence on DTR and RTS
  instead, because those chips do not use the 1200-baud touch.

If the Serial Monitor has the port open, both actions use the open port. The
1200-baud touch closes it, so the monitor shows **Closed**; the board then
comes back on a new port path. The DTR and RTS switches show the line states
after a sequence.

### Boards that use the 1200-baud touch

| Board family | What happens |
| --- | --- |
| Arduino Leonardo, Micro, Pro Micro, Flora and other ATmega32U4 boards with the Caterina bootloader (for example `2341:8036`) | Resets into Caterina and shows up as a new USB port for a few seconds. Flash the new port. |
| Arduino Zero, MKR series, Nano 33 IoT, Adafruit Feather M0/M4 and other SAMD21/SAMD51 boards with the Arduino or Adafruit SAMD core | Resets into the SAM-BA or UF2 bootloader on a new port. Double-tap reset is the manual fallback. |
| Raspberry Pi Pico, Pico 2 and other RP2040/RP2350 boards with the Arduino-Pico core, the pico-sdk `stdio_usb` USB stack, or CircuitPython | Reboots into BOOTSEL and shows the `RP2040` / `RP2350` drive. |
| Adafruit nRF52840 and nRF52833 boards with the Adafruit nRF52 Arduino core or CircuitPython | Resets into the UF2 bootloader. Some bootloader versions show only a CDC port; double-tap reset shows the drive. |
| ESP32-S2/S3 boards in USB-OTG CDC (TinyUSB) mode, for example the arduino-esp32 `USB-OTG CDC (TinyUSB)` upload mode (`303A:0002`) | Resets into download mode. |

### Boards that do not use the 1200-baud touch

- **ESP32-S3, C3, C6, H2 and newer with built-in USB Serial/JTAG**
  (`303A:1001`). Use **Reboot to Bootloader**: it sends the esptool USB-JTAG
  reset and the chip waits in download mode. To run the firmware again, use
  **Reset** with **RTS pulse** (the default), or press reset.
- **Classic ESP32 and ESP8266 boards with a USB-UART bridge** (CP210x, CH340,
  FTDI). These use the DTR/RTS auto-reset circuit. serialBar cannot see the
  board behind the bridge, so no Bootloader action appears. Choose **DTR +
  RTS download mode** in Settings and use **Reset** for the bootloader, or
  **DTR + RTS reset** to boot the firmware.
- **Arduino Uno, Nano, Mega and other AVR boards with a separate USB-UART
  chip**. DTR pulses the reset pin; there is no 1200-baud touch.
- **Teensy 3.x/4.x**. The sketch reboots into HalfKay at 134 baud, or with
  the Program button. serialBar does not send the Teensy reboot request.
- **STM32 boards with the STM32duino core**. Enter DFU with the BOOT0 pin and
  reset, or with an ST-Link. The core has no 1200-baud touch.
- **BBC micro:bit (DAPLink)**. Flash by dragging a file to the `MICROBIT`
  drive; a serial BREAK resets the target.
- **Stock MicroPython on RP2040** does not enable the 1200-baud touch unless
  the firmware is built with `MICROPY_HW_USB_CDC_1200BPS_TOUCH`. Use
  `machine.bootloader()` or hold BOOTSEL while plugging in.
- **Boards without native USB**, and firmware that does not implement the
  touch. Nothing happens; use the board's boot button.

Other native USB CDC devices (driver `AppleUSBACMData`) get the 1200-baud
touch because their firmware may implement it. Nothing happens when it does
not. Unknown devices behind a USB-UART bridge get no Bootloader actions.

### Testing status

- **Reboot to Bootloader** was checked on an ESP32-S3 with built-in USB
  Serial/JTAG (`303A:1001`). After the action, the Serial Monitor showed the
  ROM boot log `boot:0x23 (DOWNLOAD(USB/UART0))` and `waiting for download`,
  and esptool connected with `--before no-reset`. The DTR and RTS switches
  showed both lines released. Reset with RTS pulse was sent to leave download
  mode.
- **1200-baud touch** follows the arduino-cli, avrdude and esptool timings but
  was not yet tested on a 1200-baud board here (no Arduino, SAMD, RP2040 or
  nRF52 board was attached). Reports from those boards are very welcome.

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

## If a Serial Monitor window closes

Each monitor window writes its life cycle to the macOS system log: open,
close request, close, minimize and restore. The close line also records the
code that closed the window. To see the recent entries, run:

```sh
log show --last 1h --predicate 'subsystem == "io.github.einnovoeg.serialbar"' --style compact
```

- `userRequested=true` means the close button, Cmd+W or the accessibility
  close action closed the window.
- `terminating=true` means serialBar was quitting: the Quit button, Cmd+Q, or
  a Mac restart or shutdown.
- Any other close was not asked for. The `stack=` part names the code that
  closed the window.

The same entries appear in Console.app under "serialBar". No serial numbers
or other private data are logged. If a window closes on its own, add the
`windowWillClose` line to an issue.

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
- **Reset sequences need more hardware tests.** Four sequences can be chosen
  in Settings. Only "RTS pulse" was checked on an ESP32-S3; "DTR pulse",
  "DTR + RTS reset" and "DTR + RTS download mode" were not yet tested on real
  boards. Reports for specific boards are welcome.
- **No data plotter or protocol decoders.** The monitor shows text only.
  There is no graph view, no hex view and no decoder.
- **Bootloader entry needs real-board tests.** The 1200-baud touch and
  Reboot to Bootloader actions exist for native-USB boards, but only the
  ESP32-S3 USB-JTAG reset has been checked on hardware here. Arduino, SAMD,
  RP2040 and nRF52 boards still need tests. Boards behind a USB-UART bridge
  get no Bootloader actions because the bridge hides the board; use Reset
  with the matching sequence for those.
- **Hot-plug detection** uses IOKit notifications, so new serial ports
  should appear at once, with a 2-second poll as a safety net. The instant
  update and the auto-scroll to a new card were not yet checked with a real
  hot-plug in the running app; the poll and the card layout were checked.
- **Only serial ports are listed.** A USB device with no `/dev/cu.*` port
  (a Bluetooth audio adapter, a phone, a card reader) does not appear.
- **Identical boards.** Two boards with the same USB ID show the same title
  and ID. Open the card for the USB serial number, USB address and USB
  location, which differ between boards and physical ports.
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
