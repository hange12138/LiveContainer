//
//  HomeFolderCell.swift
//  LiveContainerSwiftUI
//

import SwiftUI

/// Where a large folder's icons sit on its 2x2 tile, as the old app and zc 2.0
/// lay one out: the first three icons large in the top left, top right and
/// bottom left quadrants, and the rest small in a 2x2 cluster in the bottom
/// right. A folder of four icons or fewer fills all four quadrants instead,
/// its fourth icon where the cluster would be.
struct HomeFolderTileGeometry {
    let width: Double
    let height: Double
    /// How far in from the edges the quadrants start.
    let insetX: Double
    let insetY: Double
    /// How far apart the quadrants are.
    let spacing: Double
    /// One quadrant's side.
    let quadrant: Double
    /// The small icons of the cluster, and how far apart they are.
    let clusterMini: Double
    let clusterSpacing: Double

    init(size: CGSize) {
        width = size.width
        height = size.height
        insetX = size.width * 0.115
        insetY = size.height * 0.115
        spacing = size.width * 0.1
        quadrant = (size.width - insetX * 2 - spacing) / 2
        clusterSpacing = quadrant * 0.08
        clusterMini = (quadrant - clusterSpacing) / 2
    }

    /// The rect of the quadrant at `index`, in the tile's coordinates.
    func quadrant(_ index: Int) -> CGRect {
        CGRect(
            x: insetX + Double(index % 2) * (quadrant + spacing),
            y: insetY + Double(index / 2) * (quadrant + spacing),
            width: quadrant,
            height: quadrant
        )
    }

    /// The rect of the cluster's small icon at `index`, in the tile's
    /// coordinates.
    func cluster(_ index: Int) -> CGRect {
        CGRect(
            x: insetX + quadrant + spacing + Double(index % 2) * (clusterMini + clusterSpacing),
            y: insetY + quadrant + spacing + Double(index / 2) * (clusterMini + clusterSpacing),
            width: clusterMini,
            height: clusterMini
        )
    }
}

/// A folder drawn large, over four icons' places, as the old app draws its 2x2
/// folder: glass with its first three icons large in their quadrants and the
/// rest small in a 2x2 cluster in the bottom right, or all four quadrants
/// filled when it holds four icons or fewer. Tapping an icon in a quadrant
/// opens that app, as the App Library does; tapping the cluster, the glass or
/// the name opens the folder. In edit mode it jiggles, shows its minus badge
/// and can be dragged to a new place, or resized back to an icon by the handle
/// on its corner, the whole tile blurred while the corner follows the finger.
///
/// One view draws both sizes, so a folder's handle keeps its finger while the
/// folder shrinks back into its icon.
struct HomeFolderCell: View {
    /// The folder's item on the page.
    let item: HomeItem
    /// The folder, or nil while it's going away.
    let folder: HomeFolder?
    /// Whether it's drawn large, or is on its way there or back.
    let isLarge: Bool
    /// The tile's size on the page at its size: an icon's, or the four
    /// places' a large folder takes.
    let size: CGSize
    /// Its frame on the page as its handle drags it, or nil when it isn't
    /// being resized.
    var liveFrame: CGRect?
    /// Where things go on this screen.
    let metrics: HomeMetrics
    /// Whether this folder is being dragged. Its view stays put and hidden
    /// while a copy follows the finger, so the drag gesture on it keeps going.
    let isLifted: Bool
    /// Whether the folder is on the page showing. Only those jiggle in edit mode.
    let isOnScreen: Bool
    /// Whether the icons show in their dark versions.
    let darkModeIcon: Bool

    @Environment(HomeScreenModel.self) private var model
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @GestureState private var isHeld = false

    /// An icon the tile draws: the item, where it sits on the tile, and
    /// whether touching it opens the folder rather than the app.
    private struct DrawnIcon: Identifiable {
        let item: HomeItem
        let rect: CGRect
        let opensFolder: Bool
        /// How solid it shows: the icons a large folder has no place for fade
        /// out as it grows.
        var opacity: Double = 1
        var id: String {
            item.id
        }
    }

