//
//  LCHomeLayout.swift
//  LiveContainerSwiftUI
//
//  The home screen's own arrangement (2026-12-12, after
//  zContainer / iOS): the order icons sit in, the
//  folders they are grouped into, and what the Dock
//  holds, kept apart from the app sort order so
//  dragging an icon around in edit mode sticks. An app
//  is named by its relativeBundlePath — the folder its
//  bundle lives in, stable across launches and unique
//  per installed copy (the same bundle ID installed
//  twice has two paths). Settings is an item like any
//  other, so it can be dragged out of the Dock onto
//  the desktop and back without ever being lost; it
//  starts in the Dock, as in old zc's HomeLayout
//  (dock: [.settings]). Empty slots exist only to
//  hold a page break the user made by dragging an
//  icon to a new page past the last one. The whole
//  layout is one Codable value in the app group's
//  defaults, so it survives relaunches and is shared
//  with the extensions like the other home settings.
//

import Combine
import CoreGraphics
import Foundation

/// One folder on the home screen: its name and the
/// members in it, in the order they show inside the
/// folder. A member is an app (named by its
/// relativeBundlePath) or Settings, which stands in
/// the list under a sentinel no bundle path can take
/// (paths carry no colon): Settings folds into a
/// folder like any app, and the one list keeps its
/// place among the apps. Layouts saved before
/// Settings could join a folder decode unchanged —
/// they simply hold no sentinel.
struct LCHomeFolder: Codable, Equatable, Identifiable {
    /// Settings' member id inside a folder.
    static let settingsMemberID = "lc-home:settings"

    var id: String
    var name: String
    var appIDs: [String]

    var hasSettings: Bool {
        appIDs.contains(Self.settingsMemberID)
    }

    /// The real apps among the members.
    var realAppIDs: [String] {
        appIDs.filter { $0 != Self.settingsMemberID }
    }

    /// The desktop item one member stands as when it
    /// leaves the folder.
    static func memberItem(_ memberID: String) -> LCHomeLayoutItem {
        memberID == settingsMemberID ? .settings : .app(memberID)
    }
    /// 1 for a plain icon-sized tile, 2 for the
    /// 2x2 large folder (edit mode's corner drag,
    /// as zc's widget resize). Layouts saved before
    /// large folders have no size and decode as 1.
    var size: Int = 1

    private enum CodingKeys: String, CodingKey {
        case id, name, appIDs, size
    }

    init(id: String, name: String, appIDs: [String], size: Int = 1) {
        self.id = id
        self.name = name
        self.appIDs = appIDs
        self.size = size
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        id = try container.decode(String.self, forKey: .id)
        name = try container.decode(String.self, forKey: .name)
        appIDs = try container.decode([String].self, forKey: .appIDs)
        size = try container.decodeIfPresent(Int.self, forKey: .size) ?? 1
    }
}

/// One home-screen widget (old zc's clock and
/// calendar): a kind and a size level -- 2 small
/// (2x2), 3 medium (4x2), 4 large (4x4), old zc's
/// HomeWidgetSize. Widgets stand on the desktop like
/// folders -- dragged, removed with the minus
/// badge, resized from the corner in edit mode --
/// but hold no apps and never enter the Dock.
struct LCHomeWidget: Codable, Equatable, Identifiable {
    var id: String
    var kind: String
    var size: Int = 2

    static let clock = "clock"
    static let calendar = "calendar"

    var isClock: Bool { kind == Self.clock }
    var title: String { isClock ? "时钟" : "日历" }

    private enum CodingKeys: String, CodingKey {
        case id, kind, size
    }

    init(id: String, kind: String, size: Int = 2) {
        self.id = id
        self.kind = kind
        self.size = size
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        id = try container.decode(String.self, forKey: .id)
        kind = try container.decode(String.self, forKey: .kind)
        size = try container.decodeIfPresent(Int.self, forKey: .size) ?? 2
    }
}

/// One place on the home screen or in the Dock: a
/// single app, a folder of apps, Settings, or an empty
/// slot holding a page break. Pages are not stored —
/// they fall out of the order and the screen's rows
/// and columns, as on iOS, so a bigger screen simply
/// packs more in.
enum LCHomeLayoutItem: Equatable, Identifiable {
    case app(String)
    case folder(LCHomeFolder)
    case widget(LCHomeWidget)
    case settings
    case empty(String)

    /// Stable identity for SwiftUI and for drags: the
    /// app's path, or the folder's / slot's own id.
    var id: String {
        switch self {
        case .app(let appID):
            return "app:\(appID)"
        case .folder(let folder):
            return "folder:\(folder.id)"
        case .widget(let widget):
            return "widget:\(widget.id)"
        case .settings:
            return "settings"
        case .empty(let slotID):
            return "empty:\(slotID)"
        }
    }

    var appID: String? {
        if case .app(let appID) = self { return appID }
        return nil
    }

    var folder: LCHomeFolder? {
        if case .folder(let folder) = self { return folder }
        return nil
    }

    var widget: LCHomeWidget? {
        if case .widget(let widget) = self { return widget }
        return nil
    }

    /// Grid cells across: a large folder or small
    /// widget spans two, a medium/large widget the
    /// whole row, everything else one. Packing
    /// (below) turns the order into places.
    var spanCols: Int {
        switch self {
        case .folder(let folder):
            return folder.size >= 2 ? 2 : 1
        case .widget(let widget):
            return widget.size >= 3 ? 4 : 2
        case .app, .settings, .empty:
            return 1
        }
    }

    /// Grid cells down: large folder/small/medium
    /// two, large widget four, everything else one.
    var spanRows: Int {
        switch self {
        case .folder(let folder):
            return folder.size >= 2 ? 2 : 1
        case .widget(let widget):
            return widget.size >= 4 ? 4 : 2
        case .app, .settings, .empty:
            return 1
        }
    }

    var isSettings: Bool {
        if case .settings = self { return true }
        return false
    }

    var isEmpty: Bool {
        if case .empty = self { return true }
        return false
    }

    /// Whether the Dock can hold this item: apps and
    /// Settings, never a folder or an empty slot.
    var isDockable: Bool {
        switch self {
        case .app, .settings:
            return true
        case .folder, .widget, .empty:
            return false
        }
    }

