import SwiftUI

/// Gradient colors from zc's onboarding design, used by SettingsDesign.
enum OnboardingDesign {
    static let markGradientStart = Color(red: 0xE6 / 255, green: 0x4B / 255, blue: 0xAE / 255)
    static let markGradientEnd = Color(red: 0xA3 / 255, green: 0x15 / 255, blue: 0x6F / 255)
}

extension View {
    /// zc puts Settings search along the bottom with its Home button; our
    /// settings keep the system searchable placement.
    func settingsBottomSearch() -> some View { self }
}