    var body: some View {
        let shown = tileSize
        let radius = cornerRadius(of: shown)
        let shape = RoundedRectangle(cornerRadius: radius, style: .continuous)

        content(shown: shown, radius: radius)
            // An open folder's tile steps aside for its panel, while the name
            // stays where it is under it.
            .opacity(isOpenFolder ? 0 : 1)
            .contentShape(shape)
            .contentShape(.contextMenuPreview, shape)
            .contextMenu {
                HomeIconMenu(item: item, app: nil)
            }
            .highPriorityGesture(editDrag, including: model.isEditing ? .all : .subviews)
            .onChange(of: isHeld) { wasHeld, isHeld in
                if wasHeld && !isHeld {
                    model.iconReleased(item)
                }
            }
            // The badge and the resize handle sit over the folder, outside the
            // drag gesture, so touching them isn't taken for a drag.
            .overlay(alignment: .topLeading) {
                if model.isEditing && !isLifted {
                    HomeWidgetResizeHandle(size: shown, cornerRadius: radius) { finger, start in
                        model.folderResizeChanged(item, finger: finger, start: start)
                    } onEnd: {
                        model.folderResizeEnded(item)
                    }
                    .transition(HomeWidgetResizeHandle.transition(size: shown, cornerRadius: radius))
                    // A folder's badge takes it apart, so it's always there
                    // in edit mode, as a small folder's is.
                    HomeMinusBadge(title: model.title(of: item), action: requestRemoval)
                        .position(x: HomeWidgetDesign.minusBadgeInset, y: HomeWidgetDesign.minusBadgeInset)
                }
            }
            // Under the tile, as far below it as an icon's name is, without
            // making the tile taller than its frame: the page centres a large
            // folder on the four places it takes.
            .overlay(alignment: .top) {
                HomeIconLabel(title: folder?.name ?? "")
                    .frame(width: shown.width, height: HomeDesign.labelLineHeight)
                    .offset(y: shown.height + HomeDesign.labelSpacing)
                    .accessibilityHidden(true)
            }
            .homeJiggle(
                isActive: model.isEditing && isOnScreen && !reduceMotion && !isLifted && !isResizing,
                seed: jiggleSeed
            )
            // Pulled past its largest size the tile stretches the way the
            // finger goes, as a widget's does, instead of moving.
            .scaleEffect(x: 1 + stretch.width, y: 1 + stretch.height, anchor: .topLeading)
            .opacity(isLifted ? 0 : 1)
            .animation(nil, value: isLifted)
            // A folder being opened zooms out of its tile and back into it, so
            // the tile hides and comes back at once, with no fade.
            .animation(nil, value: isOpenFolder)
            .accessibilityElement(children: .combine)
            .accessibilityLabel(model.title(of: item))
            .accessibilityHidden(isLifted)
    }

    /// The size the tile shows at: the frame following its handle while it's
    /// resized, or its size on the page.
    /// How far the tile is stretched past its size while the corner is
    /// pulled further.
    private var stretch: CGSize {
        model.folderStretch(item)
    }

    private var tileSize: CGSize {
        if let liveFrame {
            return CGSize(
                width: max(liveFrame.width, metrics.iconSize),
                height: max(liveFrame.height, metrics.iconSize)
            )
        }
        return size
    }

    /// Whether this folder's handle is being dragged, rather than the tile
    /// settling into the size it was let go at.
    private var isResizing: Bool {
        guard let resize = model.folderResize, resize.item == item else {
            return false
        }
        return !resize.isSettling
    }

    /// Whether the folder is open over the Home Screen, or zooming back into
    /// its tile, which hides meanwhile.
    private var isOpenFolder: Bool {
        guard case .folder(let id) = item, id == model.openFolderID else {
            return false
        }
        return model.isFolderShown || model.drag == nil
    }

