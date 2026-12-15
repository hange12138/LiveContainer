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
    /// The photo on show, which the window's view is sized from.
    private var image: UIImage?

    private init() {}

    /// Puts the wallpaper at the bottom of `window`, under its root view.
    @discardableResult
    func show(on window: UIWindow, image: UIImage?) -> Bool {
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
        self.image = image
        if view.frame != window.bounds {
            view.frame = window.bounds
        }
        if view.image !== image {
            view.image = image
        }
        return true
    }

    /// Whether the wallpaper fills `window` now, which it only does once the
    /// window has space to lay it out in.
    func isUp(in window: UIWindow) -> Bool {
        guard let imageView, imageView.superview === window, imageView.bounds.width > 0 else {
            return false
        }
        return imageView.image != nil || image == nil
    }

    /// Takes the wallpaper out of the window, for when the Home Screen is gone.
    func hide() {
        imageView?.removeFromSuperview()
        imageView = nil
        window = nil
        image = nil
    }
}

/// Wires the wallpaper's view to the window the Home Screen is in. The Home
/// Screen draws only what goes over the wallpaper (see HomeWallpaperOverlay),
/// so nothing it draws is scaled with the zoom when a screen opens.
struct HomeWallpaperLayerHost: UIViewRepresentable {
    /// The photo to show. Read in the view's body, from the store, so a photo
    /// picked or loaded after the Home Screen opened still comes through:
    /// what a representable reads in `updateUIView` doesn't draw it again.
    let image: UIImage?
    /// Says whether the wallpaper is up in the window, which the Home Screen
    /// draws in full itself until it is, so the wallpaper is never missing.
    var isUp: (Bool) -> Void

    func makeUIView(context: Context) -> UIView {
        let view = UIView()
        view.isUserInteractionEnabled = false
        view.backgroundColor = .clear
        return view
    }

    func updateUIView(_ view: UIView, context: Context) {
        let image = image
        // The window is only known once the view is in it, which is after the
        // pass that made it.
        DispatchQueue.main.async {
            guard let window = view.window else {
                isUp(false)
                return
            }
            // The window's own view is transparent where the Home Screen
            // shows, so what's under it is seen.
            window.rootViewController?.view.backgroundColor = .clear
            HomeWallpaperLayer.shared.show(on: window, image: image)
            isUp(HomeWallpaperLayer.shared.isUp(in: window))
        }
    }

    static func dismantleUIView(_ view: UIView, coordinator: ()) {
        Task { @MainActor in
            HomeWallpaperLayer.shared.hide()
        }
    }
}
