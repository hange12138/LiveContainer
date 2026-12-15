//
//  HomeWallpaperWindow.swift
//  LiveContainerSwiftUI
//

import SwiftUI
import UIKit

/// The wallpaper in a window of its own, under the Home Screen's, so a screen
/// opened over the Home Screen zooms out of its icon exactly as iOS does while
/// the wallpaper stays where it is: the zoom scales everything the Home
/// Screen's window draws, and this window is not part of it.
@MainActor
final class HomeWallpaperWindow {
    static let shared = HomeWallpaperWindow()

    private var window: UIWindow?
    private var controller: UIHostingController<HomeWallpaperBackdrop>?
    /// The Home Screen's window, which goes clear while the wallpaper shows
    /// from here instead.
    private weak var host: UIWindow?

    private init() {}

    /// Puts the wallpaper under `host`, in a window of its own, and says
    /// whether it's up: only then may the Home Screen's own wallpaper fade
    /// out, so a window that can't be made leaves the screen as it was
    /// instead of showing black.
    @discardableResult
    func show(on host: UIWindow, wallpaper: WallpaperStore, system: SystemAppearance) -> Bool {
        if window == nil {
            guard let scene = host.windowScene else {
                return false
            }
            let controller = UIHostingController(rootView: HomeWallpaperBackdrop(wallpaper: wallpaper, system: system))
            controller.view.backgroundColor = .clear
            let window = UIWindow(windowScene: scene)
            window.windowLevel = UIWindow.Level(rawValue: UIWindow.Level.normal.rawValue - 1)
            window.rootViewController = controller
            window.isUserInteractionEnabled = false
            self.controller = controller
            self.window = window
        }
        controller?.rootView = HomeWallpaperBackdrop(wallpaper: wallpaper, system: system)
        guard let window else {
            return false
        }
        self.host = host
        host.backgroundColor = .clear
        window.isHidden = false
        return true
    }

    /// Takes the wallpaper's window away and gives the Home Screen's own
    /// window its background back, so nothing shows through it afterwards.
    func hide() {
        host?.backgroundColor = nil
        host = nil
        window?.isHidden = true
    }
}

/// Wires the wallpaper's own window to the window the Home Screen is in, from
/// inside HomeScreenView, which has the wallpaper and the appearance at hand.
/// It's only up while a screen covers the Home Screen, which is the one moment
/// the zoom would drag the wallpaper with it.
struct HomeWallpaperBackdropHost: UIViewRepresentable {
    let wallpaper: WallpaperStore
    let system: SystemAppearance
    /// Whether a screen covers the Home Screen now.
    let isCovered: Bool
    /// Tells the Home Screen whether the wallpaper's window is up.
    var isUp: (Bool) -> Void

    func makeUIView(context: Context) -> UIView {
        let view = UIView()
        view.isUserInteractionEnabled = false
        view.backgroundColor = .clear
        return view
    }

    func updateUIView(_ view: UIView, context: Context) {
        let host = view.window
        let covered = isCovered
        // The window is made during a layout pass, so what comes of it is
        // reported after it, rather than changing state mid-pass.
        DispatchQueue.main.async {
            let up: Bool
            if covered, let host {
                up = HomeWallpaperWindow.shared.show(on: host, wallpaper: wallpaper, system: system)
            } else {
                HomeWallpaperWindow.shared.hide()
                up = false
            }
            isUp(up)
        }
    }

    static func dismantleUIView(_ view: UIView, coordinator: ()) {
        Task { @MainActor in
            HomeWallpaperWindow.shared.hide()
        }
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