    /// Every app this item stands for: itself, or the
    /// folder's contents.
    var allAppIDs: [String] {
        switch self {
        case .app(let appID):
            return [appID]
        case .folder(let folder):
            return folder.realAppIDs
        case .widget, .settings, .empty:
            return []
        }
    }
}

/// Turns the layout order into grid places: each
/// item's anchor slot (its top-left cell, in
/// row-major slot numbering across pages) with
/// 2x2 items occupying their block and the items
/// after them flowing into the free cells around
/// it, as iOS packs widgets and large folders.
/// The order itself never changes here -- packing
/// is derived, so the drag judgement keeps working
/// in order indices and only rendering and the
/// nearest-spot search read anchors. A 2x2 item
/// that would cross a page's last row or column
/// starts on the next row (or page), leaving the
/// gap iOS leaves. Returns the anchors parallel
/// to `items` and the total slots occupied.
func lcHomePack(items: [LCHomeLayoutItem], columns: Int,
                rows: Int) -> (anchors: [Int], slotCount: Int) {
    let perPage = columns * rows
    var occupied = Set<Int>()
    var anchors: [Int] = []
    anchors.reserveCapacity(items.count)
    // Old zc's HomePageGrid: a 1x1 item takes the
    // first free cell after the last 1x1 (filling
    // the cells around blocks), a multi-cell item
    // the first block that fits whole, its left
    // edge on an even column -- a 2x2 stands on the
    // left or right half, a 4-wide fills the row.
    var lastSingle = -1
    for item in items {
        let cols = min(item.spanCols, columns)
        let spanRows = min(item.spanRows, rows)
        var anchor = cols == 1 && spanRows == 1 ? lastSingle + 1 : 0
        while true {
            let local = anchor % perPage
            let column = local % columns
            let row = local / columns
            if cols > 1, column % 2 != 0 {
                anchor += 1
                continue
            }
            if column > columns - cols || row > rows - spanRows {
                anchor += columns - column
                continue
            }
            var fits = true
            for dy in 0..<spanRows {
                for dx in 0..<cols
                where occupied.contains(anchor + dy * columns + dx) {
                    fits = false
                }
            }
            if fits { break }
            anchor += 1
        }
        for dy in 0..<spanRows {
            for dx in 0..<cols {
                occupied.insert(anchor + dy * columns + dx)
            }
        }
        anchors.append(anchor)
        if cols == 1 && spanRows == 1 { lastSingle = anchor }
    }
    return (anchors, (occupied.max() ?? -1) + 1)
}

// Hand-written Codable (a flat record per item) rather
// than the synthesized enum form, so the stored shape
// stays readable and a future field can be added
// without orphaning layouts already saved.
extension LCHomeLayoutItem: Codable {
    private enum CodingKeys: String, CodingKey {
        case kind, appID, folder, widget, slotID
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        let kind = try container.decode(String.self, forKey: .kind)
        switch kind {
        case "folder":
            self = .folder(try container.decode(LCHomeFolder.self, forKey: .folder))
        case "widget":
            self = .widget(try container.decode(LCHomeWidget.self, forKey: .widget))
        case "settings":
            self = .settings
        case "empty":
            self = .empty(try container.decode(String.self, forKey: .slotID))
        default:
            self = .app(try container.decode(String.self, forKey: .appID))
        }
    }

    func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        switch self {
        case .app(let appID):
            try container.encode("app", forKey: .kind)
            try container.encode(appID, forKey: .appID)
        case .folder(let folder):
            try container.encode("folder", forKey: .kind)
            try container.encode(folder, forKey: .folder)
        case .widget(let widget):
            try container.encode("widget", forKey: .kind)
            try container.encode(widget, forKey: .widget)
        case .settings:
            try container.encode("settings", forKey: .kind)
        case .empty(let slotID):
            try container.encode("empty", forKey: .kind)
            try container.encode(slotID, forKey: .slotID)
        }
    }
}

/// The stored layout: the desktop's items in order,
/// and the Dock's. Layouts saved before the Dock was
/// manual have no dock key; they decode with Settings
/// alone in the Dock and every app left where it was
/// on the desktop — the old automatic recent-apps
/// Dock simply stops duplicating them.
private struct LCHomeLayoutData: Codable {
    var items: [LCHomeLayoutItem]
    var dock: [LCHomeLayoutItem]

    private enum CodingKeys: String, CodingKey {
        case items, dock
    }

    init(items: [LCHomeLayoutItem], dock: [LCHomeLayoutItem]) {
        self.items = items
        self.dock = dock
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        items = try container.decode([LCHomeLayoutItem].self, forKey: .items)
        dock = try container.decodeIfPresent([LCHomeLayoutItem].self, forKey: .dock) ?? [.settings]
    }
}

/// Where a dragged icon was picked up from. A folder
/// drag carries the open folder's id: the icon still
/// lives in that folder until the folder lets it out
/// onto the desktop (old zc's HomeDrag origin slot).
enum LCHomeDragSource: Equatable {
    case desktop
    case dock
    case folder(String)

    /// The folder the icon was picked up in, if any.
    var folderID: String? {
        if case .folder(let id) = self { return id }
        return nil
    }
}

/// A dropped icon on its way to its place (old zc's
/// isDropping / isDroppingIntoFolder): the ghost
/// flies to `center` — a desktop or Dock slot's icon
/// centre, or the folder tile it shrinks into —
/// while the real icon stays hidden, and takes over
/// in the same frame the ghost arrives.
struct LCHomeLanding: Equatable {
    let itemID: String
    var center: CGPoint
    /// Shrinking away into a folder tile instead of
    /// landing as an icon.
    var intoFolder = false
    /// Landing in the Dock, where icons wear no name.
    var intoDock = false
}

/// The dragged icon's place under the finger, on its
/// own observable object: it changes every frame of a
/// drag, and only the ghost view observes it. While it
/// was a @Published on the drag coordinator, every
/// frame invalidated every view observing the
/// coordinator — the whole list and grid trees
/// re-evaluated their bodies per finger move, which
/// was the make-way stutter. The coordinator below
/// publishes only discrete state (which icon, what it
/// hovers, the landing), so those trees re-render
/// when something actually changes, not per frame.
final class LCHomeGhostModel: ObservableObject {
    @Published private(set) var location: CGPoint = .zero

    func set(_ location: CGPoint) {
        if self.location != location {
            self.location = location
        }
    }
}

