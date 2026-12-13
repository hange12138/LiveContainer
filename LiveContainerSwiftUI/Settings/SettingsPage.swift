//
//  SettingsPage.swift
//  LiveContainerSwiftUI
//

import SwiftUI

/// A page of Settings, as zc names them. Our Settings keeps its own
/// navigation; this carries each page's title and row icon for
/// SettingsPageHeader/SettingsRow.
enum SettingsPage: Hashable {
    case zeus
    case attention
    case general
    case appearance
    case wallpaper
    case apps
    case advanced
    case app(String)

    var shownPage: SettingsPage {
        self == .attention ? .zeus : self
    }

    var title: String {
        switch self {
        case .zeus, .attention:
            "zc.settings.zeus".loc
        case .general:
            "zc.settings.general".loc
        case .appearance:
            "zc.settings.appearance".loc
        case .wallpaper:
            "zc.settings.wallpaper".loc
        case .apps, .app:
            "lc.tabView.apps".loc
        case .advanced:
            "zc.settings.advanced".loc
        }
    }

    var rowIcon: (systemImage: String, color: Color, graphicIcon: String)? {
        switch self {
        case .zeus, .attention, .app:
            nil
        case .general:
            ("gear", .gray, "com.apple.graphic-icon.gear")
        case .appearance:
            ("sun.max.fill", .blue, "com.apple.graphic-icon.display")
        case .wallpaper:
            ("camera.macro", .cyan, "com.apple.graphic-icon.wallpaper")
        case .apps:
            ("square.grid.3x3.fill", .indigo, "com.apple.graphic-icon.home-screen")
        case .advanced:
            ("hammer.fill", .gray, "com.apple.graphic-icon.developer-tools")
        }
    }
}

extension SettingsRow where Value == EmptyView {
    init(page: SettingsPage) {
        let icon = page.rowIcon
        self.init(title: page.title, systemImage: icon?.systemImage ?? "gear", color: icon?.color ?? .gray, graphicIcon: icon?.graphicIcon)
    }
}
