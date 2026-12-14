//
//  HomeFolderResize.swift
//  LiveContainerSwiftUI
//

import CoreGraphics

/// A folder being resized by its corner handle in edit mode, as the old app
/// resized one and as iOS resizes a widget: its top left corner stays put
/// while the other corner follows the finger, and it takes the larger 2x2
/// tile once the finger has passed halfway between the two sizes. Nothing is
/// saved until it's let go.
struct HomeFolderResize: Equatable {
    let item: HomeItem
    let id: String
    /// Whether it was large when its handle was picked up.
    let originalIsLarge: Bool
    /// Its top left corner on the page, which stays where it is.
    let origin: CGPoint
    /// Its frame at its two sizes.
    let small: CGRect
    let large: CGRect
    /// Its corner radius, the same at both sizes.
    let cornerRadius: Double
    /// Where the finger first touched, on the page.
    let start: CGPoint
    /// Whether it's large as the finger has it.
    var isLarge: Bool
    /// Its frame on the page, following the finger.
    var frame: CGRect
    /// Whether it's been let go and is settling into its place.
    var isSettling = false
    /// How far the tile gives past its largest size, across and down, as a
    /// share of itself: pulled on further, it stretches that way under the
    /// finger, as a widget's does, rather than moving.
    var stretchX: Double = 0
    var stretchY: Double = 0

    init?(item: HomeItem, id: String, folder: HomeFolder, small: CGRect, large: CGRect, start: CGPoint) {
        guard small.width > 0, large.width > 0 else {
            return nil
        }
        self.item = item
        self.id = id
        self.originalIsLarge = folder.takesLargeTile
        self.origin = small.origin
        self.small = small
        self.large = large
        self.cornerRadius = min(small.width, small.height) * HomeDesign.iconCornerFraction
        self.start = start
        self.isLarge = folder.takesLargeTile
        self.frame = folder.takesLargeTile ? large : small
    }

    /// Follows the finger: the corner goes with it, kept between the two
    /// sizes' corners, and the tile turns large past halfway.
    mutating func follow(_ finger: CGPoint) {
        let half = (small.width + large.width) / 2
        // The corner goes with the finger either way it moves, so a folder
        // dragged downwards grows as one dragged sideways does.
        let overX = max(finger.x - origin.x - large.width, 0) / max(large.width, 1)
        let overY = max(finger.y - origin.y - large.height, 0) / max(large.height, 1)
        stretchX = min(overX, 0.35) * 0.5
        stretchY = min(overY, 0.35) * 0.5
        let reach = max(finger.x - origin.x, finger.y - origin.y)
        let width = min(max(reach, small.width), large.width)
        isLarge = width > half
        frame = CGRect(x: origin.x, y: origin.y,
                       width: max(width, small.width),
                       height: max(width, small.width))
    }

    /// Settles into the frame the folder takes at the size it went to.
    mutating func settle(into place: CGRect) {
        stretchX = 0
        stretchY = 0
        frame = place
        isLarge = place.width > small.width + 1
        isSettling = true
    }
}