/// A page swipe's continuous values, likewise apart:
/// the pages' offset while the finger pulls and the
/// fractional page the search pill's dots cross-fade
/// by. Only the pages row and the pill host observe
/// this, so a swipe re-renders those two small views
/// per frame instead of the list and grid trees that
/// used to carry both values as @State.
final class LCHomePagingModel: ObservableObject {
    // Plain values + one revision publish per frame:
    // two @Published writes per swipe frame sent two
    // invalidations to the row and pill. Readers
    // observe the object; update() sends once.
    private(set) var offset: CGFloat = 0
    private(set) var progress: Double = 0
    @Published private(set) var dotsVisible = false
    @Published private var revision = 0
    func update(offset: CGFloat? = nil, progress: Double? = nil) {
        if let offset { self.offset = offset }
        if let progress { self.progress = progress }
        revision &+= 1
    }
    func setDotsVisible(_ visible: Bool) {
        if dotsVisible != visible { dotsVisible = visible }
    }
}

/// The drag diagnostics readout (Settings'
/// "桌面拖拽诊断", off by default): the grid writes
/// one line of judgement state per hover while it is
/// on, and only the small overlay at the desktop's
/// top observes it, so a screenshot of a drag shows
/// the coordinates and candidate/timer state the
/// judgement actually saw. Its own object, like the
/// ghost and paging models, so writing it per finger
/// move re-renders the overlay alone. While the
/// toggle is off nothing writes here at all.
final class LCHomeDiagnosticsModel: ObservableObject {
    @Published private(set) var line = ""

    func set(_ line: String) {
        if self.line != line {
            self.line = line
        }
    }
}

/// The one icon being dragged in edit mode, shared by
/// the desktop pages and the Dock: whichever side
/// picked the icon up feeds the finger's place here,
/// the grid works out what it hovers (a slot, a folder
/// target, the Dock, a screen edge), and a ghost of
/// the icon follows the finger above everything, so
/// it crosses pages and into the Dock without the
/// cell it came from having to survive the trip.
final class LCHomeDragCoordinator: ObservableObject {
    @Published private(set) var draggingItemID: String?
    @Published private(set) var source: LCHomeDragSource = .desktop
    /// The ghost's place, observed by the ghost view
    /// alone (see LCHomeGhostModel). Read through
    /// `location` where the current place is needed
    /// for judgement; that read publishes nothing.
    let ghost = LCHomeGhostModel()
    var location: CGPoint { ghost.location }
    /// The grid's hover judgement, registered by the
    /// grid while it is on screen. The Dock's and the
    /// menu drop's gestures live outside the grid, so
    /// they feed the finger here and this calls the
    /// grid directly from their onChanged — the hover
    /// is worked out in the gesture, not from an
    /// onChange of a per-frame published location.
    /// Cleared when the grid leaves the screen, so
    /// the registration never outlives it.
    var onHoverLocation: ((CGPoint) -> Void)?

    func notifyHover() {
        onHoverLocation?(location)
    }
    /// Drag diagnostics (see LCHomeDiagnosticsModel):
    /// whether the grid writes the readout at all,
    /// set from the Settings toggle by the list, and
    /// the readout itself for the overlay.
    var diagnosticsEnabled = false
    let diagnostics = LCHomeDiagnosticsModel()
    /// Icon centre minus finger at pickup (old zc's
    /// grabOffset): location is always the dragged
    /// icon's centre, so grabbing an icon by its edge
    /// does not make the ghost and every judgement
    /// jump to the finger.
    private var grabOffset: CGSize = .zero
    /// Last finger place, for the catch-up below.
    private var lastFinger: CGPoint = .zero
    private var catchUpWork: DispatchWorkItem?
    /// The Dock slot the drag hovers, worked out by
    /// the grid (it owns the geometry): an insertion
    /// index, or the slot a full Dock would swap with.
    /// Behind a same-value guard: assigning the value
    /// it already holds publishes nothing, so a hover
    /// judgement that lands where the last one did
    /// does not re-render the trees observing this.
    @Published private var dockHoverIndexStorage: Int?
    var dockHoverIndex: Int? {
        get { dockHoverIndexStorage }
        set {
            if dockHoverIndexStorage != newValue {
                dockHoverIndexStorage = newValue
            }
        }
    }
    /// The desktop item the drag is held over, in
    /// stages: candidate (finger in its middle),
    /// preview (held there a beat — the folder tile
    /// shows), target (held longer — letting go makes
    /// or joins the folder). The candidate itself
    /// renders nothing — the merge glass waits for
    /// the armed target — so it is a plain value:
    /// publishing it re-rendered the whole grid on
    /// every candidate change for a state no cell
    /// draws. Preview and target do render, behind
    /// the same same-value guard as the Dock hover.
    var folderCandidateID: String?
    @Published private var folderPreviewIDStorage: String?
    var folderPreviewID: String? {
        get { folderPreviewIDStorage }
        set {
            if folderPreviewIDStorage != newValue {
                folderPreviewIDStorage = newValue
            }
        }
    }
    @Published private var folderTargetIDStorage: String?
    var folderTargetID: String? {
        get { folderTargetIDStorage }
        set {
            if folderTargetIDStorage != newValue {
                folderTargetIDStorage = newValue
            }
        }
    }
    /// The grid's drop resolution, registered with
    /// the hover judgement: a gesture's onEnded ends
    /// the drag here and this runs resolveDrop in
    /// that same call, while the hover state above
    /// still stands — no published generation and
    /// onChange relay between the finger lifting and
    /// the drop resolving a render later.
    var onDrop: (() -> Void)?
    private(set) var dropLocation: CGPoint = .zero
    /// Where the icon stood when it was picked up, in
    /// screen coordinates: a cancelled drag flies
    /// back there.
    private(set) var originCenter: CGPoint = .zero
    /// The drop's flight, once the finger has lifted
    /// and the grid has resolved where it lands. The
    /// drag stays "in hand" (draggingItemID set, the
    /// real icon hidden) until the flight finishes.
    @Published private(set) var landing: LCHomeLanding?
    /// Bumped per landing, so a flight's finish timer
    /// can tell its own landing from a newer drag's.
    private(set) var landingGeneration = 0
    /// The icon whose long-press menu is open and
    /// which a drag out of that menu would carry.
    /// UIKit asks for the drag provider as the menu
    /// opens, whether or not the icon is then
    /// dragged, so this is offered then and cleared
    /// when the menu drag ends or a new one is
    /// offered. The desktop's drop target validates
    /// against it, so a foreign drag is never taken
    /// for an icon.
    private(set) var menuDragItemID: String?
    /// The open folder the offered icon stands in, when
    /// its menu was opened inside one, so a drag out of
    /// that menu starts as a folder drag and the folder
    /// can let it out as it crosses the panel's edge.
    private(set) var menuDragFolderID: String?
    /// Where the offered icon stands, so the drag
    /// that comes out of its menu picks it up by its
    /// own centre (grab offset and the fly-back
    /// origin), like every other pickup — without
    /// it the ghost jumped to the finger and a
    /// cancelled menu drag flew to wherever the
    /// finger had first moved.
    private(set) var menuDragIconCenter: CGPoint?
    /// The item whose ghost has already risen under
    /// the finger. The ghost's own @State reset
    /// whenever its view was rebuilt mid-drag (a
    /// folder letting out, the Dock stepping aside),
    /// and the icon visibly shrank and rose again in
    /// two stages; held here, a rebuilt ghost for
    /// the same drag starts risen.
    var ghostRaisedItemID: String?

