//
//  HomePresentedScreenView.swift
//  LiveContainerSwiftUI
//

import SwiftUI

/// The screen open over the Home Screen: zContainer's Settings, or an app's
/// settings. The Home button at the bottom goes back to the Home Screen from
/// any of its pages, or on an iPad, beside the edge the iPad's own Home
/// button is on as it's turned. Settings on an iPad wide enough for its
/// sidebar shows the button at the bottom of the sidebar instead, while that
/// edge is the bottom.
struct HomePresentedScreenView: View {
    /// Which screen to show.
    let screen: HomePresentedScreen

    @Environment(HomeScreenModel.self) private var model
    @Environment(\.homeButtonEdge) private var homeButtonEdge
    /// This screen's whole size, measured on iPad only and handed down as
    /// `presentedScreenSize`. It stays nil on iPhone.
    @State private var size: CGSize?

    var body: some View {
        Group {
            switch screen {
            case .settings:
                LCSettingsView()
            case .appSettings(let app):
                HomeAppSettingsScreen(app: app)
            }
        }
        .homeButtonBar(isShown: true, action: model.goHome)
        .background {
            if !SharedModel.isPhone {
                // onGeometryChange is iOS 18; on 17.5 the size is read
                // through a preference instead.
                if #available(iOS 18.0, *) {
                    Color.clear
                        .ignoresSafeArea()
                        .onGeometryChange(for: CGSize.self, of: { $0.size }, action: sizeChanged)
                } else {
                    GeometryReader { proxy in
                        Color.clear
                            .onAppear { sizeChanged(proxy.size) }
                            .onChange(of: proxy.size) { _, newSize in sizeChanged(newSize) }
                    }
                    .ignoresSafeArea()
                }
            }
        }
        .environment(\.presentedScreenSize, size)
        // A screen presented over the Home Screen doesn't keep the tint given
        // the window's root, so it's given again: Zeus's pink, switches too.
        .tint(AppAccent.color)
    }

    private func sizeChanged(_ newSize: CGSize) {
        size = newSize
    }
}
