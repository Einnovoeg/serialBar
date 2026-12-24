// Theme.swift
//
// Small shared design tokens: the accent colour, the popover width and one
// tint colour for each device family. Colours adapt to light and dark mode
// because the background fills use `Color.primary.opacity(...)`.

import SwiftUI

enum Theme {
    /// Teal accent used for icons, links and primary buttons.
    static let accent = Color(red: 0.08, green: 0.66, blue: 0.60)
    /// Width of the menu bar popover.
    static let popoverWidth: CGFloat = 400
    /// Corner radius of device cards.
    static let cardCornerRadius: CGFloat = 10

    /// Icon tint for each device family.
    static func tint(for category: DeviceCategory) -> Color {
        switch category {
        case .espressif:   return Color(red: 0.86, green: 0.27, blue: 0.18)
        case .arduino:     return Color(red: 0.05, green: 0.60, blue: 0.66)
        case .raspberryPi: return Color(red: 0.72, green: 0.18, blue: 0.38)
        case .stm32:       return Color(red: 0.16, green: 0.42, blue: 0.82)
        case .microbit:    return Color(red: 0.55, green: 0.25, blue: 0.80)
        case .teensy:      return Color(red: 0.90, green: 0.56, blue: 0.10)
        case .ftdi:        return Color(red: 0.20, green: 0.55, blue: 0.35)
        case .siliconLabs: return Color(red: 0.15, green: 0.50, blue: 0.75)
        case .wch:         return Color(red: 0.42, green: 0.47, blue: 0.58)
        case .prolific:    return Color(red: 0.52, green: 0.43, blue: 0.30)
        case .usbUart:     return Color(red: 0.35, green: 0.45, blue: 0.62)
        case .bluetooth:   return Color(red: 0.10, green: 0.42, blue: 0.95)
        case .systemPort:  return Color(red: 0.45, green: 0.45, blue: 0.50)
        case .generic:     return Color(red: 0.40, green: 0.45, blue: 0.55)
        }
    }
}