    var isDragging: Bool { draggingItemID != nil }

    func offerMenuDrag(itemID: String, folderID: String? = nil,
                       iconCenter: CGPoint? = nil) {
        menuDragItemID = itemID
        menuDragFolderID = folderID
        menuDragIconCenter = iconCenter
    }

    func clearMenuDrag() {
        menuDragItemID = nil
        menuDragFolderID = nil
        menuDragIconCenter = nil
    }

    func begin(itemID: String, source: LCHomeDragSource, location: CGPoint,
               iconCenter: CGPoint? = nil) {
        // One drag at a time: a second touch picking
        // another icon up while one is in hand must
        // not steal the drag (the first finger's
        // gesture then fed a drag it did not own, and
        // its lift dropped the wrong icon). Picking
        // up mid-flight is the one supersede allowed,
        // below.
        guard draggingItemID == nil || landing != nil
                || draggingItemID == itemID else { return }
        if draggingItemID != itemID {
            ghostRaisedItemID = nil
        }
        // Picking another icon up mid-flight ends the
        // flight where it stands: the landed icon
        // shows at its place and the ghost is the new
        // icon from here.
        if landing != nil { landing = nil }
        if draggingItemID != itemID { draggingItemID = itemID }
        if self.source != source { self.source = source }
        originCenter = iconCenter ?? location
        grabOffset = iconCenter.map {
            CGSize(width: $0.x - location.x, height: $0.y - location.y)
        } ?? .zero
        lastFinger = location
        // Menu drag: the finger has already travelled
        // from the icon when the drag picks it up, so
        // the offset is large and the icon would trail
        // that far behind the finger for the whole
        // drag. As on iOS, it catches up: the offset
        // decays to zero over ~0.25s, ghost gliding
        // onto the finger. A normal pickup (offset
        // within the icon) keeps its grab point.
        catchUpWork?.cancel()
        catchUpWork = nil
        if hypot(grabOffset.width, grabOffset.height) > 40 {
            scheduleCatchUp()
        }
        ghost.set(CGPoint(x: location.x + grabOffset.width,
                          y: location.y + grabOffset.height))
        dockHoverIndex = nil
        folderCandidateID = nil
        folderPreviewID = nil
        folderTargetID = nil
    }

    private func scheduleCatchUp() {
        let work = DispatchWorkItem { [weak self] in
            guard let self, self.draggingItemID != nil,
                  self.landing == nil else { return }
            self.grabOffset = CGSize(
                width: self.grabOffset.width * 0.72,
                height: self.grabOffset.height * 0.72)
            if hypot(self.grabOffset.width,
                     self.grabOffset.height) < 1 {
                self.grabOffset = .zero
            }
            self.ghost.set(CGPoint(
                x: self.lastFinger.x + self.grabOffset.width,
                y: self.lastFinger.y + self.grabOffset.height))
            if self.grabOffset != .zero {
                self.scheduleCatchUp()
            } else {
                self.catchUpWork = nil
            }
        }
        catchUpWork = work
        DispatchQueue.main.asyncAfter(
            deadline: .now() + 0.016, execute: work)
    }

    func update(location: CGPoint) {
        guard landing == nil else { return }
        lastFinger = location
        ghost.set(CGPoint(x: location.x + grabOffset.width,
                          y: location.y + grabOffset.height))
    }

    func end(location: CGPoint) {
        guard draggingItemID != nil, landing == nil else { return }
        catchUpWork?.cancel()
        catchUpWork = nil
        dropLocation = CGPoint(x: location.x + grabOffset.width,
                               y: location.y + grabOffset.height)
        onDrop?()
    }

    /// Starts the ghost's flight to its place. The
    /// hover state goes with the lift of the finger:
    /// the Dock's gap closes and the merge glass
    /// shrinks away while the ghost is in the air.
    /// Call inside the drop animation.
    func beginLanding(center: CGPoint, intoFolder: Bool = false,
                      intoDock: Bool = false) {
        guard let draggingItemID else { return }
        landing = LCHomeLanding(itemID: draggingItemID, center: center,
                                intoFolder: intoFolder, intoDock: intoDock)
        landingGeneration += 1
        dockHoverIndex = nil
        folderCandidateID = nil
        folderPreviewID = nil
        folderTargetID = nil
    }

    /// The flight landed: the real icon takes over
    /// and the ghost goes, in the same frame. False
    /// when this landing was superseded (a new drag
    /// picked up mid-flight), so its timer must not
    /// clear the new drag or run its completion.
    func finishLanding(generation: Int) -> Bool {
        guard generation == landingGeneration, landing != nil else {
            return false
        }
        clear()
        return true
    }

    func clear() {
        ghostRaisedItemID = nil
        // The source goes with the drag: left
        // standing, a folder source blocked the
        // folder's close unmount forever (see
        // closeFolder) and judged later drags
        // against a folder nobody was in.
        if source != .desktop { source = .desktop }
        if draggingItemID != nil { draggingItemID = nil }
        if landing != nil { landing = nil }
        grabOffset = .zero
        catchUpWork?.cancel()
        catchUpWork = nil
        dockHoverIndex = nil
        folderCandidateID = nil
        folderPreviewID = nil
        folderTargetID = nil
    }
}

