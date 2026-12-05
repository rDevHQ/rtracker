import SwiftUI

/// Sleek modern macOS dark studio palette inspired by pro-audio DAWs & NoiseTracker's clarity.
enum StudioTheme {
    // Surfaces
    static let windowBg       = Color(red: 0.075, green: 0.080, blue: 0.094) // #131418
    static let panelBg        = Color(red: 0.104, green: 0.112, blue: 0.132) // #1A1C22
    static let elevatedBg     = Color(red: 0.138, green: 0.148, blue: 0.174) // #23262C
    static let insetBg        = Color(red: 0.058, green: 0.063, blue: 0.076) // #0F1013
    static let border         = Color.white.opacity(0.095)
    static let subtleBorder   = Color.white.opacity(0.06)
    static let channelDivider = Color.white.opacity(0.15)
    static let channelAltBg   = Color.white.opacity(0.016)

    // Accents
    static let cyan           = Color(red: 0.22, green: 0.78, blue: 0.96)   // Primary active / playhead
    static let amber          = Color(red: 0.98, green: 0.72, blue: 0.28)   // Sample numbers / highlights
    static let emerald        = Color(red: 0.24, green: 0.84, blue: 0.58)   // Effects / meters
    static let coral          = Color(red: 0.96, green: 0.34, blue: 0.38)   // Edit / Record mode / Mute
    static let violet         = Color(red: 0.68, green: 0.54, blue: 0.98)   // Extended effects / Solo

    // Text
    static let textPrimary    = Color(white: 0.93)
    static let textSecondary  = Color(white: 0.60)
    static let textMuted      = Color(white: 0.34)

    // Pattern Grid
    static let rowBeatBg      = Color.white.opacity(0.032)
    static let rowBarBg       = Color.white.opacity(0.065)
    static let playheadRowBg  = cyan.opacity(0.18)
    static let cursorRowBg    = Color.white.opacity(0.08)
    static let editCursorBg   = coral.opacity(0.30)
    static let navCursorBg    = cyan.opacity(0.24)

    // Fonts
    static let gridFont       = Font.system(size: 13.5, weight: .medium, design: .monospaced)
    static let gridRowNumFont = Font.system(size: 11.5, weight: .semibold, design: .monospaced)
    static let lcdFont        = Font.system(size: 13.5, weight: .bold, design: .monospaced)
    static let captionMono    = Font.system(size: 11, weight: .medium, design: .monospaced)
}
