//
//  HomeFolderFace.swift
//  LiveContainerSwiftUI
//

import SwiftUI

/// What a folder's tile shows at one size: its glass and its icons. A folder
/// icon holds its first nine icons small, three by three from the top left,
/// as iOS draws one; a large folder holds its first three large in their
/// quadrants and the rest small in the bottom right cluster, or four quadrants
/// filled when it holds four icons or fewer.
struct HomeFolderFace: View {
    /// The folder, or nil while it's going away.
    let folder: HomeFolder?
    /// The tile's size, which its icons are laid out for.
    let size: CGSize
    /// Whether it's the large tile rather than an icon's.
    let isLarge: Bool
    /// Whether the apps' icons show in their dark versions.
    let darkModeIcon: Bool
    /// Whether it draws its own glass. A morph that draws one glass layer
    /// under two faces turns theirs off.
    var showsGlass = true

    var body: some View {
        ZStack(alignment: .topLeading) {
            ForEach(drawn) { icon in
                HomeFolderMiniIcon(item: icon.item, size: icon.size, darkModeIcon: darkModeIcon)
                    .frame(width: icon.size, height: icon.size)
                    .offset(x: icon.rect.minX, y: icon.rect.minY)
            }
        }
        .frame(width: size.width, height: size.height, alignment: .topLeading)
        .modifier(HomeFolderFaceGlass(cornerRadius: cornerRadius, showsGlass: showsGlass))
        .accessibilityHidden(true)
    }

    /// The corner radius of the tile: an icon's, and the old app's 0.17 of the
    /// side once it's large.
    var cornerRadius: Double {
        let side = min(size.width, size.height)
        return isLarge ? side * 0.17 : side * HomeDesign.iconCornerFraction
    }

    /// An icon the face draws, and where.
    private struct DrawnIcon: Identifiable {
        let item: HomeItem
        let rect: CGRect
        var size: Double {
            rect.width
        }
        var id: String {
            item.id
        }
    }

    private var drawn: [DrawnIcon] {
        let items = folder?.items ?? []
        guard !items.isEmpty else {
            return []
        }
        if !isLarge {
            // Nine small ones, three by three from the top left.
            let (mini, gap) = HomeDesign.folderMini(iconSize: size.width)
            let columns = HomeFolderMetrics.columns
            let grid = Double(columns) * mini + Double(columns - 1) * gap
            let inset = (size.width - grid) / 2
            return items.prefix(columns * columns).enumerated().map { index, item in
                let column = Double(index % columns)
                let row = Double(index / columns)
                return DrawnIcon(
                    item: item,
                    rect: CGRect(
                        x: inset + column * (mini + gap),
                        y: inset + row * (mini + gap),
                        width: mini,
                        height: mini
                    )
                )
            }
        }
        let geometry = HomeFolderTileGeometry(size: size)
        if items.count <= 4 {
            return items.enumerated().map { index, item in
                DrawnIcon(item: item, rect: geometry.quadrant(index))
            }
        }
        var drawn = items.prefix(3).enumerated().map { index, item in
            DrawnIcon(item: item, rect: geometry.quadrant(index))
        }
        for (index, item) in items.dropFirst(3).prefix(4).enumerated() {
            drawn.append(DrawnIcon(item: item, rect: geometry.cluster(index)))
        }
        return drawn
    }
}

/// A face's glass, or nothing while a morph draws the one glass layer itself.
private struct HomeFolderFaceGlass: ViewModifier {
    let cornerRadius: Double
    let showsGlass: Bool

    func body(content: Content) -> some View {
        if showsGlass {
            content
                .homeFolderGlass(cornerRadius: cornerRadius)
                .clipShape(.rect(cornerRadius: cornerRadius, style: .continuous))
        } else {
            content
        }
    }
}

/// A folder's tile while its corner is dragged, as the old app morphs one: the
/// face it was picked up at laid out at its own size, the face it's going to
/// laid out at the other size and stretched over it, fading in as the corner
/// travels, both blurred and both under one glass layer that isn't re-clipped
/// every frame — which is what used to paint the tile black mid-resize. The
/// whole stack reaches the live size by a scale alone, so it springs with the
/// finger.
struct HomeFolderMorph: View {
    let folder: HomeFolder?
    let darkModeIcon: Bool
    /// The face it's coming from, at the size it was picked up at, and the one
    /// it's going to.
    let from: CGSize
    let to: CGSize
    /// Whether the face it's coming from is the large one.
    let fromIsLarge: Bool
    /// How far the corner has come to the size it's going to, 0 to 1.
    let progress: Double
    /// The size it shows at now.
    let shown: CGSize

    var body: some View {
        let scale = max(shown.width / max(from.width, 1), 0.01)
        let radius = min(from.width, from.height) * (fromIsLarge ? 0.17 : HomeDesign.iconCornerFraction)

        ZStack(alignment: .topLeading) {
            Color.clear
                .frame(width: from.width, height: from.height)
                // One glass layer, at its own radius, stretched with the rest,
                // as the old app draws it.
                .homeFolderGlass(cornerRadius: radius / scale)
            HomeFolderFace(folder: folder, size: from, isLarge: fromIsLarge, darkModeIcon: darkModeIcon, showsGlass: false)
                .blur(radius: HomeWidgetDesign.resizeBlur * progress, opaque: true)
            HomeFolderFace(folder: folder, size: to, isLarge: !fromIsLarge, darkModeIcon: darkModeIcon, showsGlass: false)
                .scaleEffect(
                    x: from.width / max(to.width, 1),
                    y: from.height / max(to.height, 1),
                    anchor: .topLeading
                )
                .blur(radius: HomeWidgetDesign.resizeBlur * (1 - progress), opaque: true)
                .opacity(progress)
        }
        .frame(width: from.width, height: from.height, alignment: .topLeading)
        .scaleEffect(scale, anchor: .topLeading)
        .frame(width: shown.width, height: shown.height, alignment: .topLeading)
    }
}