/// Owns the layout, saves every change, and keeps it
/// in step with the apps that actually exist: a newly
/// installed app joins the end of the desktop (never
/// the Dock, as on iOS), an uninstalled one leaves
/// wherever it was — desktop, folder or Dock — and a
/// folder left with one app, or none, dissolves back
/// into the desktop. An app lives in exactly one
/// place: the Dock's apps do not also sit on the
/// desktop. Settings likewise lives in exactly one
/// place, the Dock by default.
final class LCHomeLayoutStore: ObservableObject {
    @Published private(set) var items: [LCHomeLayoutItem] = []
    @Published private(set) var dockItems: [LCHomeLayoutItem] = [.settings]

    /// An iPhone Dock's places, as on iOS and in old
    /// zc's HomeLayout.dockCapacity.
    static let dockCapacity = 4

    private static let storageKey = "LCHomeLayoutV1"
    private var defaults: UserDefaults { LCUtils.appGroupUserDefault }

    init() {
        if let data = defaults.data(forKey: Self.storageKey),
           let decoded = try? JSONDecoder().decode(LCHomeLayoutData.self, from: data) {
            items = decoded.items
            dockItems = decoded.dock
        }
    }

    /// Saving is coalesced off the change itself:
    /// a drop commits several layout writes in one
    /// transaction, and encoding + writing defaults
    /// synchronously inside it taxed the very frame
    /// the neighbours start moving in. The first
    /// change schedules one write for the next
    /// runloop turn; changes before it runs only
    /// re-dirty the flag, and the write encodes the
    /// layout as it then stands.
    private var saveDirty = false
    private var saveScheduled = false

    private func save() {
        saveDirty = true
        guard !saveScheduled else { return }
        saveScheduled = true
        DispatchQueue.main.async { [weak self] in
            guard let self else { return }
            self.saveScheduled = false
            guard self.saveDirty else { return }
            self.saveDirty = false
            if let data = try? JSONEncoder().encode(
                LCHomeLayoutData(items: self.items, dock: self.dockItems)) {
                self.defaults.set(data, forKey: Self.storageKey)
            }
        }
    }

    private func update(_ mutate: (inout [LCHomeLayoutItem], inout [LCHomeLayoutItem]) -> Void) {
        var nextItems = items
        var nextDock = dockItems
        mutate(&nextItems, &nextDock)
        guard nextItems != items || nextDock != dockItems else { return }
        // Each side publishes only when it actually
        // changed: a desktop-only write must not
        // invalidate the Dock's observers, or the
        // reverse.
        if nextItems != items { items = nextItems }
        if nextDock != dockItems { dockItems = nextDock }
        save()
    }

    // MARK: Keeping in step with the installed apps

    /// Reconciles the layout with the visible apps, in
    /// the order given (the sort order, which is also
    /// the order a first launch seeds the desktop in).
    /// Apps already placed keep their place — Dock
    /// included; new ones append at the desktop's end;
    /// vanished ones are dropped from wherever they
    /// were, dissolving any folder they leave too
    /// small. Settings is put back if it somehow went
    /// missing: into the Dock while it has room, else
    /// the desktop's end, so the way into Settings is
    /// never lost.
    /// An empty list is ignored: the app list can be
    /// momentarily empty while it loads, and that must
    /// not wipe a saved arrangement.
    /// With `prune` off nothing is dropped, only new
    /// apps append: the secondary LiveContainer sees
    /// only shared apps, and opening it must not erase
    /// the arrangement the primary one saved.
    func reconcile(visibleAppIDs: [String], prune: Bool = true) {
        guard !visibleAppIDs.isEmpty else { return }
        let visible = Set(visibleAppIDs)
        update { items, dock in
            guard prune else {
                let placed = Set((items + dock).flatMap { $0.allAppIDs })
                for appID in visibleAppIDs where !placed.contains(appID) {
                    items.append(.app(appID))
                }
                return
            }
            var placed = Set<String>()
            var settingsPlaced = false

            // The Dock first: it wins any duplicate, so
            // an app (or Settings) dragged there is not
            // also left standing on the desktop.
            var nextDock: [LCHomeLayoutItem] = []
            for item in dock {
                switch item {
                case .app(let appID):
                    if visible.contains(appID), !placed.contains(appID),
                       nextDock.count < Self.dockCapacity {
                        placed.insert(appID)
                        nextDock.append(item)
                    }
                case .settings:
                    if !settingsPlaced, nextDock.count < Self.dockCapacity {
                        settingsPlaced = true
                        nextDock.append(item)
                    }
                case .folder, .widget, .empty:
                    break
                }
            }

            var next: [LCHomeLayoutItem] = []
            for item in items {
                switch item {
                case .app(let appID):
                    if visible.contains(appID), !placed.contains(appID) {
                        placed.insert(appID)
                        next.append(item)
                    }
                case .folder(var folder):
                    // Settings keeps its place among
                    // the apps unless it already stands
                    // in the Dock (the Dock wins any
                    // duplicate, as above); a second
                    // sentinel in the same folder goes.
                    var keptSettings = false
                    folder.appIDs = folder.appIDs.filter { memberID in
                        if memberID == LCHomeFolder.settingsMemberID {
                            guard !settingsPlaced, !keptSettings
                            else { return false }
                            keptSettings = true
                            return true
                        }
                        return visible.contains(memberID)
                            && !placed.contains(memberID)
                    }
                    for appID in folder.realAppIDs { placed.insert(appID) }
                    if keptSettings { settingsPlaced = true }
                    if folder.appIDs.count >= 2 {
                        next.append(.folder(folder))
                    } else if let only = folder.appIDs.first {
                        // One member left: the folder is
                        // gone and it stands in its place.
                        next.append(LCHomeFolder.memberItem(only))
                    }
                case .widget:
                    next.append(item)
                case .settings:
                    if !settingsPlaced {
                        settingsPlaced = true
                        next.append(item)
                    }
                case .empty:
                    next.append(item)
                }
            }
            for appID in visibleAppIDs where !placed.contains(appID) {
                placed.insert(appID)
                next.append(.app(appID))
            }
            if !settingsPlaced {
                if nextDock.count < Self.dockCapacity {
                    nextDock.append(.settings)
                } else {
                    next.append(.settings)
                }
            }
            items = next
            dock = nextDock
        }
    }

    // MARK: Moving things around the desktop

