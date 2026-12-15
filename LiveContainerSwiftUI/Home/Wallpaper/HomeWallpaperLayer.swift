//
//  HomeWallpaperLayer.swift
//  LiveContainerSwiftUI
//

import SwiftUI
import UIKit

/// The Home Screen's wallpaper, in a view of its own at the bottom of the
/// window, under everything the app draws. A screen opened over the Home
/// Screen zooms out of its icon with the system's zoom, and that zoom scales
/// the view it opens out of, wallpaper and icons alike: the wallpaper is not
/// part of that view, so it stays where it is, and it can't be lost on the
/// way either, as nothing hides it.
@MainActor
final class HomeWallpaperLayer {
    static let shared = HomeWallpaperLayer()

    private var imageView: UIImageView?
    private weak var window: UIWindow?

    private init() {}

    /// Puts the wallpaper at the bottom of `window`, under its root view.
    func show(on window: UIWindow, image: UIImage?) {
        let view: UIImageView
        if let imageView {
            view = imageView
        } else {
            let made = UIImageView()
            made.contentMode = .scaleAspectFill
            made.clipsToBounds = true
            made.backgroundColor = .black
            made.isUserInteractionEnabled = false
            made.autoresizingMask = [.flexibleWidth, .flexibleHeight]
            made.accessibilityElementsHidden = true
            imageView = made
            view = made
        }
        if view.superview !== window {
            window.insertSubview(view, at: 0)
        }
        if self.window !== window {
            self.window = window
        }
        if view.frame != window.bounds {
            view.frame = window.bounds
        }
        if view.image !== image {
            view.image = image
        }
    }

    /// Takes the wallpaper out of the window, for when the Home Screen is gone.
    func hide() {
        imageView?.removeFromSuperview()
        imageView = nil
        window = nil
    }
}

/// Wires the wallpaper's view to the window the Home Screen is in. The Home
/// Screen draws only what goes over the wallpaper (see HomeWallpaperOverlay),
/// so nothing it draws is scaled with the zoom when a screen opens.
struct HomeWallpaperLayerHost: UIViewRepresentable {
    @Environment(WallpaperStore.self) private var wallpaper
    @Environment(SystemAppearance.self) private var system

    func makeUIView(context: Context) -> UIView {
        let view = UIView()
        view.isUserInteractionEnabled = false
        view.backgroundColor = .clear
        return view
    }

    func updateUIView(_ view: UIView, context: Context) {
        let image = wallpaper.image
        // The window is only known once the view is in it, which is after the
        // pass that made it.
        DispatchQueue.main.async {
            guard let window = view.window else {
                return
            }
            HomeWallpaperLayer.shared.show(on: window, image: image)
        }
    }

    static func dismantleUIView(_ view: UIView, coordinator: ()) {
        Task { @MainActor in
            HomeWallpaperLayer.shared.hide()
        }
    }
}
