//
//  HomeLiftedFolderCopy.swift
//  LiveContainerSwiftUI
//

import SwiftUI

/// The dragged folder as it follows the finger, drawn at the size it had where
/// it was picked up: a large folder shows its whole tile with its quadrants and
/// cluster, a wide or tall one its places, so picking one up doesn't shrink it
/// back into an icon on the way.
struct HomeLiftedFolderCopy: View {
    /// The folder's item on the page.
    let item: HomeItem
    /// The folder, or nil while it's going away.
    let folder: HomeFolder?
    /// The shape its tile had where it was picked up.
    let shape: HomeFolderShape
    /// The tile's size on the page.
    let size: CGSize
    /// Whether the icons show in their dark versions.
    let darkModeIcon: Bool

    @State private var isRaised = false

    var body: some View {
        let items = Array((folder?.items ?? []).prefix(HomeFolder.tileIcons))
        let table = HomeFolderPlaces(shape: shape, style: folder?.layoutStyle ?? .four, tileSize: size)
        let places = table.places(count: items.count)
        // Same continuous corner the resting/resizing tile uses, including
        // the wider radius of a 2x1/1x2 tile.
        let radius = HomeFolderCorner.radius(size: size, progress: shape == .icon ? 0 : 1)

        ZStack(alignment: .topLeading) {
            Color.clear
            ForEach(Array(items.enumerated()), id: \.element.id) { index, icon in
                if places.indices.contains(index) {
                    let place = places[index]
                    HomeFolderMiniIcon(item: icon, size: place.rect.width, darkModeIcon: darkModeIcon)
                        .frame(width: place.rect.width, height: place.rect.height)
                        .offset(x: place.rect.minX, y: place.rect.minY)
                }
            }
        }
        .frame(width: size.width, height: size.height, alignment: .topLeading)
        .homeFolderGlass(cornerRadius: radius)
        .clipShape(.rect(cornerRadius: radius, style: .continuous))
        .scaleEffect(isRaised ? HomeDesign.liftedWidgetScale : 1)
        .shadow(
            color: .black.opacity(isRaised ? HomeDesign.liftedShadowOpacity : 0),
            radius: HomeDesign.liftedShadowRadius,
            y: HomeDesign.liftedShadowOffset
        )
        .accessibilityHidden(true)
        .onAppear {
            withAnimation(HomeDesign.reflow) {
                isRaised = true
            }
        }
    }
}