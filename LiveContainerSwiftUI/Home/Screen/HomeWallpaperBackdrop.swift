//
//  HomeWallpaperBackdrop.swift
//  LiveContainerSwiftUI
//

import SwiftUI
import UIKit

/// The wallpaper, drawn in the window under everything the Home Screen draws
/// rather than inside it, so a screen zooming open out of an icon — which
/// scales the Home Screen — leaves the wallpaper where it is, as iOS does.
///
/// The view it draws stays where SwiftUI puts it, out of the way; it builds
/// the layers of the wallpaper and keeps them at the bottom of the window's
/// own subviews, where nothing the Home Screen scales can move them. Should it
/// never get a window, the Home Screen draws its wallpaper itself.
struct HomeWallpaperBackdrop: UIViewRepresentable {
    /// The wallpaper's image, or nil for the plain black one.
    var image: UIImage?
    /// Its blurred version, which fades in as search comes.
    var blurredImage: UIImage?
    /// Whether a custom wallpaper dims in Dark Mode, as the wallpaper settings
    /// ask.
    var isDimmed: Bool
    /// How far search's pull down has brought its blurred look in, 0 to 1.
    var searchPresence: Double

    func makeUIView(context: Context) -> WallpaperBackdropHost {
        let host = WallpaperBackdropHost()
        host.isUserInteractionEnabled = false
        return host
    }

    func updateUIView(_ host: WallpaperBackdropHost, context: Context) {
        host.backdrop.image = image
        host.backdrop.blurredImage = blurredImage
        host.backdrop.dimming = isDimmed ? HomeDesign.wallpaperDimming : 0
        host.backdrop.searchPresence = searchPresence
        host.attach()
    }
}

/// The view SwiftUI holds, which carries the wallpaper's layers into the
/// window under the Home Screen.
final class WallpaperBackdropHost: UIView {
    /// The wallpaper's layers, which go to the bottom of the window.
    let backdrop = WallpaperBackdropView()

    /// Whether the layers have gone to the bottom of the window's subviews.
    private var isAttached = false

    override func didMoveToWindow() {
        super.didMoveToWindow()
        attach()
    }

    /// Puts the wallpaper's layers at the bottom of the window's subviews,
    /// under the root view the Home Screen draws in, and fills the window. The
    /// root view draws nothing behind its own content, so what it leaves clear
    /// shows the wallpaper.
    func attach() {
        guard let window else {
            return
        }
        if backdrop.superview !== window || window.subviews.first !== backdrop {
            isAttached = false
        }
        if !isAttached {
            window.insertSubview(backdrop, at: 0)
            isAttached = true
        }
        backdrop.frame = window.bounds
        backdrop.setNeedsLayout()
    }
}

/// The window's own picture of the wallpaper: the image filling the window,
/// the blurred one over it fading in with search, and a dimming for a custom
/// wallpaper in Dark Mode — the same layers HomeWallpaperImage draws.
final class WallpaperBackdropView: UIView {
    private let blurred = UIImageView()
    private let picture = UIImageView()
    private let dimmingLayer = UIView()

    var image: UIImage? {
        didSet {
            picture.image = image
        }
    }

    var blurredImage: UIImage? {
        didSet {
            blurred.image = blurredImage
        }
    }

    var dimming: Double = 0 {
        didSet {
            dimmingLayer.backgroundColor = UIColor.black.withAlphaComponent(dimming)
        }
    }

    var searchPresence: Double = 0 {
        didSet {
            blurred.alpha = searchPresence
        }
    }

    override init(frame: CGRect) {
        super.init(frame: frame)
        isUserInteractionEnabled = false
        backgroundColor = .black
        for view in [picture, blurred, dimmingLayer] {
            view.contentMode = .scaleAspectFill
            view.clipsToBounds = true
            view.isUserInteractionEnabled = false
            addSubview(view)
        }
        blurred.alpha = 0
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        for view in [picture, blurred, dimmingLayer] {
            view.frame = bounds
        }
    }
}