    /// Moves the item with `itemID` so it lands at
    /// `targetIndex` in the final order (clamped):
    /// a plain remove-and-insert, exactly the order
    /// the drag preview shows, so the neighbours
    /// that made room in the preview are already
    /// standing where the commit leaves them. (It
    /// used to swap when the target index held an
    /// empty slot -- but the target is a final
    /// index among the others, so that read the
    /// empty only when the drag came from its
    /// right; from the left the same drop inserted
    /// before the empty instead, and the preview,
    /// which always inserted, disagreed with the
    /// commit on one side: neighbours that had
    /// made room jumped back at the drop. Landing
    /// in an empty slot is swapWithEmpty below,
    /// chosen by the empty's identity, not by an
    /// index that may or may not hold it.)
    func move(itemID: String, toIndex targetIndex: Int) {
        update { items, _ in
            guard let from = items.firstIndex(where: { $0.id == itemID }) else { return }
            let item = items.remove(at: from)
            items.insert(item, at: min(max(targetIndex, 0), items.count))
        }
    }

    /// Lands a desktop item in an empty slot: the
    /// two trade places, so every neighbour keeps
    /// its slot and the empty stands where the
    /// item was picked up -- the free placement
    /// the gap was holding is preserved, just
    /// moved. The preview shows the same swap
    /// while hovering, so nothing moves at the
    /// drop. False when either is not there.
    @discardableResult
    func swapWithEmpty(itemID: String, emptyID: String) -> Bool {
        var swapped = false
        update { items, _ in
            guard let from = items.firstIndex(where: { $0.id == itemID }),
                  let to = items.firstIndex(where: { $0.id == emptyID }),
                  items[to].isEmpty, from != to else { return }
            items.swapAt(from, to)
            swapped = true
        }
        return swapped
    }

    /// Lands an app let out of its folder in an
    /// empty slot: the empty is consumed (the app
    /// has no desktop place to leave it in), the
    /// folder is rewritten where it stands --
    /// dissolved to its last app, or to an empty
    /// slot of its own when the dragged app was
    /// its only one -- and every neighbour keeps
    /// its slot, as the preview showed. False
    /// when the app, folder or empty is not there;
    /// nothing is removed before that is known.
    @discardableResult
    func placeFromFolder(appID: String, folderID: String,
                         ontoEmptyID emptyID: String) -> Bool {
        var placed = false
        update { items, _ in
            guard let place = items.firstIndex(
                    where: { $0.folder?.id == folderID }),
                  var folder = items[place].folder,
                  folder.appIDs.contains(appID),
                  let emptyPlace = items.firstIndex(
                    where: { $0.id == emptyID }),
                  items[emptyPlace].isEmpty else { return }
            folder.appIDs.removeAll { $0 == appID }
            if folder.appIDs.count >= 2 {
                items[place] = .folder(folder)
            } else if let only = folder.appIDs.first {
                items[place] = LCHomeFolder.memberItem(only)
            } else {
                items[place] = .empty(UUID().uuidString)
            }
            items[emptyPlace] = LCHomeFolder.memberItem(appID)
            placed = true
        }
        return placed
    }

    /// Lands a desktop item in a free slot past the
    /// layout's end — the sparse tail of the last
    /// page, where no empty items stand yet: empty
    /// slots pad the order out to the slot the
    /// finger chose, and the item stands there, so
    /// every page's every row takes a free placement
    /// and the neighbours keep their slots. The pad
    /// count is the judgement's (dropIndex), worked
    /// out against the packing so the item's anchor
    /// is exactly the chosen slot.
    @discardableResult
    func moveToFreeSlot(itemID: String, padCount: Int) -> Bool {
        var moved = false
        update { items, _ in
            guard let from = items.firstIndex(where: { $0.id == itemID }),
                  !items[from].isEmpty else { return }
            let item = items[from]
            // An empty stands where it was picked up,
            // as in a swap with an empty: the free
            // placement it leaves behind is preserved
            // and no neighbour shifts.
            items[from] = .empty(UUID().uuidString)
            for _ in 0..<max(padCount, 0) {
                items.append(.empty(UUID().uuidString))
            }
            items.append(item)
            moved = true
        }
        return moved
    }

    /// The same free-slot landing from the Dock.
    @discardableResult
    func moveFromDockToFreeSlot(itemID: String, padCount: Int) -> Bool {
        var moved = false
        update { items, dock in
            guard let from = dock.firstIndex(where: { $0.id == itemID })
            else { return }
            let item = dock.remove(at: from)
            for _ in 0..<max(padCount, 0) {
                items.append(.empty(UUID().uuidString))
            }
            items.append(item)
            moved = true
        }
        return moved
    }

    /// The same free-slot landing for an app let
    /// out of its folder: the folder is rewritten
    /// where it stands (as placeFromFolder does),
    /// then empties pad to the chosen slot.
    @discardableResult
    func placeFromFolderToFreeSlot(appID: String, folderID: String,
                                   padCount: Int) -> Bool {
        var placed = false
        update { items, _ in
            guard let place = items.firstIndex(
                    where: { $0.folder?.id == folderID }),
                  var folder = items[place].folder,
                  folder.appIDs.contains(appID) else { return }
            folder.appIDs.removeAll { $0 == appID }
            if folder.appIDs.count >= 2 {
                items[place] = .folder(folder)
            } else if let only = folder.appIDs.first {
                items[place] = LCHomeFolder.memberItem(only)
            } else {
                items[place] = .empty(UUID().uuidString)
            }
            for _ in 0..<max(padCount, 0) {
                items.append(.empty(UUID().uuidString))
            }
            items.append(LCHomeFolder.memberItem(appID))
            placed = true
        }
        return placed
    }

