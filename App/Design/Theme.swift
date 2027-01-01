import SwiftUI
import UIKit

// Compiled into both the app and the widget extension: depend on nothing else in App/.

/// Colors and radii from the Figma file. Every color follows the system appearance.
enum Theme {
    static let space = dynamic(0x000000, 0xE6E8EB)
    static let panel = dynamic(0x0E1013, 0xFFFFFF)
    static let raised = dynamic(0x16191D, 0xF4F5F6)
    static let selected = dynamic(0x23272D, 0xE6E8EB)
    static let inverse = dynamic(0xF6F7F9, 0x0E1013)
    static let primary = dynamic(0xF6F7F9, 0x0E1013)
    static let secondary = dynamic(0xA3ACB7, 0x434A53)
    static let tertiary = dynamic(0x7C8692, 0x5C6570)
    static let inversePrimary = dynamic(0x0E1013, 0xFFFFFF)
    static let hairline = dynamic(0x23272D, 0xD3D7DC)
    static let strong = dynamic(0x343A42, 0x5C6570)
    /// Strong quakes and the offline notice only.
    static let signal = dynamic(0xF0A04B, 0x9A5200)

    static let controlRadius: CGFloat = 4
    static let sheetRadius: CGFloat = 10
    /// Leading and trailing page margin.
    static let margin: CGFloat = 20

    private static func dynamic(_ dark: UInt32, _ light: UInt32) -> Color {
        Color(uiColor: UIColor { traits in
            let hex = traits.userInterfaceStyle == .light ? light : dark
            return UIColor(red: CGFloat((hex >> 16) & 0xFF) / 255,
                           green: CGFloat((hex >> 8) & 0xFF) / 255,
                           blue: CGFloat(hex & 0xFF) / 255,
                           alpha: 1)
        })
    }
}

/// All Dynamic Type text styles, so every size follows the reader's setting.
extension Font {
    static let prismDisplay = Font.largeTitle
    static let prismTitle = Font.title2.weight(.medium)
    static let prismHeadline = Font.body.weight(.medium)
    static let prismBody = Font.subheadline
    static let prismBodyStrong = Font.subheadline.weight(.medium)
    static let prismData = Font.body.weight(.medium).monospacedDigit()
    static let prismLabel = Font.footnote
    static let prismLabelStrong = Font.footnote.weight(.medium)
    static let prismCaption = Font.caption2
}
