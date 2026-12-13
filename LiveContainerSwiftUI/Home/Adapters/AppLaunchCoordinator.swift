//
//  AppLaunchCoordinator.swift
//  LiveContainerSwiftUI
//
//  Adapter for the transplanted old-zc Home Screen (§57): the desktop
//  talks to an AppLaunchCoordinator with old zc's interface, and this
//  forwards to the fork's existing machinery — LCAppListView's serial
//  install queue, its uninstall, and LCAppModel.runApp with the launch
//  zoom hook. LCAppListView registers the closures that reach its
//  view state; everything else is done here directly.
//

import Combine
import SwiftUI

@MainActor
@Observable
final class AppLaunchCoordinator {
    /// The installed apps and the hidden-app state the flows work on.
    @ObservationIgnored let sharedModel: SharedModel
    /// The fork's download/install progress, which the installing icon
    /// and the download capsule both read.
    @ObservationIgnored let downloadHelper: DownloadHelper

    /// Runs after every install, replace and removal (old zc). Nothing
    /// in the fork needs it yet; kept for interface parity.
    @ObservationIgnored var onAppsChanged: @MainActor () -> Void = {}

    /// The error to show. Setting it forwards to LCAppListView's error
    /// alert (the fork's presentation shell) and clears, so the same
    /// message can be shown again.
    var errorMessage: String? {
        didSet {
            guard let message = errorMessage else { return }
            errorMessage = nil
            onError?(message)
        }
    }

    /// Whether an IPA is being installed: downloaded, unpacked, moved
    /// in and signed. Mirrors the fork install queue's session state.
    private(set) var isInstalling = false
    /// How far unpacking and signing the current IPA has come, 0 to 1.
    private(set) var installProgress: Float = 0

    /// Goes up by one each time an app asks to close the screen that
    /// shows its settings. In the fork that request arrives through
    /// LCAppModelDelegate.closeNavigationView, which LCAppListView
    /// handles by closing the presented screen directly, so this
    /// stays 0; kept for interface parity with old zc.
    private(set) var appSettingsCloseRequests = 0

    // Closures into LCAppListView's view state, registered by it.
    @ObservationIgnored var onError: (@MainActor (String) -> Void)?
    @ObservationIgnored var enqueueInstallJob: (@MainActor (InstallJob) -> Void)?
    @ObservationIgnored var installFromPlistHandler: (@MainActor (String) async -> Void)?
    @ObservationIgnored var uninstallHandler: (@MainActor (LCAppModel, Bool) async -> Void)?

    @ObservationIgnored private var cancellables = Set<AnyCancellable>()

    init(sharedModel: SharedModel, downloadHelper: DownloadHelper) {
        self.sharedModel = sharedModel
        self.downloadHelper = downloadHelper
        downloadHelper.$isInstallSessionActive
            .combineLatest(downloadHelper.$isDownloading)
            .receive(on: DispatchQueue.main)
            .sink { [weak self] sessionActive, downloading in
                MainActor.assumeIsolated {
                    self?.isInstalling = sessionActive || downloading
                }
            }
            .store(in: &cancellables)
        downloadHelper.$installProgressPercentage
            .receive(on: DispatchQueue.main)
            .sink { [weak self] progress in
                MainActor.assumeIsolated {
                    self?.installProgress = progress
                }
            }
            .store(in: &cancellables)
    }

    // MARK: Installing

    /// Installs the IPA picked in Files, through the fork's serial
    /// install queue (which also handles the replace question).
    func startInstallApp(_ fileUrl: URL) async {
        enqueueInstallJob?(.file(fileUrl))
    }

    /// Installs from a link the person typed: an `itms-services://`
    /// link through its manifest, anything else as the IPA's own
    /// address, queued like every other install in the fork.
    func install(fromAddress address: String) async {
        if let url = URL(string: address), url.scheme?.lowercased() == "itms-services" {
            await installFromPlistHandler?(address)
        } else {
            enqueueInstallJob?(.url(urlStr: address, name: nil, iconURL: nil,
                                     autoReplace: false, bundleID: nil, version: nil))
        }
    }

    // MARK: Removing

    /// Uninstalls an app, deleting its data containers too when asked,
    /// through LCAppListView's existing uninstall.
    func uninstall(_ app: LCAppModel, deletingData: Bool) async {
        guard !app.isAppRunning else { return }
        await uninstallHandler?(app, deletingData)
        onAppsChanged()
    }

    // MARK: Launching

    /// Opens an app tapped on the Home Screen (old zc semantics, on the
    /// fork's launch path): a running app's window comes forward — into
    /// a waiting split half when one was requested for it — a locked app
    /// asks for Face ID first, then the app runs as its settings say,
    /// with JIT when `forceJIT` asks and in a window when `multitask`
    /// asks. `willLaunch` runs just before turning into the app the
    /// classic way, after signing, so the Home Screen can zoom into it.
    /// Returns whether the app opened or came forward.
    @discardableResult
    func open(_ app: LCAppModel, forceJIT: Bool? = nil, multitask: Bool? = nil,
              willLaunch: (@MainActor () async -> Void)? = nil) async -> Bool {
        if let folderName = app.uiSelectedContainer?.folderName,
           MultitaskManager.isUsing(container: folderName) {
            var found = false
            if #available(iOS 16.1, *) {
                found = MultitaskWindowManager.openExistingAppWindow(dataUUID: folderName)
            }
            if !found {
                found = MultitaskDockManager.shared.bringMultitaskViewToFront(uuid: folderName)
            }
            if found {
                // A split half was requested for this app: its existing
                // window moves there instead of just coming forward.
                LCWindowSnapManager.shared.claimPendingSplitSlot(forDataUUID: folderName)
                return true
            }
        }

        // Opening an app can quit to turn into it, which would cut an
        // install short.
        guard !isInstalling else {
            errorMessage = "zc.install.busy".loc
            return false
        }

        if app.appInfo.isLocked && !sharedModel.isHiddenAppUnlocked {
            do {
                guard try await LCUtils.authenticateUser() else {
                    return false
                }
            } catch {
                errorMessage = error.localizedDescription
                return false
            }
        }

        do {
            try await app.runApp(multitask: multitask, forceJIT: forceJIT, willLaunch: willLaunch)
            return true
        } catch {
            errorMessage = error.localizedDescription
            return false
        }
    }
}