    /// Drops one member (an app, or Settings) onto
    /// another desktop item: onto an app or Settings
    /// it makes a new folder in that item's place
    /// (the target first, as on iOS), onto a folder
    /// it joins the end of that folder. Returns the
    /// folder's id when a folder was made or joined,
    /// else nil.
    @discardableResult
    func dropMember(_ memberID: String, ontoItemID targetID: String) -> String? {
        var result: String?
        update { items, dock in
            let itemID = LCHomeFolder.memberItem(memberID).id
            // The dragged member may come from the
            // Dock: it leaves there and folds into
            // the desktop target like any desktop
            // icon.
            let fromDesktop = items.firstIndex(where: { $0.id == itemID })
            let fromDock = dock.firstIndex(where: { $0.id == itemID })
            guard fromDesktop != nil || fromDock != nil,
                  let target = items.firstIndex(where: { $0.id == targetID }),
                  fromDesktop != target else { return }
            let targetItem = items[target]
            // Widgets and empty slots hold no folder:
            // refuse before removing anything, or the
            // dragged member would simply vanish. A
            // folder already holding the member (only
            // Settings could be named twice) refuses
            // too, so it is never duplicated.
            let targetMemberID: String?
            switch targetItem {
            case .app(let targetAppID):
                targetMemberID = targetAppID
            case .settings:
                targetMemberID = LCHomeFolder.settingsMemberID
            case .folder(let folder):
                guard !folder.appIDs.contains(memberID) else { return }
                targetMemberID = nil
            case .widget, .empty:
                return
            }
            if let fromDesktop {
                items.remove(at: fromDesktop)
            } else if let fromDock {
                dock.remove(at: fromDock)
            }
            // The target's place after the removal.
            let targetPlace = items.firstIndex(where: { $0.id == targetID }) ?? items.count
            switch targetItem {
            case .app, .settings:
                guard let targetMemberID else { return }
                let folder = LCHomeFolder(id: UUID().uuidString,
                                          name: "文件夹",
                                          appIDs: [targetMemberID, memberID])
                if targetPlace < items.count {
                    items[targetPlace] = .folder(folder)
                } else {
                    items.append(.folder(folder))
                }
                result = folder.id
            case .folder(var folder):
                folder.appIDs.append(memberID)
                if targetPlace < items.count {
                    items[targetPlace] = .folder(folder)
                } else {
                    items.append(.folder(folder))
                }
                result = folder.id
            case .widget, .empty:
                break
            }
        }
        return result
    }

    /// Puts one app into an existing folder at
    /// `index` (clamped to the folder's end), taking
    /// it off the desktop or out of the Dock. The
    /// hover-open folder drop: the icon was placed
    /// inside the open panel, so it joins where it
    /// was let go instead of at the end as dropApp
    /// joins it. An app already in that folder just
    /// moves within it. False when the app or the
    /// folder is not there to move — nothing is
    /// removed before that is known, so the app
    /// cannot vanish on a refused drop.
    @discardableResult
    func insertMember(_ appID: String, intoFolder folderID: String,
                   at index: Int) -> Bool {
        var inserted = false
        update { items, dock in
            guard let place = items.firstIndex(where: { $0.folder?.id == folderID }),
                  var folder = items[place].folder else { return }
            if folder.appIDs.contains(appID) {
                folder.appIDs.removeAll { $0 == appID }
                folder.appIDs.insert(
                    appID, at: min(max(index, 0), folder.appIDs.count))
                items[place] = .folder(folder)
                inserted = true
                return
            }
            let itemID = LCHomeFolder.memberItem(appID).id
            let fromDesktop = items.firstIndex(where: { $0.id == itemID })
            let fromDock = dock.firstIndex(where: { $0.id == itemID })
            guard fromDesktop != nil || fromDock != nil else { return }
            if let fromDesktop {
                items.remove(at: fromDesktop)
            } else if let fromDock {
                dock.remove(at: fromDock)
            }
            // The folder's place after the removal.
            guard let folderPlace = items.firstIndex(
                where: { $0.folder?.id == folderID }),
                  var target = items[folderPlace].folder else { return }
            target.appIDs.insert(
                appID, at: min(max(index, 0), target.appIDs.count))
            items[folderPlace] = .folder(target)
            inserted = true
        }
        return inserted
    }

    /// Takes an app out of its folder and puts it on the
    /// desktop just after the folder. A folder left with
    /// one app dissolves into that app in the folder's
    /// place; an emptied folder simply goes. Returns
    /// true while the folder still exists afterwards.
    @discardableResult
    func removeFromFolder(appID: String, folderID: String) -> Bool {
        var folderSurvives = false
        update { items, _ in
            guard let place = items.firstIndex(where: { $0.folder?.id == folderID }),
                  var folder = items[place].folder,
                  folder.appIDs.contains(appID) else { return }
            folder.appIDs.removeAll { $0 == appID }
            if folder.appIDs.count >= 2 {
                items[place] = .folder(folder)
                items.insert(LCHomeFolder.memberItem(appID), at: place + 1)
                folderSurvives = true
            } else if let only = folder.appIDs.first {
                items[place] = LCHomeFolder.memberItem(only)
                items.insert(LCHomeFolder.memberItem(appID), at: place + 1)
            } else {
                items[place] = LCHomeFolder.memberItem(appID)
            }
        }
        return folderSurvives
    }

    /// Reorders inside a folder: the app lands at
    /// `targetIndex` within the folder (clamped).
    func moveInFolder(appID: String, folderID: String, toIndex targetIndex: Int) {
        update { items, _ in
            guard let place = items.firstIndex(where: { $0.folder?.id == folderID }),
                  var folder = items[place].folder,
                  let from = folder.appIDs.firstIndex(of: appID) else { return }
            folder.appIDs.remove(at: from)
            let to = min(max(targetIndex, 0), folder.appIDs.count)
            folder.appIDs.insert(appID, at: to)
            items[place] = .folder(folder)
        }
    }

    func renameFolder(folderID: String, name: String) {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        update { items, _ in
            guard let place = items.firstIndex(where: { $0.folder?.id == folderID }),
                  var folder = items[place].folder else { return }
            folder.name = trimmed
            items[place] = .folder(folder)
        }
    }

    /// Dissolves a folder where it stands: its apps
    /// take its place on the desktop, in order.
    func dissolveFolder(folderID: String) {
        update { items, _ in
            guard let place = items.firstIndex(where: { $0.folder?.id == folderID }),
                  let folder = items[place].folder else { return }
            items.replaceSubrange(place...place,
                                  with: folder.appIDs.map { LCHomeFolder.memberItem($0) })
        }
    }

