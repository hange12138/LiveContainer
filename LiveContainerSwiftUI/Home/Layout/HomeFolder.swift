//
//  HomeFolder.swift
//  LiveContainerSwiftUI
//

import Foundation

/// A folder on the Home Screen: its name and the icons in it, in order. Like
/// iOS, folders hold apps and Settings, never other folders, and fill their
/// pages of nine from the top left with no gaps.
/// How a large folder lays its icons out on its tile, as the reference
/// video's folders switch between: four large icons, three large and a
/// cluster of small ones, or nine in three rows of three on a taller tile.
enum HomeFolderStyle: String, Codable, CaseIterable, Identifiable, Sendable {
    /// Four icons, one to a quadrant.
    case quadrants
    /// Three large icons and a 2x2 cluster of small ones, as zc 2.0 draws.
    case cluster
    /// Nine icons, three by three, on a tile of three places by three.
    case grid

    var id: String {
        rawValue
    }

    /// The places the tile takes: four for the first two styles, nine for the
    /// grid.
    var span: (columns: Int, rows: Int) {
        self == .grid ? (columns: 3, rows: 3) : (columns: 2, rows: 2)
    }
}

struct HomeFolder: Codable, Equatable, Sendable {
    /// How many icons fit on one of a folder's pages: three rows of three.
    static let iconsPerPage = 9

    /// The name under the folder's icon and above it when it opens.
    var name: String
    /// The icons in the folder.
    var items: [HomeItem]
    /// Whether it's drawn large, taking four icons' places, as the old app's
    /// 2x2 folders do. Nil in layouts saved before large folders, which are
    /// icon-sized.
    var isLarge: Bool? = nil
    /// How a large folder lays its icons out. Nil in layouts saved before the
    /// styles, which are the cluster the old app drew.
    var style: HomeFolderStyle? = nil

    /// The name a new folder gets, and one whose name was cleared.
    static var defaultName: String {
        "zc.home.folderName".loc
    }

    /// Whether the folder takes four icons' places rather than one.
    var takesLargeTile: Bool {
        isLarge ?? false
    }

    /// The style a large folder draws in, the cluster unless it was set.
    var layoutStyle: HomeFolderStyle {
        style ?? .cluster
    }

    /// The places the folder's tile takes: one as an icon, and its style's
    /// once it's large.
    var span: (columns: Int, rows: Int) {
        takesLargeTile ? layoutStyle.span : (columns: 1, rows: 1)
    }

    /// How many pages the folder's icons take, at least one.
    var pageCount: Int {
        max((items.count + Self.iconsPerPage - 1) / Self.iconsPerPage, 1)
    }
}
