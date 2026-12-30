import SwiftUI
#if canImport(UIKit)
import UIKit
#endif

/// Xia Music Brand Identity — Set A: Aurora Prism (`brand/design-tokens.json`).
/// Provides measured WCAG AA+ color tokens across Light, Dark, and AMOLED Black modes,
/// compatible with iOS 15.0+ and Universal iPhone/iPad layouts.
enum XiaBrand {
    static let appName = "Xia Music"
    static let tagline = "Pure, ad-free, dual-look hi-fi listening"
    static let urlScheme = "xiamusic"
    static let bundleIdentifier = "app.xiamusic.XiaMusic"

    // MARK: - Aurora Prism Palette
    static let primaryDark = Color(red: 0x38 / 255.0, green: 0xBD / 255.0, blue: 0xF8 / 255.0)     // #38BDF8
    static let primaryLight = Color(red: 0x02 / 255.0, green: 0x84 / 255.0, blue: 0xC7 / 255.0)    // #0284C7
    static let accent = Color(red: 0x2D / 255.0, green: 0xD4 / 255.0, blue: 0xBF / 255.0)          // #2DD4BF
    static let iceHighlight = Color(red: 0xE0 / 255.0, green: 0xF2 / 255.0, blue: 0xFE / 255.0)    // #E0F2FE

    static let groundDark = Color(red: 0x07 / 255.0, green: 0x0B / 255.0, blue: 0x12 / 255.0)      // #070B12
    static let groundAmoled = Color.black                                                           // #000000
    static let surfaceDark = Color(red: 0x0F / 255.0, green: 0x17 / 255.0, blue: 0x24 / 255.0)     // #0F1724
    static let surfaceElevated = Color(red: 0x16 / 255.0, green: 0x22 / 255.0, blue: 0x35 / 255.0) // #162235

    static let inkOnDark = Color(red: 0xF0 / 255.0, green: 0xF7 / 255.0, blue: 0xFF / 255.0)       // #F0F7FF
    static let mutedOnDark = Color(red: 0x94 / 255.0, green: 0xA3 / 255.0, blue: 0xB8 / 255.0)     // #94A3B8

    static let groundLight = Color(red: 0xF4 / 255.0, green: 0xF7 / 255.0, blue: 0xFB / 255.0)     // #F4F7FB
    static let surfaceLight = Color.white                                                           // #FFFFFF
    static let inkOnLight = Color(red: 0x0B / 255.0, green: 0x12 / 255.0, blue: 0x20 / 255.0)      // #0B1220
    static let mutedOnLight = Color(red: 0x47 / 255.0, green: 0x55 / 255.0, blue: 0x69 / 255.0)    // #475569

    static var auroraGradient: LinearGradient {
        LinearGradient(
            colors: [iceHighlight, primaryDark, accent],
            startPoint: .topLeading,
            endPoint: .bottomTrailing
        )
    }

    static func primary(for colorScheme: ColorScheme) -> Color {
        colorScheme == .dark ? primaryDark : primaryLight
    }

    static func ground(for colorScheme: ColorScheme, amoled: Bool = false) -> Color {
        if colorScheme == .light { return groundLight }
        return amoled ? groundAmoled : groundDark
    }

    static func surface(for colorScheme: ColorScheme) -> Color {
        colorScheme == .dark ? surfaceDark : surfaceLight
    }

    #if canImport(UIKit)
    static let uiPrimaryDark = UIColor(red: 0x38 / 255.0, green: 0xBD / 255.0, blue: 0xF8 / 255.0, alpha: 1)
    static let uiPrimaryLight = UIColor(red: 0x02 / 255.0, green: 0x84 / 255.0, blue: 0xC7 / 255.0, alpha: 1)
    static let uiAccent = UIColor(red: 0x2D / 255.0, green: 0xD4 / 255.0, blue: 0xBF / 255.0, alpha: 1)
    static let uiGroundDark = UIColor(red: 0x07 / 255.0, green: 0x0B / 255.0, blue: 0x12 / 255.0, alpha: 1)
    #endif
}