    /// Adds a widget at the desktop's end (edit
    /// mode's plus menu, as zc's widget picker
    /// drops it on the page being edited; the end
    /// is where a new app lands too, and it can be
    /// dragged from there).
    /// Adds a small widget at the front of the page
    /// showing, as old zc's gallery does; the rest
    /// reflows around it and overflow spills on.
    func addWidget(kind: String, page: Int = 0, rows: Int = 6) {
        // The screen's real row count, not a hardcoded
        // six: on a shorter screen the packing (and
        // so the page the widget landed on) was worked
        // out against pages that do not exist. The
        // caller also clamps `page` to the desktop's
        // own pages, so a widget added while a hidden
        // page shows still lands on the desktop.
        let rows = max(rows, 1)
        let perPage = 4 * rows
        update { items, _ in
            let widget = LCHomeLayoutItem.widget(LCHomeWidget(
                id: UUID().uuidString, kind: kind, size: 2))
            let packed = lcHomePack(items: items, columns: 4, rows: rows)
            if let place = packed.anchors.firstIndex(
                where: { $0 / perPage >= page }) {
                items.insert(widget, at: place)
            } else {
                items.append(widget)
            }
        }
    }

    /// Removes a widget where it stands (its minus
    /// badge in edit mode).
    func removeWidget(widgetID: String) {
        update { items, _ in
            items.removeAll { $0.widget?.id == widgetID }
        }
    }

    /// A folder's or widget's size from edit mode's
    /// corner drag (folder 1x1/2x2, widget small/
    /// medium/large), persisted with the layout.
    /// Packing reflows the neighbours.
    func setFolderSize(folderID: String, size: Int) {
        update { items, _ in
            guard let place = items.firstIndex(
                where: { $0.folder?.id == folderID }),
                  var folder = items[place].folder else { return }
            folder.size = min(max(size, 1), 2)
            items[place] = .folder(folder)
        }
    }

    func setWidgetSize(widgetID: String, size: Int) {
        update { items, _ in
            guard let place = items.firstIndex(
                where: { $0.widget?.id == widgetID }),
                  var widget = items[place].widget else { return }
            widget.size = min(max(size, 2), 4)
            items[place] = .widget(widget)
        }
    }

    func folder(withID folderID: String) -> LCHomeFolder? {
        items.compactMap { $0.folder }.first { $0.id == folderID }
    }

    // MARK: The Dock

    /// Whether an app sits in the Dock (and so not on
    /// the desktop).
    func isInDock(appID: String) -> Bool {
        dockItems.contains { $0.appID == appID }
    }

    var settingsInDock: Bool {
        dockItems.contains { $0.isSettings }
    }

    /// Moves a desktop app or Settings into the Dock
    /// at `index`. A full Dock swaps: the icon at that
    /// slot takes the dragged icon's desktop place, so
    /// nothing is ever pushed off the home screen and
    /// Settings dragged into a full Dock still lands
    /// there. Folders and empty slots are refused.
    @discardableResult
    func moveToDock(itemID: String, at index: Int) -> Bool {
        var moved = false
        update { items, dock in
            guard let from = items.firstIndex(where: { $0.id == itemID }),
                  items[from].isDockable else { return }
            let item = items[from]
            if dock.count < Self.dockCapacity {
                items.remove(at: from)
                dock.insert(item, at: min(max(index, 0), dock.count))
            } else {
                let slot = min(max(index, 0), dock.count - 1)
                items[from] = dock[slot]
                dock[slot] = item
            }
            moved = true
        }
        return moved
    }

    /// Moves a Dock icon onto the desktop at
    /// `targetIndex` (clamped; landing on an empty
    /// slot fills it). Settings dragged out this way
    /// stands on the desktop until dragged back.
    @discardableResult
    func moveFromDock(itemID: String, toIndex targetIndex: Int) -> Bool {
        var moved = false
        update { items, dock in
            guard let from = dock.firstIndex(where: { $0.id == itemID }) else { return }
            let item = dock.remove(at: from)
            let to = min(max(targetIndex, 0), items.count)
            if to < items.count, items[to].isEmpty {
                items[to] = item
            } else {
                items.insert(item, at: to)
            }
            moved = true
        }
        return moved
    }

    /// Reorders inside the Dock: the icon lands at
    /// `index` in the final order (clamped).
    func moveWithinDock(itemID: String, toIndex index: Int) {
        update { _, dock in
            guard let from = dock.firstIndex(where: { $0.id == itemID }) else { return }
            let item = dock.remove(at: from)
            dock.insert(item, at: min(max(index, 0), dock.count))
        }
    }

    /// Drops an icon — from the desktop or the Dock —
    /// onto a fresh page past the last one: empty
    /// slots pad the desktop out to the page's first
    /// slot, and the icon stands there, as on iOS.
    /// The gaps it leaves behind stay until the page
    /// they are on is wholly empty and edit mode ends
    /// (see removeEmptyPages).
    func moveToNewPage(itemID: String, fromDock: Bool, perPage: Int) {
        guard perPage > 0 else { return }
        update { items, dock in
            let item: LCHomeLayoutItem
            if fromDock {
                guard let from = dock.firstIndex(where: { $0.id == itemID }) else { return }
                item = dock.remove(at: from)
            } else {
                guard let from = items.firstIndex(where: { $0.id == itemID }),
                      !items[from].isEmpty else { return }
                item = items.remove(at: from)
            }
            // Pad by packed slots, so a 2x2 item
            // earlier on the page does not leave the
            // fresh page starting mid-grid.
            let rows = max(perPage / 4, 1)
            while lcHomePack(items: items, columns: 4,
                             rows: rows).slotCount % perPage != 0 {
                items.append(.empty(UUID().uuidString))
            }
            items.append(item)
        }
    }

    /// Edit mode ending tidies wholly empty pages
    /// away, as iOS does: their slots go and later
    /// pages close up. A page with even one icon —
    /// and the gaps around it — stays.
    func removeEmptyPages(perPage: Int) {
        guard perPage > 0 else { return }
        update { items, _ in
            // By packed place: a page holding only
            // empty slots (a 2x2 item's block counts
            // for its page) loses those slots.
            let rows = max(perPage / 4, 1)
            let packed = lcHomePack(items: items, columns: 4, rows: rows)
            var livePages = Set<Int>()
            for (index, item) in items.enumerated() where !item.isEmpty {
                livePages.insert(packed.anchors[index] / perPage)
            }
            var next: [LCHomeLayoutItem] = []
            for (index, item) in items.enumerated() {
                if item.isEmpty,
                   !livePages.contains(packed.anchors[index] / perPage) {
                    continue
                }
                next.append(item)
            }
            while let last = next.last, last.isEmpty {
                next.removeLast()
            }
            items = next
        }
    }
}
