//
//  HomeScreenPresentation.swift
//  LiveContainerSwiftUI
//

import SwiftUI

/// Opens Settings or an app's settings over the Home Screen. It grows out of
/// its icon and covers the Home Screen, the way an app opens on iOS, and it
/// goes back into its icon when closed. It's drawn over the Home Screen inside
/// its own window rather than presented in one of its own, so the zoom scales
/// the screen coming up and nothing else: the wallpaper stays where it is, and
/// so do the icons behind it. The iPhone on iOS 17 has no zoom to hand, and
/// sets the screen down as a sheet as it always has.
struct HomeScreenPresentation: ViewModifier {
    @Bindable var model: HomeScreenModel

    func body(content: Content) -> some View {
        if HomeScreenPresentation.coversHomeScreen {
            content.overlay {
                if let screen = model.presentedScreen {
                    HomeScreenCover(screen: screen)
                        .id(screen.id)
                        .zIndex(1)
                }
            }
        } else {
            content.sheet(item: $model.presentedScreen, onDismiss: model.presentedScreenDidClose) { screen in
                HomePresentedScreenView(screen: screen)
            }
        }
    }

    /// Whether a screen opened over the Home Screen covers it completely,
    /// which it does from iOS 18, and on iPad on iOS 17. The status bar then
    /// follows the screen while it's open.
    static var coversHomeScreen: Bool {
        if #available(iOS 18.0, *) {
            true
        } else {
            !SharedModel.isPhone
        }
    }
}
