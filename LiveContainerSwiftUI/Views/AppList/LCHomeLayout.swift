//
//  LCHomeLayout.swift
//  LiveContainerSwiftUI
//
//  The home screen's own arrangement (2026-12-12, after
//  zContainer / iOS): the order icons sit in and the
//  folders they are grouped into, kept apart from the
//  app sort order so dragging an icon around in edit
//  mode sticks. An app is named by its
//  relativeBundlePath — the folder its bundle lives in,
//  stable across launches and unique per installed copy
//  (the same bundle ID installed twice has two paths).
//  The whole layout is one Codable value in the app
//  group's defaults, so it survives relaunches and is
//  shared with the extensions like the other home
//  settings.
//

import Combine
import Foundation

/// One folder on the home screen: its name and the apps
/// in it, in the order they show inside the folder.
struct LCHomeFolder: Codable, Equatable, Identifiable {
    var id: String
    var name: String
    var appIDs: [String]
}

/// One place on the home screen: a single app, or a
/// folder of apps. Pages are not stored — they fall out
/// of the order and the screen's rows and columns, as
/// on iOS, so a bigger screen simply packs more in.
enum LCHomeLayoutItem: Equatable, Identifiable {
    case app(String)
    case folder(LCHomeFolder)

    /// Stable identity for SwiftUI and for drags: the
    /// app's path, or the folder's own id.
    var id: String {
        switch self {
        case .app(let appID):
            return "app:\(appID)"
        case .folder(let folder):
            return "folder:\(folder.id)"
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

    /// Every app this item stands for: itself, or the
    /// folder's contents.
    var allAppIDs: [String] {
        switch self {
        case .app(let appID):
            return [appID]
        case .folder(let folder):
            return folder.appIDs
        }
    }
}

// Hand-written Codable (a flat record per item) rather
// than the synthesized enum form, so the stored shape
// stays readable and a future field can be added
// without orphaning layouts already saved.
extension LCHomeLayoutItem: Codable {
    private enum CodingKeys: String, CodingKey {
        case kind, appID, folder
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        let kind = try container.decode(String.self, forKey: .kind)
        if kind == "folder" {
            self = .folder(try container.decode(LCHomeFolder.self, forKey: .folder))
        } else {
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
        }
    }
}

/// The stored layout: just the items, in order.
private struct LCHomeLayoutData: Codable {
    var items: [LCHomeLayoutItem]
}

/// Owns the layout, saves every change, and keeps it
/// in step with the apps that actually exist: a newly
/// installed app joins the end (as on iOS), an
/// uninstalled one leaves wherever it was, and a folder
/// left with one app — or none — dissolves back into
/// the desktop.
final class LCHomeLayoutStore: ObservableObject {
    @Published private(set) var items: [LCHomeLayoutItem] = []

    private static let storageKey = "LCHomeLayoutV1"
    private var defaults: UserDefaults { LCUtils.appGroupUserDefault }

    init() {
        if let data = defaults.data(forKey: Self.storageKey),
           let decoded = try? JSONDecoder().decode(LCHomeLayoutData.self, from: data) {
            items = decoded.items
        }
    }

    private func save() {
        if let data = try? JSONEncoder().encode(LCHomeLayoutData(items: items)) {
            defaults.set(data, forKey: Self.storageKey)
        }
    }

    private func update(_ mutate: (inout [LCHomeLayoutItem]) -> Void) {
        var next = items
        mutate(&next)
        guard next != items else { return }
        items = next
        save()
    }

    // MARK: Keeping in step with the installed apps

    /// Reconciles the layout with the visible apps, in
    /// the order given (the sort order, which is also
    /// the order a first launch seeds the desktop in).
    /// Apps already placed keep their place; new ones
    /// append at the end; vanished ones are dropped,
    /// dissolving any folder they leave too small.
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
        update { items in
            guard prune else {
                let placed = Set(items.flatMap { $0.allAppIDs })
                for appID in visibleAppIDs where !placed.contains(appID) {
                    items.append(.app(appID))
                }
                return
            }
            var placed = Set<String>()
            var next: [LCHomeLayoutItem] = []
            for item in items {
                switch item {
                case .app(let appID):
                    if visible.contains(appID), !placed.contains(appID) {
                        placed.insert(appID)
                        next.append(item)
                    }
                case .folder(var folder):
                    folder.appIDs = folder.appIDs.filter {
                        visible.contains($0) && !placed.contains($0)
                    }
                    for appID in folder.appIDs { placed.insert(appID) }
                    if folder.appIDs.count >= 2 {
                        next.append(.folder(folder))
                    } else if let only = folder.appIDs.first {
                        // One app left: the folder is gone
                        // and the app stands in its place.
                        next.append(.app(only))
                    }
                }
            }
            for appID in visibleAppIDs where !placed.contains(appID) {
                placed.insert(appID)
                next.append(.app(appID))
            }
            items = next
        }
    }

    // MARK: Moving things around

    /// Moves the item with `itemID` so it lands at
    /// `targetIndex` in the final order (clamped).
    func move(itemID: String, toIndex targetIndex: Int) {
        update { items in
            guard let from = items.firstIndex(where: { $0.id == itemID }) else { return }
            let item = items.remove(at: from)
            let to = min(max(targetIndex, 0), items.count)
            items.insert(item, at: to)
        }
    }

    /// Drops one app onto another item: onto an app it
    /// makes a new folder in that app's place (the
    /// target first, as on iOS), onto a folder it joins
    /// the end of that folder. Returns the folder's id
    /// when a folder was made or joined, else nil.
    @discardableResult
    func dropApp(_ appID: String, ontoItemID targetID: String) -> String? {
        var result: String?
        update { items in
            guard let from = items.firstIndex(where: { $0.appID == appID }),
                  let target = items.firstIndex(where: { $0.id == targetID }),
                  from != target else { return }
            let targetItem = items[target]
            items.remove(at: from)
            // The target's place after the removal.
            let targetPlace = items.firstIndex(where: { $0.id == targetID }) ?? items.count
            switch targetItem {
            case .app(let targetAppID):
                let folder = LCHomeFolder(id: UUID().uuidString,
                                          name: "文件夹",
                                          appIDs: [targetAppID, appID])
                if targetPlace < items.count {
                    items[targetPlace] = .folder(folder)
                } else {
                    items.append(.folder(folder))
                }
                result = folder.id
            case .folder(var folder):
                folder.appIDs.append(appID)
                if targetPlace < items.count {
                    items[targetPlace] = .folder(folder)
                } else {
                    items.append(.folder(folder))
                }
                result = folder.id
            }
        }
        return result
    }

    /// Takes an app out of its folder and puts it on the
    /// desktop just after the folder. A folder left with
    /// one app dissolves into that app in the folder's
    /// place; an emptied folder simply goes. Returns
    /// true while the folder still exists afterwards.
    @discardableResult
    func removeFromFolder(appID: String, folderID: String) -> Bool {
        var folderSurvives = false
        update { items in
            guard let place = items.firstIndex(where: { $0.folder?.id == folderID }),
                  var folder = items[place].folder,
                  folder.appIDs.contains(appID) else { return }
            folder.appIDs.removeAll { $0 == appID }
            if folder.appIDs.count >= 2 {
                items[place] = .folder(folder)
                items.insert(.app(appID), at: place + 1)
                folderSurvives = true
            } else if let only = folder.appIDs.first {
                items[place] = .app(only)
                items.insert(.app(appID), at: place + 1)
            } else {
                items[place] = .app(appID)
            }
        }
        return folderSurvives
    }

    /// Reorders inside a folder: the app lands at
    /// `targetIndex` within the folder (clamped).
    func moveInFolder(appID: String, folderID: String, toIndex targetIndex: Int) {
        update { items in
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
        update { items in
            guard let place = items.firstIndex(where: { $0.folder?.id == folderID }),
                  var folder = items[place].folder else { return }
            folder.name = trimmed
            items[place] = .folder(folder)
        }
    }

    /// Dissolves a folder where it stands: its apps
    /// take its place on the desktop, in order.
    func dissolveFolder(folderID: String) {
        update { items in
            guard let place = items.firstIndex(where: { $0.folder?.id == folderID }),
                  let folder = items[place].folder else { return }
            items.replaceSubrange(place...place, with: folder.appIDs.map { .app($0) })
        }
    }

    func folder(withID folderID: String) -> LCHomeFolder? {
        items.compactMap { $0.folder }.first { $0.id == folderID }
    }
}