    /// The corner radius of a tile `size`: an icon's for an icon-sized one, and
    /// the old app's 0.17 of the side once it's large.
    private func cornerRadius(of size: CGSize) -> Double {
        // The radius follows the size the corner has the tile at, from an
        // icon's own share of its side to the large tile's 0.17, so the
        // corners keep their look all the way rather than jumping halfway.
        let side = min(size.width, size.height)
        let small = HomeDesign.iconCornerFraction
        return side * (small + (0.17 - small) * largeProgress)
    }

    /// How far the tile is from an icon to the shape it takes: 0 at the icon,
    /// 1 once it has grown into that shape, and the share between while its
    /// corner is dragged.
    private var largeProgress: Double {
        let shown = model.folderShapeProgress(item)
        return shown.shape == .icon ? 0 : shown.progress
    }

    /// The tile at `shown`: at rest the one tile, and while its corner is
    /// dragged the morph of the two sizes, as the old app draws it.
    @ViewBuilder
    private func content(shown: CGSize, radius: Double) -> some View {
        // One tile drawn at the size the corner has it, so its icons and its
        // glass grow and shrink with it as the finger drags, as the folder in
        // the reference video does, rather than trading two fixed faces.
        tile(shown: shown, radius: radius)
            .frame(width: shown.width, height: shown.height)
    }

    /// The glass with its icons on it. Each icon opens its own app; the glass
    /// behind them, and the cluster, open the folder.
    private func tile(shown: CGSize, radius: Double) -> some View {
        let drawn = drawnItems

        return ZStack(alignment: .topLeading) {
            // The glass itself takes the taps no icon covers, and opens the
            // folder.
            Color.clear
                .contentShape(.rect)
                .onTapGesture(perform: openFolder)
                .frame(width: shown.width, height: shown.height)

            ForEach(drawn) { icon in
                artwork(icon.item, size: icon.rect.width)
                    .frame(width: icon.rect.width, height: icon.rect.height)
                    .contentShape(.rect)
                    .onTapGesture {
                        if icon.opensFolder {
                            openFolder()
                        } else {
                            openApp(icon.item)
                        }
                    }
                    .opacity(icon.opacity)
                    .offset(x: icon.rect.minX, y: icon.rect.minY)
                    // Each icon springs to the place it takes at the size the
                    // tile has, as a folder's icons do when it opens or
                    // closes, rather than being dragged along by the finger.
                    .animation(HomeWidgetDesign.folderResizeTracking, value: icon.rect)
            }
        }
        .frame(width: shown.width, height: shown.height, alignment: .topLeading)
        .homeFolderGlass(cornerRadius: radius)
        .clipShape(.rect(cornerRadius: radius, style: .continuous))
        .accessibilityHidden(true)
    }

    /// The icons the tile draws, with the places they take at the shape it's
    /// at: an icon's three by three grid while it's small, as its icon shows
    /// them, and the places of a wide, tall or large tile once it has grown.
    /// In between each icon moves from its place in the icon to its place on
    /// the tile as the corner is dragged, so the folder's icons rearrange as
    /// it grows and shrinks.
    private var drawnItems: [DrawnIcon] {
        let items = Array((folder?.items ?? []).prefix(HomeFolder.iconsPerPage))
        guard !items.isEmpty else {
            return []
        }
        let shown = model.folderShapeProgress(item)
        let progress = shown.shape == .icon ? 0 : shown.progress
        let side = min(tileSize.width, tileSize.height)
        let small = smallRects(in: side)
        let spots = places(of: shown.shape, count: items.count)
        var drawn: [DrawnIcon] = []

        for (index, item) in items.enumerated() {
            let from = small.indices.contains(index) ? small[index] : (spots.last?.rect ?? .zero)
            if spots.indices.contains(index) {
                let place = spots[index]
                drawn.append(DrawnIcon(
                    item: item,
                    rect: mix(from, place.rect, progress),
                    opensFolder: place.opensFolder,
                    opacity: 1
                ))
            } else {
                // A place the tile has no room for fades away as it grows,
                // and comes back as it shrinks.
                drawn.append(DrawnIcon(
                    item: item,
                    rect: from,
                    opensFolder: true,
                    opacity: max(1 - progress * 1.6, 0)
                ))
            }
        }
        return drawn
    }

