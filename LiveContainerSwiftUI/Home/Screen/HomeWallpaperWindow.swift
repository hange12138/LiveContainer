//
//  HomeWallpaperWindow.swift
//  LiveContainerSwiftUI
//

import SwiftUI
import UIKit

/// The wallpaper in a window of its own, under the Home Screen's, so a screen
/// opened over the Home Screen zooms out of its icon while the wallpaper stays
/// where it is: the window underneath is never part of that zoom, which scales
/// everything the Home Screen's window draws.
@MainActor
final class HomeWallpaperWindow {
    static let shared = HomeWallpaperWindow()

    private var window: UIWindow?
    private var controller: UIHostingController<HomeWallpaperBackdrop>?

    private init() {}

    /// Draws the wallpaper under `host`, once, and keeps it there.
    func attach(to host: UIWindow, wallpaper: WallpaperStore, system: SystemAppearance) {
        host.backgroundColor = .clear
        guard window == nil else {
            refresh(wallpaper: wallpaper, system: system)
            return
        }
        guard let scene = host.windowScene else {
            return
        }
        let controller = UIHostingController(rootView: HomeWallpaperBackdrop(wallpaper: wallpaper, system: system))
        controller.view.backgroundColor = .clear
        let window = UIWindow(windowScene: scene)
        window.windowLevel = UIWindow.Level(rawValue: UIWindow.Level.normal.rawValue - 1)
        window.rootViewController = controller
        window.isUserInteractionEnabled = false
        window.isHidden = false
        self.controller = controller
        self.window = window
    }

    /// Follows the wallpaper as the setting changes it.
    func refresh(wallpaper: WallpaperStore, system: SystemAppearance) {
        controller?.rootView = HomeWallpaperBackdrop(wallpaper: wallpaper, system: system)
    }
}

/// Wires the wallpaper's own window to the window the Home Screen is in, from
/// inside HomeScreenView, which has the wallpaper and the appearance at hand.
struct HomeWallpaperBackdropHost: UIViewRepresentable {
    let wallpaper: WallpaperStore
    let system: SystemAppearance

    func makeUIView(context: Context) -> UIView {
        let view = UIView()
        view.isUserInteractionEnabled = false
        view.backgroundColor = .clear
        return view
    }

    func updateUIView(_ view: UIView, context: Context) {
        guard let window = view.window else {
            return
        }
        HomeWallpaperWindow.shared.attach(to: window, wallpaper: wallpaper, system: system)
    }
}

/// The wallpaper alone: what the Home Screen shows behind everything, without
/// the search blur, in its own window.
struct HomeWallpaperBackdrop: View {
    let wallpaper: WallpaperStore
    let system: SystemAppearance

    var body: some View {
        let isDimmed = wallpaper.isCustom && wallpaper.dimsInDarkMode && system.isDark

        Color.black
            .overlay {
                if let image = wallpaper.image {
                    ZStack {
                        Image(uiImage: image)
                            .resizable()
                            .scaledToFill()

                        Color.black
                            .opacity(isDimmed ? HomeDesign.wallpaperDimming : 0)
                    }
                }
            }
            .clipped()
            .ignoresSafeArea()
            .accessibilityHidden(true)
    }
}
