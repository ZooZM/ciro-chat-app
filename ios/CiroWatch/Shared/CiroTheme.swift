import SwiftUI

/// Colors taken from the Flutter app's theme (lib/core/theme).
/// Target membership: CiroWatch Watch App + CiroComplication.
enum CiroTheme {
    static let green = Color(hex: 0x4CA02A)        // AppColors.primary
    static let greenDeep = Color(hex: 0x397820)    // AppColors.primaryDark
    static let greenBright = Color(hex: 0x7DD957)  // readable on black (complications)
    static let blue = Color(hex: 0x1A8FC0)         // AppColors.walletGradientEnd
    static let blueDeep = Color(hex: 0x12668A)
    static let frozen = Color(hex: 0x4A4F57)
    static let danger = Color(hex: 0xFF6B5E)       // brighter than AppColors.error for OLED

    static let todayBackground = LinearGradient(
        colors: [green, greenDeep], startPoint: .top, endPoint: .bottom)
    static let monthBackground = LinearGradient(
        colors: [blue, blueDeep], startPoint: .top, endPoint: .bottom)
    static let frozenBackground = LinearGradient(
        colors: [frozen, .black], startPoint: .top, endPoint: .bottom)
}

extension Color {
    init(hex: UInt32) {
        self.init(
            red: Double((hex >> 16) & 0xFF) / 255,
            green: Double((hex >> 8) & 0xFF) / 255,
            blue: Double(hex & 0xFF) / 255
        )
    }
}