    /// Where an icon sits on its way from `from` to `to`, `progress` of the
    /// way along.
    private func mix(_ from: CGRect, _ to: CGRect, _ progress: Double) -> CGRect {
        CGRect(
            x: from.minX + (to.minX - from.minX) * progress,
            y: from.minY + (to.minY - from.minY) * progress,
            width: from.width + (to.width - from.width) * progress,
            height: from.height + (to.height - from.height) * progress
        )
    }

    /// A place one of the folder's icons takes on the tile.
    private struct Place {
        let rect: CGRect
        /// Whether tapping it opens the folder rather than its app: the small
        /// ones in a cluster show what the tile has no room for.
        let opensFolder: Bool
    }

    /// The places the folder's icons take on a tile of `shape`, in order, as
    /// many as it shows: an icon draws its own grid and has none here, a wide
    /// or tall tile shows two, and the large one four or nine.
    private func places(of shape: HomeFolderShape, count: Int) -> [Place] {
        let style = folder?.layoutStyle ?? .four
        switch shape {
        case .icon:
            return []
        case .wide, .tall:
            let cells = twoPlaceCells(of: shape)
            guard cells.count == 2 else {
                return []
            }
            if count <= 2 {
                return cells.prefix(max(count, 1)).map { Place(rect: $0, opensFolder: false) }
            }
            // The first icon keeps the first place and the rest share the
            // second as a cluster, as a large folder's fourth place does.
            var drawn = [Place(rect: cells[0], opensFolder: false)]
            for index in 0..<min(count - 1, 4) {
                drawn.append(Place(rect: clusterRect(in: cells[1], index: index), opensFolder: true))
            }
            return drawn
        case .large:
            if style == .nine {
                let cells = gridRects(in: min(tileSize.width, tileSize.height))
                guard cells.count == 9 else {
                    return []
                }
                if count <= 9 {
                    return cells.prefix(max(count, 1)).map { Place(rect: $0, opensFolder: false) }
                }
                // The ninth place holds the icons past the first eight.
                var drawn = Array(cells.prefix(8)).map { Place(rect: $0, opensFolder: false) }
                for index in 0..<min(count - 8, 4) {
                    drawn.append(Place(rect: clusterRect(in: cells[8], index: index), opensFolder: true))
                }
                return drawn
            }
            let geometry = HomeFolderTileGeometry(size: tileSize)
            if count <= 4 {
                return (0..<max(count, 1)).map { Place(rect: geometry.quadrant(min($0, 3)), opensFolder: false) }
            }
            var drawn = (0..<3).map { Place(rect: geometry.quadrant($0), opensFolder: false) }
            for index in 0..<min(count - 3, 4) {
                drawn.append(Place(rect: clusterRect(in: geometry.quadrant(3), index: index), opensFolder: true))
            }
            return drawn
        }
    }

    /// The two places across or down of a wide or tall tile, each an icon's
    /// own size as far as the tile has room for one.
    private func twoPlaceCells(of shape: HomeFolderShape) -> [CGRect] {
        let span = shape.span
        let width = tileSize.width
        let height = tileSize.height
        let inset = min(width, height) * 0.115
        let gap = min(width, height) * 0.1
        let cellWidth = (width - inset * 2 - gap * Double(span.columns - 1)) / Double(max(span.columns, 1))
        let cellHeight = (height - inset * 2 - gap * Double(span.rows - 1)) / Double(max(span.rows, 1))
        let side = min(cellWidth, cellHeight)
        var cells: [CGRect] = []
        for index in 0..<(span.columns * span.rows) {
            let column = Double(index % span.columns)
            let row = Double(index / span.columns)
            let cell = CGRect(
                x: inset + column * (cellWidth + gap),
                y: inset + row * (cellHeight + gap),
                width: cellWidth,
                height: cellHeight
            )
            cells.append(CGRect(
                x: cell.midX - side / 2,
                y: cell.midY - side / 2,
                width: side,
                height: side
            ))
        }
        return cells
    }

