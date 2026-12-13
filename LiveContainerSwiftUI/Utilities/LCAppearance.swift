//
//  LCAppearance.swift
//  LiveContainerSwiftUI
//
//  Appearance mode (zContainer-style settings round,
//  2026-12-13): one three-state choice — automatic
//  (follow iOS), light, or dark — replaces the old
//  "dark mode icon" switch. The mode is stored in the
//  app-group defaults under LCAppearanceMode
//  (0 automatic / 1 light / 2 dark; absent means
//  automatic, so the old darkModeIcon value is simply
//  ignored) and applied at window level through
//  overrideUserInterfaceStyle, so the whole host UI —
//  desktop, settings, dock — switches together and
//  SwiftUI's colorScheme follows. Desktop icons read
//  the same effective appearance: views derive it
//  from colorScheme, non-view callers use
//  LCAppearance.isDarkIcon.
//

import SwiftUI
import UIKit

enum LCAppearanceMode: Int {
    case automatic = 0
    case light = 1
    case dark = 2

    /// The window override for this mode; automatic
    /// leaves the window following the system.
    var overrideStyle: UIUserInterfaceStyle {
        switch self {
        case .automatic: return .unspecified
        case .light: return .light
        case .dark: return .dark
        }
    }

    var displayName: String {
        switch self {
        case .automatic: return "自动"
        case .light: return "浅色"
        case .dark: return "深色"
        }
    }
}

enum LCAppearance {
    static let defaultsKey = "LCAppearanceMode"

    /// The stored mode; anything missing or unknown
    /// reads as automatic.
    static var mode: LCAppearanceMode {
        LCAppearanceMode(rawValue: LCUtils.appGroupUserDefault.integer(forKey: defaultsKey)) ?? .automatic
    }

    /// Whether guest/desktop icons should use their
    /// dark variant right now. Explicit light/dark
    /// answer directly; automatic resolves against
    /// the current window's trait collection (which
    /// already carries the system appearance), falling
    /// back to the ambient trait collection when no
    /// window exists yet.
    static var isDarkIcon: Bool {
        switch mode {
        case .light:
            return false
        case .dark:
            return true
        case .automatic:
            let windows = UIApplication.shared.connectedScenes
                .compactMap { $0 as? UIWindowScene }
                .flatMap { $0.windows }
            let style = (windows.first { $0.isKeyWindow } ?? windows.first)?
                .traitCollection.userInterfaceStyle
                ?? UITraitCollection.current.userInterfaceStyle
            return style == .dark
        }
    }

    /// Applies the stored mode to every window of
    /// every connected scene. Called when a scene
    /// connects and whenever the mode changes.
    static func applyToAllWindows() {
        let style = mode.overrideStyle
        for scene in UIApplication.shared.connectedScenes {
            guard let windowScene = scene as? UIWindowScene else { continue }
            for window in windowScene.windows {
                window.overrideUserInterfaceStyle = style
            }
        }
    }
}
