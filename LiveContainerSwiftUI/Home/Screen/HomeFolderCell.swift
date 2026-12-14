//
//  HomeFolderCell.swift
//  LiveContainerSwiftUI
//

import SwiftUI

/// A folder on a page, at the size it takes: icon-sized with its first nine
/// icons small in a 3x3 grid, or drawn large over four icons' places as the
/// old app draws one — the first three icons large in their quadrants and the
/// rest small in a 2x2 cluster in the bottom right. A tap opens the folder; a
/// long press lifts it with its menu, and in edit mode it jiggles, shows its
/// minus badge, can be dragged to a new place, and can be resized by the
/// handle on its corner, its content blurred while the corner follows the
/// finger.
///
/// One view draws both sizes, so a folder's handle keeps its finger while the
/// folder grows past halfway into its large tile.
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

    var body: some View {
        let shown = tileSize
        let radius = cornerRadius(of: shown)

        Button(action: open) {
            content(shown: shown, radius: radius)
                .contentShape(.rect)
        }
        .buttonStyle(HomeIconButtonStyle())
        .accessibilityLabel(model.title(of: item))
        .contentShape(.contextMenuPreview, RoundedRectangle(cornerRadius: radius, style: .continuous))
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
        // drag gesture, so touching them isn't taken for the start of a drag.
        .overlay(alignment: .topLeading) {
            if model.isEditing && !isLifted {
                HomeWidgetResizeHandle(size: shown, cornerRadius: radius) { finger, start in
                    model.folderResizeChanged(item, finger: finger, start: start)
                } onEnd: {
                    model.folderResizeEnded(item)
                }
                .transition(HomeWidgetResizeHandle.transition(size: shown, cornerRadius: radius))
                HomeMinusBadge(title: model.title(of: item), action: requestRemoval)
                    .position(x: HomeWidgetDesign.minusBadgeInset, y: HomeWidgetDesign.minusBadgeInset)
            }
        }
        .homeJiggle(
            isActive: model.isEditing && isOnScreen && !reduceMotion && !isLifted && !isResizing,
            seed: jiggleSeed
        )
        .opacity(isLifted || isOpenFolder ? 0 : 1)
        .animation(nil, value: isLifted)
        // A folder being opened zooms out of its tile and back into it, so the
        // tile hides and comes back at once, with no fade.
        .animation(nil, value: isOpenFolder)
        .accessibilityElement(children: .combine)
        .accessibilityHidden(isLifted)
    }

    /// The size the tile shows at: the frame following its handle while it's
    /// resized, or its size on the page.
    private var tileSize: CGSize {
        if let liveFrame {
            return CGSize(width: max(liveFrame.width, metrics.iconSize), height: max(liveFrame.width, metrics.iconSize))
        }
        if isLarge {
            return size
        }
        return CGSize(width: metrics.iconSize, height: metrics.iconSize)
    }

    /// Whether this folder's handle is being dragged.
    private var isResizing: Bool {
        model.folderResize?.item == item
    }

    /// Whether the folder is open over the Home Screen, or zooming back into
    /// its tile, which hides meanwhile.
    private var isOpenFolder: Bool {
        guard case .folder(let id) = item, id == model.openFolderID else {
            return false
        }
        return model.isFolderShown || model.drag == nil
    }

    /// The corner radius of a tile `size`: an icon's for an icon-sized one,
    /// and the old app's 0.17 of the side once it's large.
    private func cornerRadius(of size: CGSize) -> Double {
        let side = min(size.width, size.height)
        if side > metrics.iconSize + 1 {
            return side * 0.17
        }
        return metrics.iconCornerRadius
    }

    /// The tile at `shown`, its icons blurred while its corner is dragged,
    /// with its name under it as iOS labels a folder.
    private func content(shown: CGSize, radius: Double) -> some View {
        let items = folder?.items ?? []
        return ZStack(alignment: .topLeading) {
            Group {
                if isLarge || shown.width > metrics.iconSize + 1 {
                    largeTile(items: items, size: shown)
                } else {
                    smallTile(items: items, size: shown)
                }
            }
            .frame(width: shown.width, height: shown.height)
            .blur(radius: isResizing ? HomeWidgetDesign.resizeBlur : 0)
            .homeFolderGlass(cornerRadius: radius)
            .clipShape(.rect(cornerRadius: radius, style: .continuous))
        }
        .frame(width: shown.width, height: shown.height, alignment: .topLeading)
        .overlay(alignment: .top) {
            HomeIconLabel(title: folder?.name ?? "")
                .frame(width: shown.width, height: HomeDesign.labelLineHeight)
                .offset(y: shown.height + HomeDesign.labelSpacing)
                .accessibilityHidden(true)
        }
    }

    /// An icon-sized tile: its first nine icons small in a 3x3 grid from the
    /// top left, as iOS draws a folder's icon.
    private func smallTile(items: [HomeItem], size: CGSize) -> some View {
        let (mini, gap) = HomeDesign.folderMini(iconSize: size.width)
        let columns = HomeFolderMetrics.columns
        let shown = Array(items.prefix(HomeFolder.iconsPerPage))

        return VStack(spacing: gap) {
            ForEach(0..<columns, id: \.self) { row in
                HStack(spacing: gap) {
                    ForEach(0..<columns, id: \.self) { column in
                        let index = row * columns + column
                        HomeFolderMiniIcon(item: index < shown.count ? shown[index] : nil,
                                           size: mini,
                                           darkModeIcon: darkModeIcon)
                    }
                }
            }
        }
        .frame(width: size.width, height: size.height)
    }

    /// The large tile as the App Library draws a category: its first three
    /// icons large in their quadrants, the rest small in a 2x2 cluster in the
    /// bottom right, as the old app lays a 2x2 folder out.
    private func largeTile(items: [HomeItem], size: CGSize) -> some View {
        let insetX = size.width * 0.115
        let insetY = size.height * 0.115
        let spacing = size.width * 0.1
        let quadrant = (size.width - insetX * 2 - spacing) / 2
        let clusterSpacing = quadrant * 0.08
        let clusterMini = (quadrant - clusterSpacing) / 2
        let shown = Array(items.prefix(7))

        return VStack(spacing: spacing) {
            HStack(spacing: spacing) {
                artwork(shown, at: 0, size: quadrant)
                artwork(shown, at: 1, size: quadrant)
            }
            HStack(spacing: spacing) {
                artwork(shown, at: 2, size: quadrant)
                VStack(spacing: clusterSpacing) {
                    HStack(spacing: clusterSpacing) {
                        artwork(shown, at: 3, size: clusterMini)
                        artwork(shown, at: 4, size: clusterMini)
                    }
                    HStack(spacing: clusterSpacing) {
                        artwork(shown, at: 5, size: clusterMini)
                        artwork(shown, at: 6, size: clusterMini)
                    }
                }
                .frame(width: quadrant, height: quadrant)
            }
        }
        .padding(.horizontal, insetX)
        .padding(.vertical, insetY)
        .frame(width: size.width, height: size.height)
    }

    @ViewBuilder
    private func artwork(_ items: [HomeItem], at index: Int, size: Double) -> some View {
        if index < items.count {
            HomeFolderMiniIcon(item: items[index], size: size, darkModeIcon: darkModeIcon)
        } else {
            Color.clear
                .frame(width: size, height: size)
        }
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

    private func open() {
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
