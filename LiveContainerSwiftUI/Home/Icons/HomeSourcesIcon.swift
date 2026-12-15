//
//  HomeSourcesIcon.swift
//  LiveContainerSwiftUI
//

import SwiftUI

/// The Sources icon with its name under it: the same frame as Settings', so
/// the pair sits alike in the dock and on a page.
struct HomeSourcesIcon: View {
    /// Where things go on this screen, for the icon's size.
    let metrics: HomeMetrics
    /// Whether the name shows under the icon. Icons in the dock have none.
    let showsLabel: Bool
    /// Marks the icon as the place Sources zooms out of.
    let zoomSource: HomeZoomSource

    var body: some View {
        VStack(spacing: HomeDesign.labelSpacing) {
            HomeSourcesArtwork(size: metrics.iconSize, cornerRadius: metrics.iconCornerRadius)
                // Clipped here as well as inside the artwork: the zoom's
                // snapshot takes the modifier's own shape.
                .clipShape(.rect(cornerRadius: metrics.iconCornerRadius))
                .modifier(HomeIconPointerLift(cornerRadius: metrics.iconCornerRadius))
                .modifier(zoomSource)
            if showsLabel {
                HomeIconLabel(title: "nc.sources.title".loc)
            }
        }
    }
}

/// The Sources mark, drawn rather than taken from an image asset so every
/// place it shows — Home Screen, dock, folder mini and the zoom — draws the
/// same thing: a violet-to-blue tile with a stack of shelves and a down
/// arrow, the catalogue it opens.
struct HomeSourcesArtwork: View {
    /// The icon's width and height.
    let size: Double
    /// The icon's corner radius.
    let cornerRadius: Double

    @Environment(\.prefersDarkAppIcons) private var isDark

    var body: some View {
        ZStack {
            LinearGradient(
                colors: isDark
                    ? [Color(red: 0.42, green: 0.30, blue: 0.80), Color(red: 0.20, green: 0.19, blue: 0.56)]
                    : [Color(red: 0.58, green: 0.44, blue: 0.98), Color(red: 0.28, green: 0.34, blue: 0.92)],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )

            // Two shelves and an arrow into them: a source is a place apps
            // come from, so the mark is a shelf taking a delivery.
            VStack(spacing: size * 0.055) {
                ForEach(0..<2, id: \.self) { row in
                    HStack(spacing: size * 0.07) {
                        ForEach(0..<3, id: \.self) { _ in
                            RoundedRectangle(cornerRadius: size * 0.028, style: .continuous)
                                .fill(Color.white.opacity(row == 0 ? 0.95 : 0.78))
                                .frame(width: size * 0.115, height: size * 0.115)
                        }
                    }
                }
            }
            .offset(y: size * 0.10)

            Image(systemName: "arrow.down")
                .font(.system(size: size * 0.26, weight: .bold))
                .foregroundStyle(.white)
                .offset(y: -size * 0.20)
        }
        .frame(width: size, height: size)
        .clipShape(.rect(cornerRadius: cornerRadius))
        .accessibilityHidden(true)
    }
}
