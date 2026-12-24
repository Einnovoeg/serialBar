# Third-Party Notices

serialBar 1.0 contains no third-party libraries, packages or code. It uses
only Apple system frameworks that come with macOS and the Xcode command line
tools:

| Framework | Purpose | License |
| --- | --- | --- |
| SwiftUI | Menu bar item, popover, Monitor window, Settings window | Apple SDK |
| AppKit | App lifecycle, clipboard, save panel, opening Terminal | Apple SDK |
| IOKit | Reading serial ports and USB device facts from the registry | Apple SDK |
| ServiceManagement | "Launch at login" item | Apple SDK |
| UniformTypeIdentifiers | Save panel file type | Apple SDK |
| Foundation | Timers, JSON output, files | Apple SDK |

These frameworks are part of macOS and are not redistributed with serialBar.

## Ideas and credit

serialBar was inspired by [whatcable](https://github.com/darrylmorley/whatcable)
by Darryl Morley: a menu bar app that shows what a USB cable really is.
serialBar applies the same idea to serial ports and adds tools for firmware
development. No code from whatcable was copied or used.

USB vendor and product IDs in `Sources/serialBar/DeviceCatalog.swift` come
from public chip vendor documentation and the public [usb.ids](http://www.linux-usb.org/usb.ids)
database. No usb.ids data file is bundled.

## License

serialBar itself is released under the MIT License. See `LICENSE`.
