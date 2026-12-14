//
//  HomeFolderIcon.swift
//  LiveContainerSwiftUI
//

import SwiftUI

/// A folder's icon, as iOS draws it: glass the size of an app icon,
/// holding its first nine icons small, three by three from the top left,
/// with its name under it unless it is in the dock.
struct HomeFolderIcon: View {
    /// The folder, or nil while it's going away.
    let folder: HomeFolder?
    /// Where things go on this screen, for the icon's size.
    let metrics: HomeMetrics
    /// Whether the name shows under the icon.
    let showsLabel: Bool
    /// Whether the apps' icons show in their dark versions.
    let darkModeIcon: Bool
    /// How it morphs while its corner is dragged, or nil at rest.
    var morph: HomeScreenModel.HomeFolderMorphState?

    var body: some View {
        VStack(spacing: HomeDesign.labelSpacing) {
            // A folder's corner drags it up to its large tile: the tile
            // morphs over the icons around it, past the icon's own frame.
            tile
                .opacity(morph == nil ? 1 : 0)
                .overlay(alignment: .topLeading) {
                    if let morph {
                        HomeFolderMorph(
                            folder: folder,
                            darkModeIcon: darkModeIcon,
                            from: morph.from,
                            to: morph.to,
                            fromIsLarge: morph.fromIsLarge,
                            progress: morph.progress,
                            shown: morph.shown
                        )
                        .frame(width: morph.shown.width, height: morph.shown.height, alignment: .topLeading)
                    }
                }
            if showsLabel {
                HomeIconLabel(title: folder?.name ?? "")
            }
        }
    }

    /// The glass with the small icons on it, in a grid as wide as it is
    /// tall, centered on the glass.
    private var tile: some View {
        let (mini, gap) = HomeDesign.folderMini(iconSize: metrics.iconSize)
        let items = Array((folder?.items ?? []).prefix(HomeFolder.iconsPerPage))
        let columns = HomeFolderMetrics.columns

        return VStack(spacing: gap) {
            ForEach(0..<columns, id: \.self) { row in
                HStack(spacing: gap) {
                    ForEach(0..<columns, id: \.self) { column in
                        let index = row * columns + column
                        HomeFolderMiniIcon(item: index < items.count ? items[index] : nil, size: mini, darkModeIcon: darkModeIcon)
                    }
                }
            }
        }
        .frame(width: metrics.iconSize, height: metrics.iconSize)
        .homeFolderGlass(cornerRadius: metrics.iconCornerRadius)
        .accessibilityHidden(true)
    }
}
