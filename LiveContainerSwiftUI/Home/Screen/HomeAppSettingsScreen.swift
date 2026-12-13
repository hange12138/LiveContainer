//
//  HomeAppSettingsScreen.swift
//  LiveContainerSwiftUI
//

import SwiftUI

/// An app's settings, opened from its long-press menu, with Done to go back
/// to the Home Screen and, as in Settings > Apps, Add to Home Screen. On iPad
/// the settings stay in a readable column in the middle of the screen, so
/// their switches sit near their labels.
struct HomeAppSettingsScreen: View {
    /// The app whose settings show.
    let app: LCAppModel

    @Environment(\.dismiss) private var dismiss
    @Environment(HomeScreenModel.self) private var model
    @Environment(\.prefersDarkAppIcons) private var darkModeIcon

    var body: some View {
        NavigationStack {
            LCAppSettingsView(model: app)
                .toolbar {
                    ToolbarItem(placement: .confirmationAction) {
                        Button("lc.common.done".loc, action: close)
                    }
                    ToolbarItem(placement: .primaryAction) {
                        Button {
                            model.addToHomeScreen(app, style: darkModeIcon ? .Dark : .Light)
                        } label: {
                            Image(systemName: "plus.app")
                        }
                        .accessibilityLabel("lc.appBanner.addToHomeScreen".loc)
                    }
                }
        }
    }

    private func close() {
        dismiss()
    }
}
