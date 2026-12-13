//
//  AppAppearance.swift
//  LiveContainerSwiftUI
//

import UIKit

/// zContainer's app theme, chosen in Settings > Appearance: light or dark as
/// iOS is, or always Light or Dark whatever iOS uses. SystemAppearance gives
/// zContainer's scenes the choice, so its screens, the Home Screen's glass
/// and wallpaper, and apps' icons all follow it.
enum AppAppearance: String, CaseIterable, Identifiable {
    case automatic
    case light
    case dark

    /// The choice is saved as the fork's LCAppearanceMode (raw Int in
    /// the app group's defaults), so Customize and Settings > 外观
    /// share one setting (§57 adapter).
    static let storageKey = LCAppearance.defaultsKey

    var id: Self {
        self
    }

    /// The choice's name in Settings.
    var title: String {
        switch self {
        case .automatic:
            "zc.settings.appearance.theme.automatic".loc
        case .light:
            "zc.settings.appearance.theme.light".loc
        case .dark:
            "zc.settings.appearance.theme.dark".loc
        }
    }

    /// The style zContainer's scenes are given, or nil to follow iOS.
    var interfaceStyle: UIUserInterfaceStyle? {
        switch self {
        case .automatic:
            nil
        case .light:
            .light
        case .dark:
            .dark
        }
    }

    /// The choice saved in Settings, Automatic until one is made.
    static var saved: AppAppearance {
        switch LCAppearance.mode {
        case .automatic: return .automatic
        case .light: return .light
        case .dark: return .dark
        }
    }

    /// The fork mode this choice saves as.
    var lcMode: LCAppearanceMode {
        switch self {
        case .automatic: return .automatic
        case .light: return .light
        case .dark: return .dark
        }
    }

    init(_ mode: LCAppearanceMode) {
        switch mode {
        case .automatic: self = .automatic
        case .light: self = .light
        case .dark: self = .dark
        }
    }
}