    /// The places a folder's icons take in the glass of its icon, three by
    /// three from the top left, kept to the tile's current `side`.
    private func smallRects(in side: Double) -> [CGRect] {
        let (mini68, gap68) = HomeDesign.folderMini(iconSize: 68)
        let mini = side * (mini68 / 68)
        let gap = side * (gap68 / 68)
        let columns = max(HomeFolderMetrics.columns, 1)
        let total = mini * Double(columns) + gap * Double(columns - 1)
        let origin = (side - total) / 2
        var rects: [CGRect] = []
        for index in 0..<(columns * columns) {
            let column = Double(index % columns)
            let row = Double(index / columns)
            rects.append(CGRect(
                x: origin + column * (mini + gap),
                y: origin + row * (mini + gap),
                width: mini,
                height: mini
            ))
        }
        return rects
    }

    /// Where the icon `index` of a cluster goes inside `cell`: two by two from
    /// its top left, as the old app's clusters do.
    private func clusterRect(in cell: CGRect, index: Int) -> CGRect {
        let spacing = cell.width * 0.08
        let mini = (cell.width - spacing) / 2
        let slot = index % 4
        return CGRect(
            x: cell.minX + Double(slot % 2) * (mini + spacing),
            y: cell.minY + Double(slot / 2) * (mini + spacing),
            width: mini,
            height: mini
        )
    }

    /// The places nine icons take on a large tile, three by three from the
    /// top left, as the reference video's nine-icon folders lay them out.
    private func gridRects(in side: Double) -> [CGRect] {
        let inset = side * 0.085
        let gap = side * 0.05
        let cell = (side - inset * 2 - gap * 2) / 3
        var rects: [CGRect] = []
        for index in 0..<9 {
            let column = Double(index % 3)
            let row = Double(index / 3)
            rects.append(CGRect(
                x: inset + column * (cell + gap),
                y: inset + row * (cell + gap),
                width: cell,
                height: cell
            ))
        }
        return rects
    }

    @ViewBuilder
    private func artwork(_ item: HomeItem, size: Double) -> some View {
        HomeFolderMiniIcon(item: item, size: size, darkModeIcon: darkModeIcon)
    }

    /// A number that stays the same for this folder, so it always jiggles its
    /// own way.
    private var jiggleSeed: Int {
        item.id.unicodeScalars.reduce(0) { ($0 &* 31 &+ Int($1.value)) & 0xFFFF }
    }

    /// Holding the folder in edit mode for a moment picks it up; moving the
    /// finger then drags it, as an icon's cell does.
    private var editDrag: some Gesture {
        LongPressGesture(minimumDuration: HomeDesign.pickUpDelay, maximumDistance: 10)
            .sequenced(before: DragGesture(minimumDistance: 0, coordinateSpace: .named(HomeDesign.coordinateSpace)))
            .updating($isHeld) { value, isHeld, _ in
                if case .second(true, _) = value {
                    isHeld = true
                }
            }
            .onChanged { value in
                guard case .second(true, let drag?) = value else {
                    return
                }
                model.dragChanged(item, finger: drag.location, start: drag.startLocation)
            }
    }

    /// Opens the app behind one of the folder's icons, as the App Library opens
    /// one from a category.
    private func openApp(_ item: HomeItem) {
        guard model.drag == nil, !isResizing else {
            return
        }
        model.open(item)
    }

    private func openFolder() {
        guard model.drag == nil, !isResizing else {
            return
        }
        if case .folder(let id) = item {
            model.openFolder(id)
        }
    }

    private func requestRemoval() {
        model.requestRemoval(of: item)
    }
}
