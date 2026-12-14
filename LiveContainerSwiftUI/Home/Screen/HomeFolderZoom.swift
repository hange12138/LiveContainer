//
//  HomeFolderZoom.swift
//  LiveContainerSwiftUI
//

import SwiftUI

/// The icons of an open folder's page showing, while the folder zooms out of
/// its icon or back into it, as on iOS: each grows from its small place on
/// the folder's icon to its place on the panel, or shrinks back, and its name
/// fades in or out. It draws icons only, without their buttons and gestures;
/// the panel's own icons take over in the same places once the folder is
/// out, and hand back to these as it closes.
struct HomeFolderZoom: View {
    /// The icons of the folder's page showing, at most nine.
    let items: [HomeItem]
    /// The folder's icon on screen, where the icons come from and go back to.
    let iconFrame: CGRect
    /// Whether the icons are out on the panel, rather than small on the icon.
    let isOut: Bool
    /// Where things go on this screen.
    let metrics: HomeMetrics
    /// Where things go in the open folder.
    let folderMetrics: HomeFolderMetrics
    /// Whether the folder's tile is the large one, whose icons start from the
    /// quadrants and the cluster rather than a 3x3 grid.
    var isLargeFolder = false

    @Environment(HomeScreenModel.self) private var model
    @Environment(\.prefersDarkAppIcons) private var darkModeIcon

    var body: some View {
        let miniScale = startScale

        ZStack(alignment: .topLeading) {
            ForEach(Array(items.enumerated()), id: \.element.id) { index, item in
                let center = isOut ? folderMetrics.iconCenter(at: index) : startCenter(at: index)
                VStack(spacing: HomeDesign.labelSpacing) {
                    HomeIconContent(item: item, app: app(for: item), metrics: metrics, showsLabel: false, darkModeIcon: darkModeIcon)
                    HomeIconLabel(title: model.title(of: item))
                        .opacity(isOut ? 1 : 0)
                }
                .frame(width: metrics.cellWidth, height: metrics.cellHeight, alignment: .top)
                .scaleEffect(isOut ? 1 : miniScale, anchor: iconAnchor)
                // The icon being dragged keeps its place, empty: its copy is
                // under the finger.
                .opacity(item == model.drag?.item ? 0 : 1)
                // Laid out like an icon with its name, so its center sits below
                // the icon's, as the panel's icons do.
                .position(x: center.x, y: center.y - metrics.iconSize / 2 + metrics.cellHeight / 2)
            }
        }
        .frame(width: metrics.size.width, height: metrics.size.height, alignment: .topLeading)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    /// The icon's center in its view, which it grows and shrinks around.
    private var iconAnchor: UnitPoint {
        UnitPoint(x: 0.5, y: metrics.iconSize / 2 / metrics.cellHeight)
    }

    /// How small an icon starts on the tile it comes from.
    private var startScale: Double {
        startRect(at: 0).width / metrics.iconSize
    }

    /// Where an icon starts on the folder's tile, in its own coordinates: a
    /// small icon's place in the 3x3 grid of an icon-sized folder, or the
    /// quadrant or cluster place of a large one, as the old app starts them.
    private func startRect(at index: Int) -> CGRect {
        if isLargeFolder {
            let geometry = HomeFolderTileGeometry(size: iconFrame.size)
            if items.count <= 4 {
                return geometry.quadrant(index)
            }
            return index < 3 ? geometry.quadrant(index) : geometry.cluster(index - 3)
        }
        let (mini, gap) = HomeDesign.folderMini(iconSize: iconFrame.width)
        let columns = HomeFolderMetrics.columns
        let grid = Double(columns) * mini + Double(columns - 1) * gap
        let inset = (iconFrame.width - grid) / 2
        let column = Double(index % columns)
        let row = Double(index / columns)
        return CGRect(
            x: inset + column * (mini + gap),
            y: inset + row * (mini + gap),
            width: mini,
            height: mini
        )
    }

    /// The center of an icon's starting place on the folder's tile, on screen.
    private func startCenter(at index: Int) -> CGPoint {
        let rect = startRect(at: index)
        return CGPoint(x: iconFrame.minX + rect.midX, y: iconFrame.minY + rect.midY)
    }

    private func app(for item: HomeItem) -> LCAppModel? {
        guard case .app(let key) = item else {
            return nil
        }
        return model.apps[key]
    }
}
