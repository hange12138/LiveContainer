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
        var id: String {
            item.id
        }
    }

    var body: some View {
        let shown = tileSize
        let radius = cornerRadius(of: shown)
        let shape = RoundedRectangle(cornerRadius: radius, style: .continuous)

        content(shown: shown, radius: radius)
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
            .scaleEffect(1 + model.folderStretch(item), anchor: .topLeading)
            .blur(radius: isResizing ? HomeWidgetDesign.resizeBlur * 0.4 : 0)
            .opacity(isLifted || isOpenFolder ? 0 : 1)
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
    private var tileSize: CGSize {
        if let liveFrame {
            let side = max(liveFrame.width, metrics.iconSize)
            return CGSize(width: side, height: side)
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
        // A tile's corners keep their look at any size, as iOS's do while a
        // folder's corner is dragged: the radius follows the tile, the large
        // one's 0.17 of its side or an icon's own, rather than jumping from
        // one to the other halfway and bowing the corners as it goes.
        let side = min(size.width, size.height)
        return side * (isLarge ? 0.17 : HomeDesign.iconCornerFraction)
    }

    /// The tile at `shown`: at rest the one tile, and while its corner is
    /// dragged the morph of the two sizes, as the old app draws it.
    @ViewBuilder
    private func content(shown: CGSize, radius: Double) -> some View {
        if let morph = model.folderMorph(item) {
            HomeFolderMorph(
                folder: folder,
                darkModeIcon: darkModeIcon,
                from: morph.from,
                to: morph.to,
                fromIsLarge: morph.fromIsLarge,
                progress: morph.progress,
                shown: morph.shown
            )
            .frame(width: shown.width, height: shown.height, alignment: .topLeading)
        } else {
            tile(shown: shown, radius: radius)
                .frame(width: shown.width, height: shown.height)
        }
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
                    .offset(x: icon.rect.minX, y: icon.rect.minY)
            }
        }
        .frame(width: shown.width, height: shown.height, alignment: .topLeading)
        .homeFolderGlass(cornerRadius: radius)
        .clipShape(.rect(cornerRadius: radius, style: .continuous))
        .accessibilityHidden(true)
    }

    /// The icons the tile draws, with their places: the quadrants of a folder
    /// of four icons or fewer, each opening its app, or three large ones and
    /// the cluster of up to four small ones that opens the folder.
    private var drawnItems: [DrawnIcon] {
        let items = folder?.items ?? []
        let geometry = HomeFolderTileGeometry(size: tileSize)

        if items.count <= 4 {
            return items.enumerated().map { index, item in
                DrawnIcon(item: item, rect: geometry.quadrant(index), opensFolder: false)
            }
        }
        var drawn = items.prefix(3).enumerated().map { index, item in
            DrawnIcon(item: item, rect: geometry.quadrant(index), opensFolder: false)
        }
        for (index, item) in items.dropFirst(3).prefix(4).enumerated() {
            drawn.append(DrawnIcon(item: item, rect: geometry.cluster(index), opensFolder: true))
        }
        return drawn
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
