//
//  ContentView.swift
//  LiveContainerSwiftUI
//
//  Created by s s on 2024/8/21.
//

import Combine
import SwiftUI
import UniformTypeIdentifiers

class SearchContext: ObservableObject {
    @Published var query: String = ""
    @Published var debouncedQuery: String = ""
    @Published var isTyping: Bool = false

    private var cancellables = Set<AnyCancellable>()

    init() {
        $query
            .debounce(for: .seconds(0.2), scheduler: DispatchQueue.main)
            .sink { [weak self] value in
                self?.isTyping = true
                self?.debouncedQuery = value
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) {
                    self?.isTyping = false
                }
            }
            .store(in: &cancellables)
    }
}

struct AppReplaceOption : Hashable {
    var isReplace: Bool
    var nameOfFolderToInstall: String
    var appToReplace: LCAppModel?
}

/// Thrown inside installIpaFile when the user aborts the install
/// at a prompt (the replace choice's cancel button, or declining
/// the hidden-app unlock): the job then ends quietly — it is
/// neither an error nor a success. The perform* wrappers catch it
/// and flag it for the install queue (Ann 2026-11-24: cancelling
/// the replace prompt still showed the success card, because the
/// old code returned silently and the queue counted any job
/// without an error as installed).
struct InstallUserAbort : Error {}

/// One unit of install work for the serial install pipeline.
/// Every install entry point (source install, update-all, manual
/// URL, itms-services plist, picked IPA file) enqueues a job here
/// instead of installing directly, and a single processor drains
/// the queue one job at a time — so a request that arrives while
/// another install is running waits its turn instead of being
/// silently dropped by the old busy gate (Ann 2026-11-24).
enum InstallJob {
    case url(urlStr: String, name: String?, iconURL: URL?, autoReplace: Bool, bundleID: String?, version: String?)
    case file(URL)

    /// Identity used to drop duplicate requests (e.g. update-all
    /// tapped twice): the same URL or file is never queued twice.
    var dedupeKey: String {
        switch self {
        case .url(let urlStr, _, _, _, _, _):
            return "url:\(urlStr)"
        case .file(let fileUrl):
            return "file:\(fileUrl.path)"
        }
    }

    /// Human-readable name for progress and the batch summary.
    var displayName: String {
        switch self {
        case .url(let urlStr, let name, _, _, _, _):
            return name ?? URL(string: urlStr)?.lastPathComponent ?? urlStr
        case .file(let fileUrl):
            return fileUrl.lastPathComponent
        }
    }
}

struct LCAppListView : View, LCAppBannerDelegate, LCAppModelDelegate {
    @State var didAppear = false
    // ipa choosing stuff
    @State var choosingIPA = false
    @State var errorShow = false
    @State var errorInfo = ""
    
    // ipa installing stuff
    @State var installprogressVisible = false
    // (install progress percentage lives on DownloadHelper now —
    // see LCDownloadView.swift)
    @State var installObserver : NSKeyValueObservation?

    // serial install queue (used by the sources page's "update all")
    @State var installQueue: [InstallJob] = []
    @State var currentInstallJobKey: String? = nil
    // Per-session tallies for the end-of-batch summary: errors a
    // job raises are collected instead of popping one alert per
    // failure while the queue is still running.
    @State var sessionTotalJobs = 0
    @State var sessionFailures: [(jobKey: String, name: String, error: String)] = []
    @State var sessionSuccesses: [(name: String, isUpdate: Bool, version: String?, bundleID: String?, isLocalFile: Bool)] = []
    @State var sessionWasCancelled = false
    @State var sessionAbortedJobs = 0
    // Set by the perform* wrappers when installIpaFile aborted at
    // a user prompt; consumed by the queue for that job.
    @State var lastInstallAborted = false
    // Identity of the app installIpaFile most recently parsed,
    // so a finished job can register its package in the
    // downloads library with real metadata (name/version/icon).
    @State var lastInstalledBundleID: String? = nil
    @State var lastInstalledVersion: String? = nil
    @State var lastInstalledName: String? = nil
    @State var batchSummaryShow = false
    @State var batchSummaryText = ""
    @State var isInstallQueueRunning = false
    // when true, the next install silently replaces the same-bundle app
    // instead of asking which bundle to replace
    @State var autoReplaceNextInstall = false

    @State var webViewOpened = false
    @State var webViewURL : URL = URL(string: "about:blank")!
    @StateObject private var webViewUrlInput = InputHelper()
    
    @EnvironmentObject var downloadHelper: DownloadHelper
    @StateObject private var installUrlInput = InputHelper()
    
    @State private var jitLog = ""
    @StateObject private var jitAlert = YesNoHelper()
    
    @StateObject private var runWhenMultitaskAlert = YesNoHelper()
    
    @StateObject private var generatedIconStyleSelector = AlertHelper<GeneratedIconStyle>()
    
    @State var safariViewOpened = false
    @State var safariViewURL = URL(string: "https://google.com")!
    
    @State private var navigateTo : AnyView?
    @State private var isNavigationActive = false
    
    @State private var helpPresent = false
    // zContainer-style home edit mode (2026-12-12):
    // "编辑主屏幕" in an icon's long-press menu makes
    // the grid jiggle and reveals the edit controls
    // where the status bar was, and so do dragging an
    // icon out of its menu and long-pressing empty
    // desktop. A long press on an icon alone never
    // does: it opens the menu.
    @State private var isHomeEditMode = false
    @State private var enterEditWorkItem: DispatchWorkItem?
    /// When edit mode last started, so a blank-desktop
    /// tap in its first beat (the release of the long
    /// press that entered it) does not end it again.
    @State private var homeEditEnteredAt: Date?
    
    // The desktop's arrangement (order + folders),
    // the page showing, and the layout store that
    // persists both across launches.
    @StateObject private var homeLayoutStore = LCHomeLayoutStore()
    @State private var homePage = 0
    // The one icon being dragged in edit mode, shared
    // between the desktop pages and the Dock, and
    // whether the search pill is showing its page
    // dots because the pages just moved.
    @StateObject private var homeDragCoordinator = LCHomeDragCoordinator()
    @GestureState private var dockDragTouchActive = false
    @State private var dockDragEndedNormally = false
    @State private var pillDotsWorkItem: DispatchWorkItem?
    /// A swipe's offset and fractional page: written
    /// by the grid's page swipe, observed only by
    /// the pages row and the pill host, so a swipe
    /// frame re-renders neither this list nor the
    /// grid. (It was @State here, and every frame of
    /// every swipe re-evaluated both trees.)
    @State private var homePagingModel = LCHomePagingModel()
    // No Settings rebound state: the panel's one
    // close spring overshoots into a briefly
    // swollen gear and settles as the plain icon
    // (zc has no second bounce after it lands).
    // zContainer 1:1 home (2026-12-12): wallpaper
    // picker, and Settings zooming out of its icon
    // wherever it stands — its frame in the Dock or
    // on the desktop, and how far that morph has
    // come, so the icon layer can sink back in
    // step with it. The wallpaper itself never
    // moves, blurs or dims (the full-screen blur
    // stuttered on device); only the icons scale.
    @State private var wallpaperPickerPresent = false
    @State private var isSearching = false
    /// Icon frames reported by layout, in a box
    /// nothing observes (LCHomeFrameBox): they are
    /// read at tap/drag time, and @State storage
    /// re-rendered the whole list on every reported
    /// move while jiggling or dragging.
    @StateObject private var iconFrames = LCHomeFrameBox()
    @State private var settingsBackdropProgress: Double = 0
    @State private var isFolderOpen = false
    @EnvironmentObject private var sourcesViewModel: AltStoreSourcesViewModel
    // Settings' icon hidden, driven by the zoom
    // presentation itself (its iconHidden binding):
    // the presentation knows the morph's exact
    // beats — hidden from the moment the gear
    // starts travelling, back the moment it lands
    // — where showSettingsSheet only knew the
    // panel was asked for. The desktop and Dock
    // read this, not the sheet flag.
    @State private var settingsIconHidden = false

    // The desktop is always the zContainer-style
    // paging grid now; there is no list layout or
    // sort menu to switch to.
    @EnvironmentObject private var sharedModel : SharedModel
    @EnvironmentObject private var sharedAppSortManager : LCAppSortManager
    
    // Keep installed packages in the downloads library
    // (Ann 2026-11-27 setting; turning the downloads page
    // off forces it off in the settings UI).
    @AppStorage("LCSaveDownloadedPackages") var saveDownloadedPackages = true
    @AppStorage("LCMultitaskMode", store: LCUtils.appGroupUserDefault) var multitaskMode: MultitaskMode = .virtualWindow
    // Icons follow the appearance setting itself:
    // manual light/dark pick that artwork whatever the
    // system (or this window's override) says, automatic
    // follows the system through colorScheme. Observing
    // the stored mode here is what makes the desktop,
    // Dock, folders and search flip the moment the
    // setting changes, with no restart and no waiting
    // for the window override to reach this view.
    @Environment(\.colorScheme) private var colorScheme
    @AppStorage(LCAppearance.defaultsKey, store: LCUtils.appGroupUserDefault)
    private var appearanceModeRawValue = LCAppearanceMode.automatic.rawValue
    private var darkModeIcon: Bool {
        LCAppearance.isDarkIcon(modeRawValue: appearanceModeRawValue,
                                systemIsDark: colorScheme == .dark)
    }
    // Settings' drag-diagnostics toggle, off by
    // default: while on, a small readout at the
    // desktop's top shows the drag judgement's
    // coordinates and candidate state for screenshots.
    @AppStorage("LCHomeDragDiagnostics") private var homeDragDiagnostics = false

    @State private var isViewAppeared = false
    
    // StateObject for the same reason as in LCSourcesView: an
    // ObservedObject with a default instance is replaced whenever
    // the parent re-creates this view, wiping the search query.
    @StateObject private var searchContext = SearchContext()
    var sortedApps: [LCAppModel] {
        return sharedAppSortManager.sortedApps
    }
    
    var sortedHiddenApps: [LCAppModel] {
        return sharedAppSortManager.sortedHiddenApps
    }
    
    var filteredApps: [LCAppModel] {
        let apps = sortedApps
        if searchContext.debouncedQuery.isEmpty {
            return apps
        } else {
            return apps.filter { app in
                app.appInfo.displayName().localizedCaseInsensitiveContains(searchContext.debouncedQuery) ||
                app.appInfo.bundleIdentifier()!.localizedCaseInsensitiveContains(searchContext.debouncedQuery)
            }
        }
    }
    
    // The navigation shell on its own, so `body`
    // below is only the presentation modifiers hung
    // off it: one expression carrying both was
    // needlessly hard for the type checker.
    private var homeNavigationView: some View {
        NavigationView {
            GeometryReader { geo in
                // The window's own top inset, in case the
                // geometry reader (which ignores the
                // container safe area so the desktop runs
                // edge to edge) reports none. The keyboard
                // region is ignored too: the desktop's
                // size must not shrink for a keyboard —
                // renaming a folder scaled the whole
                // desktop up as the geometry reader
                // contracted. Search's field rides above
                // the keyboard by its own tracked height
                // (LCHomeSearchView), and the folder
                // block stays centred where it was.
                let windowTop: CGFloat = UIApplication.shared.connectedScenes
                    .compactMap { $0 as? UIWindowScene }
                    .flatMap { $0.windows }
                    .first { $0.isKeyWindow }?.safeAreaInsets.top ?? 0
                homeScreen(size: geo.size, safeTop: max(geo.safeAreaInsets.top, windowTop))
            }
            .ignoresSafeArea([.container, .keyboard])
            .onAppear {
                if !didAppear {
                    onAppear()
                }
            }
            .navigationTitle("")
            .navigationBarTitleDisplayMode(.inline)
            .modifier(LCHomeNavBarHidden(hidden: true))
        }
        .onReceive(sharedModel.$apps, perform: syncHomeLayout)
    }

    /// Model-level layout sync (old zc's syncApps):
    /// the desktop layout follows the app list even
    /// when an install finishes under Settings or a
    /// guest window, where the grid's own onChange
    /// can be coalesced away.
    private func syncHomeLayout(with apps: [LCAppModel]) {
        // Hidden apps included: reconcile prunes
        // what it is not told about, and hiding an
        // app must not erase its desktop place
        // (later icons shifted a page forward).
        let visibleAppIDs: [String] = (apps + sharedModel.hiddenApps)
            .compactMap { $0.appInfo.relativeBundlePath }
        // Animated like the grid's own reconcile, so
        // an install finishing under Settings or a
        // guest window still settles its icon in with
        // reflow when the desktop is next seen, and
        // an uninstall's neighbors close up.
        withAnimation(LCHomeDesign.reflow) {
            homeLayoutStore.reconcile(
                visibleAppIDs: visibleAppIDs,
                prune: sharedModel.multiLCStatus != 2)
        }
    }

    var body: some View {
        homeNavigationView
        .navigationViewStyle(StackNavigationViewStyle())
        .alert("lc.common.error".loc, isPresented: Binding(
            // While the install queue is running, error alerts are
            // held back and collected by the processor — one alert
            // per failed download in a batch was a popup storm.
            // They surface once when the session ends (see
            // reportSessionResults).
            get: { errorShow && !isInstallQueueRunning },
            set: { errorShow = $0 }
        )){
            Button("lc.common.ok".loc, action: {
            })
            Button("lc.common.copy".loc, action: {
                copyError()
            })
        } message: {
            Text(errorInfo)
        }
        .alert("lc.install.batchSummary.title".loc, isPresented: $batchSummaryShow) {
            Button("lc.common.ok".loc, action: {
            })
            Button("lc.common.copy".loc, action: {
                UIPasteboard.general.string = batchSummaryText
            })
        } message: {
            Text(batchSummaryText)
        }
        .betterFileImporter(isPresented: $choosingIPA, types: [.ipa, .tipa], multiple: false, callback: { fileUrls in
            enqueueInstall(.file(fileUrls[0]))
        }, onDismiss: {
            choosingIPA = false
        })
        .alert("lc.webView.runApp".loc, isPresented: $runWhenMultitaskAlert.show) {
            Button(role: .destructive) {
                runWhenMultitaskAlert.close(result: true)
            } label: {
                Text("lc.common.continue".loc)
            }
            Button("lc.common.cancel".loc, role: .cancel) {
                runWhenMultitaskAlert.close(result: false)
            }
        } message: {
            Text("lc.appBanner.confirmRunWhenMultitasking".loc)
        }
        .alert("lc.appList.generatedIconStyleSelector.title".loc, isPresented:$generatedIconStyleSelector.show) {
            Button {
                generatedIconStyleSelector.close(result: .Light)
            } label: {
                Text("lc.appList.generatedIconStyleSelector.light".loc)
            }
            Button {
                generatedIconStyleSelector.close(result: .Dark)
            } label: {
                Text("lc.appList.generatedIconStyleSelector.dark".loc)
            }
            Button {
                generatedIconStyleSelector.close(result: .Original)
            } label: {
                Text("lc.appList.generatedIconStyleSelector.original".loc)
            }
            Button("lc.common.cancel".loc, role: .cancel) {
                generatedIconStyleSelector.close(result: nil)
            }
        }
        .textFieldAlert(
            isPresented: $webViewUrlInput.show,
            title:  "lc.appList.enterUrlTip".loc,
            text: $webViewUrlInput.initVal,
            placeholder: "scheme://",
            action: { newText in
                webViewUrlInput.close(result: newText)
            },
            actionCancel: {_ in
                webViewUrlInput.close(result: nil)
            }
        )
        .textFieldAlert(
            isPresented: $installUrlInput.show,
            title:  "lc.appList.installUrlInputTip".loc,
            text: $installUrlInput.initVal,
            placeholder: "https://",
            action: { newText in
                installUrlInput.close(result: newText)
            },
            actionCancel: {_ in
                installUrlInput.close(result: nil)
            }
        )
        .sheet(isPresented: $jitAlert.show, onDismiss: {
            jitAlert.close(result: false)
        }) {
            JITEnablingModal
        }
        .onChange(of: jitAlert.show) { newValue in
            sharedModel.isJITModalOpen = newValue
        }
        .fullScreenCover(isPresented: $webViewOpened) {
            LCWebView(url: $webViewURL, isPresent: $webViewOpened, itmsServicesHandler: { urlStr in
                await installFromPlist(urlStr: urlStr)
            })
        }
        .fullScreenCover(isPresented: $safariViewOpened) {
            SafariView(url: $safariViewURL)
        }
        .sheet(isPresented: $helpPresent) {
            LCHelpView(isPresent: $helpPresent)
        }
        .onAppear() {
            if !isViewAppeared {
                if let webpageUrlStr = UserDefaults.standard.string(forKey: "webPageToOpen") {
                    Task { await openWebView(urlString: webpageUrlStr) }
                    UserDefaults.standard.set(nil, forKey: "webPageToOpen")
                }
                
                guard sharedModel.selectedTab == .apps, let link = sharedModel.deepLink else { return }
                sharedModel.deepLink = nil
                handleURL(url: link)
                isViewAppeared = true
            }
        }
        .onChange(of: sharedModel.deepLink) { link in
            guard sharedModel.selectedTab == .apps, let link else { return }
            sharedModel.deepLink = nil
            handleURL(url: link)
        }
        .onChange(of: sharedModel.selectedTab) { tab in
            // Sources' "launch installed app" sets deepLink
            // before switching back to .apps, so the
            // deepLink change above can be guarded out;
            // with no tab bar there is no tab-switch
            // onAppear to catch it later, so handle it here.
            guard tab == .apps, let link = sharedModel.deepLink else { return }
            sharedModel.deepLink = nil
            handleURL(url: link)
        }
        .onDrop(of: [.url], isTargeted: nil) { providers in
            guard let provider = providers.first else { return false }
            _ = provider.loadObject(ofClass: URL.self) { url, error in
                guard let url else { return }
                Task {
                    guard let urlToOpen = await webViewUrlInput.open(initVal: url.absoluteString), urlToOpen != "" else {
                        return
                    }
                    await openWebView(urlString: urlToOpen)
                }
            }
            return true
        }
        .onReceive(NotificationCenter.default.publisher(for: NSNotification.InstallAppNotification)) { obj in
            if let obj2 = obj.object as? [String: Any], let installUrl = obj2["url"] as? URL {
                let autoReplace = obj2["autoReplace"] as? Bool ?? false
                enqueueInstall(.url(urlStr: installUrl.absoluteString, name: obj2["name"] as? String, iconURL: obj2["iconURL"] as? URL, autoReplace: autoReplace, bundleID: obj2["bundleID"] as? String, version: obj2["version"] as? String))
            }
        }
        .onReceive(NotificationCenter.default.publisher(for: NSNotification.InstallLocalFileNotification)) { obj in
            // Install tapped on the downloads page.
            if let fileUrl = obj.object as? URL {
                enqueueInstall(.file(fileUrl))
            }
        }
        .onReceive(NotificationCenter.default.publisher(for: NSNotification.InstallAppQueueNotification)) { obj in
            if let obj2 = obj.object as? [String: Any], let items = obj2["items"] as? [[String: Any]] {
                for item in items {
                    guard let url = item["url"] as? URL else { continue }
                    enqueueInstall(.url(urlStr: url.absoluteString, name: item["name"] as? String, iconURL: item["iconURL"] as? URL, autoReplace: true, bundleID: item["bundleID"] as? String, version: item["version"] as? String))
                }
            }
        }
        .onReceive(NotificationCenter.default.publisher(for: NSNotification.InstallCancelAllNotification)) { _ in
            // The user cancelled from the download capsule: drop
            // everything still waiting. The running job aborts
            // itself through DownloadHelper's cancelled flag.
            installQueue.removeAll()
            downloadHelper.queuedInstallCount = 0
            downloadHelper.clearAllSourceInstallStates()
        }
        .onReceive(NotificationCenter.default.publisher(for: NSNotification.InstallCancelJobNotification)) { obj in
            // One app's download cancelled from its source row
            // (Ann 2026-11-25): a waiting job just leaves the
            // queue; the running one is stopped through the
            // helper's per-job cancel, which leaves the rest of
            // the queue alone.
            guard let bundleID = obj.object as? String else { return }
            if let idx = installQueue.firstIndex(where: { job in
                if case .url(_, _, _, _, let bid, _) = job { return bid == bundleID }
                return false
            }) {
                installQueue.remove(at: idx)
                downloadHelper.queuedInstallCount = installQueue.count
                downloadHelper.clearSourceInstallState(bundleID)
            } else if downloadHelper.activeSourceBundleID == bundleID {
                downloadHelper.cancelCurrentJob()
            }
        }
        .onReceive(NotificationCenter.default.publisher(for: NSNotification.InstallPrioritizeJobNotification)) { obj in
            // Move one waiting job to the front of the queue
            // (Ann 2026-11-25, App Store's Prioritize Download).
            guard let bundleID = obj.object as? String,
                  let idx = installQueue.firstIndex(where: { job in
                      if case .url(_, _, _, _, let bid, _) = job { return bid == bundleID }
                      return false
                  }), idx > 0 else { return }
            let job = installQueue.remove(at: idx)
            installQueue.insert(job, at: 0)
        }
        .onReceive(NotificationCenter.default.publisher(for: NSNotification.ShowInstallSummaryNotification)) { _ in
            // Tapped on the batch-with-failures success card.
            if !batchSummaryText.isEmpty {
                batchSummaryShow = true
            }
        }
        .onReceive(NotificationCenter.default.publisher(for: NSNotification.OpenInstalledAppNotification)) { obj in
            // The success card's Open button.
            if let bundleID = obj.object as? String {
                Task { await launchAppWithBundleId(bundleId: bundleID, container: nil) }
            }
        }
        .lcWallpaperPicker(isPresented: $wallpaperPickerPresent)
        .modifier(LCSettingsZoomPresentation(
            isPresented: $sharedModel.showSettingsSheet,
            iconFrame: {
                // Wherever Settings stands: its Dock
                // slot, or its place on the desktop.
                if homeLayoutStore.settingsInDock {
                    return iconFrames.frames["settings"]
                }
                return iconFrames.settingsFrame
            },
            isDarkIcon: darkModeIcon,
            backdropProgress: $settingsBackdropProgress,
            iconHidden: $settingsIconHidden,
            onDismiss: {
                sharedModel.settingsDestination = nil
                if sharedModel.selectedTab != .apps {
                    sharedModel.selectedTab = .apps
                }
                // The panel has landed back in its
                // icon in the one close spring,
                // whichever way out was taken — X,
                // edge swipe or the binding. Nothing
                // rebounds after it.
            }
        ) {
            LCSettingsView()
                .environmentObject(sharedModel)
                .environmentObject(downloadHelper)
                .environmentObject(sourcesViewModel)
        })
        // Edit mode's controls take the status bar's
        // place, and an open folder has none either,
        // as in the screenshots. The preference sits
        // on this outermost view, not inside the
        // NavigationView where UIKit's status-bar
        // chain (hosting -> navigation -> content)
        // kept missing it, and the probe beside it
        // makes the hiding stick even after the
        // multitask window host has pinned the status
        // bar visible (see LCHomeStatusBarVisibility).
        // A sheet over the desktop (Settings, the
        // wallpaper or IPA picker) keeps its status
        // bar; hiding resumes when it closes.
        .modifier(LCHomeStatusBarHiddenPreference(isHidden: homeStatusBarHidden))
        .background(LCHomeStatusBarVisibility(isHidden: homeStatusBarHidden))

    }

    /// Whether the status bar is hidden for the
    /// desktop right now.
    private var homeStatusBarHidden: Bool {
        (isHomeEditMode || isFolderOpen)
            && !sharedModel.showSettingsSheet
            && !choosingIPA
            && !wallpaperPickerPresent
            && !isSearching
    }
    
    var JITEnablingModal : some View {
        NavigationView {
            ScrollViewReader { proxy in
                ScrollView {
                    Text("lc.appBanner.waitForJitMsg".loc)
                        .padding(.vertical)
                        .id(0)
                    
                    HStack {
                        Text(jitLog)
                            .font(.system(size: 12).monospaced())
                            .fixedSize(horizontal: false, vertical: false)
                            .textSelection(.enabled)
                        Spacer()
                    }
                    
                }
                .frame(maxWidth: .infinity)
                .padding(.horizontal)
                .onAppear {
                    proxy.scrollTo(0)
                }
            }
            .navigationTitle("lc.appBanner.waitForJitTitle".loc)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button("lc.common.cancel".loc, role: .cancel) {
                        jitAlert.close(result: false)
                    }
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button {
                        jitAlert.close(result: true)
                    } label: {
                        Text("lc.appBanner.jitLaunchNow".loc)
                    }
                }
            }
        }
    }
    
    func onAppear() {
        for app in sharedModel.apps {
            app.delegate = self
        }
        for app in sharedModel.hiddenApps {
            app.delegate = self
        }
        didAppear = true
    }

    // MARK: - Home screen

    /// The whole desktop, full screen over the
    /// wallpaper: paging icons, the search pill and
    /// Dock pinned to the bottom by the measured
    /// HomePhoneLayout distances (Dock dockInset off
    /// the screen's bottom edge, pill center
    /// pillAboveDock above the Dock's top — not a
    /// safe-area inset, which floated the Dock too
    /// high), edit controls where the status bar was
    /// in edit mode, and the search layer above all.
    /// Hidden apps page after the desktop's pages;
    /// there is no app counter and no sort or layout
    /// button anywhere on it.
    func homeScreen(size: CGSize, safeTop: CGFloat) -> some View {
        let layout = LCHomeDesign.layout(screenSize: size)
        let strictHiding = LCUtils.appGroupUserDefault.bool(forKey: "LCStrictHiding")
        let hiddenVisible = !sharedModel.hiddenApps.isEmpty
            && (!strictHiding || sharedModel.isHiddenAppUnlocked)
        let visibleIDs = Set(sortedApps.compactMap { $0.appInfo.relativeBundlePath })
        let resolvableItems = homeLayoutStore.items.filter { item in
            item.isSettings || item.isEmpty || item.widget != nil
                || item.allAppIDs.contains { visibleIDs.contains($0) }
        }
        // An install in flight holds its landing slot
        // on the desktop from the moment it is queued
        // (old zc HomeInstallingIcon), so the page it
        // lands on — and the pill's dots — count it.
        // Queued counts too, so the placeholder is
        // there from the enqueue itself, before the
        // processor's first beat; a plain library
        // download (isDownloading with no session and
        // no queue) is not an install and gets none.
        let isInstalling = downloadHelper.isInstallSessionActive
            || downloadHelper.queuedInstallCount > 0
        let installingProgress: Double = downloadHelper.isDownloading
            ? Double(downloadHelper.downloadProgress)
            : Double(downloadHelper.installProgressPercentage)
        // The Settings morph's sink, clamped: its
        // progress overshoots past both ends.
        let settingsSink = min(max(settingsBackdropProgress, 0), 1)
        let pageCount: Int = LCAppGridView.pageCount(
            items: resolvableItems,
            hiddenCount: sharedModel.hiddenApps.count,
            hiddenVisible: hiddenVisible,
            screenSize: size,
            installing: isInstalling
        )
        return ZStack {
            // The wallpaper is completely still while
            // Settings zooms out of its icon: no
            // scale, no blur, no dimming. Animating a
            // full-screen blur radius stuttered badly
            // on device, so the receding feel is the
            // icon layer's scale alone (below).
            LCHomeWallpaperView()
                .ignoresSafeArea()

            NavigationLink(
                destination: navigateTo,
                isActive: $isNavigationActive,
                label: { EmptyView() }
            )
            .hidden()

            // The icon layer: pages, Dock, pill and
            // edit controls. It alone sinks back a
            // little while Settings opens, so the
            // desktop reads as receding behind the
            // panel without the wallpaper moving.
            ZStack {
                LCAppGridView(
                    apps: sortedApps,
                    hiddenApps: sortedHiddenApps,
                    isHiddenUnlocked: sharedModel.isHiddenAppUnlocked,
                    strictHiding: strictHiding,
                    darkModeIcon: darkModeIcon,
                    actions: gridActions,
                    layoutStore: homeLayoutStore,
                    screenSize: size,
                    currentPage: $homePage,
                    isEditMode: isHomeEditMode,
                    pruneLayout: sharedModel.multiLCStatus != 2,
                    isSettingsIconHidden: settingsIconHidden,
                    onUnlockHidden: { Task { await authenticateUser() } },
                    onEnterEditMode: { enterHomeEditMode() },
                    onEnterEditModeAfterMenu: { enterHomeEditMode(afterMenu: true) },
                    onExitEditMode: { exitHomeEditMode(fromBlankTap: true) },
                    installingProgress: isInstalling ? installingProgress : nil,
                    installingIsDownloading: downloadHelper.isDownloading,
                    dragCoordinator: homeDragCoordinator,
                    pagingModel: homePagingModel,
                    onOpenSettingsHome: { openSettingsFromHomeIcon() },
                    onPagingChanged: { paging in
                        // Once at the swipe's lock and
                        // once at its end: hold the dots
                        // up while it runs, let them go
                        // after. Per-frame values travel
                        // through homePagingModel.
                        if paging {
                            holdPillDots()
                        } else {
                            releasePillDots()
                        }
                    },
                    onFolderOpenChanged: { open in
                        // Away with the folder zoom on
                        // open; back in a short fade once
                        // the shrink has landed (the grid
                        // calls this at those moments).
                        // Closing: no opacity fade on
                        // the Dock's glass — intermediate
                        // alpha loses the backdrop and
                        // renders black until it lands.
                        withAnimation(LCHomeDesign.folderZoom) {
                            isFolderOpen = open
                        }
                    },
                    onSettingsIconFrame: { frame in
                        // Only an on-screen frame counts:
                        // the Settings cell on another page
                        // reports a global frame a page-width
                        // off screen and overwrote the real
                        // one, so the morph shrank to a
                        // place off the desktop.
                        guard frame.minX >= -1, frame.minY >= -1,
                              frame.maxX <= size.width + 1,
                              frame.maxY <= size.height + 1,
                              frame.width > 20 else { return }
                        // Into the non-publishing box:
                        // reported on every layout pass,
                        // read only when Settings opens.
                        if let existing = iconFrames.settingsFrame,
                           existing.lcIsApproximatelyEqual(to: frame) {
                            return
                        }
                        iconFrames.settingsFrame = frame
                    }
                )

                if sharedModel.multiLCStatus == 2 {
                    VStack {
                        Spacer()
                        Text("lc.appList.manageInPrimaryTip".loc)
                            .font(.system(size: 13, weight: .medium))
                            .foregroundStyle(Color.white.opacity(0.85))
                            .shadow(color: LCHomeDesign.labelShadow, radius: LCHomeDesign.labelShadowRadius, y: 1)
                            .padding(.bottom, layout.dockInset + layout.dockHeight + layout.pillAboveDock + 24)
                    }
                }

                // An open folder takes the screen: both
                // step aside, as in the screenshots,
                // while edit mode's top controls stay.
                // They fade rather than unmount: a
                // folder opened under a drag held over
                // it must not tear down the Dock cell
                // whose gesture is carrying the icon.
                // Hit testing steps aside with them,
                // except mid-drag, where taking it away
                // would cancel that same gesture.
                if !isSearching {
                    homeDockAndPill(layout: layout, size: size, pageCount: pageCount)
                        .blur(radius: isFolderOpen ? 18 : 0)
                        .scaleEffect(isFolderOpen ? 0.97 : 1)
                        .allowsHitTesting(!isFolderOpen
                            || homeDragCoordinator.isDragging)
                        .accessibilityHidden(isFolderOpen)
                }

                if isHomeEditMode && !isSearching {
                    // Where the status bar was: the
                    // controls sit in its place and it
                    // hides (below), as iOS 26 does —
                    // centers 0.53 of its height down,
                    // ends 39/402 of the width in (old
                    // zc HomeEditControls metrics).
                    homeTopControls
                        .padding(.horizontal, max(size.width * 39 / 402, 16))
                        .frame(width: size.width)
                        .position(x: size.width / 2,
                                  y: max(safeTop * 0.53, 24))
                        .transition(.opacity
                            .combined(with: .scale(scale: 0.8, anchor: .top))
                            .combined(with: .offset(y: -8)))
                        .zIndex(10)
                }
            }
            .frame(width: size.width, height: size.height)
            // The morph's progress overshoots past
            // both ends; the icon layer's sink clamps
            // to it, so the layer never grows past
            // its rest size on the close overshoot.
            .scaleEffect(min(1 - settingsSink * 0.10, 1.015))
            .opacity(1 - settingsSink * 0.12)
            // Search stepping aside fades under
            // modeChange; the folder's Dock fade is
            // animated at its call site above, by
            // direction (zoom out, short fade back).
            .animation(LCHomeDesign.modeChange, value: isSearching)

            if isSearching {
                LCHomeSearchView(
                    query: $searchContext.query,
                    suggestions: dockApps + sortedApps.filter { app in !dockApps.contains(app) },
                    results: filteredApps,
                    darkModeIcon: darkModeIcon,
                    onLaunch: { app, frame in gridLaunchApp(app, from: frame) },
                    onClose: {
                        withAnimation(LCHomeDesign.modeChange) {
                            isSearching = false
                        }
                    }
                )
            }

            // The icon being dragged, above everything:
            // it follows the finger across pages and
            // between the desktop and the Dock, fading
            // into a folder preview as the hold arms.
            if homeDragCoordinator.isDragging {
                dragGhost(layout: layout, size: size)
                    // A fresh ghost per icon, so picking
                    // another up mid-flight lifts from
                    // rest instead of inheriting the
                    // last ghost's raised state.
                    .id(homeDragCoordinator.draggingItemID)
                    .allowsHitTesting(false)
                    .zIndex(30)
            }

            // Drag diagnostics, only while Settings'
            // toggle is on (off: not mounted, and the
            // grid writes nothing). The frame line is
            // the layout-stability check: edit on/off
            // must report the same Settings frame and
            // screen size in screenshots of both.
            if homeDragDiagnostics {
                LCHomeDiagnosticsOverlay(
                    diagnostics: homeDragCoordinator.diagnostics,
                    frameLine: diagnosticsFrameLine(size: size, safeTop: safeTop))
                    .position(x: size.width / 2, y: safeTop + 44)
                    .allowsHitTesting(false)
                    .zIndex(40)
                    .onAppear { homeDragCoordinator.diagnosticsEnabled = true }
                    .onDisappear { homeDragCoordinator.diagnosticsEnabled = false }
            }
        }
        .frame(width: size.width, height: size.height)
        // An icon dragged out of its long-press menu
        // lands here: the drop feeds edit mode's drag
        // from the first move, so the icon is in hand
        // as the menu lets go of it.
        .onDrop(of: [LCHomeMenuDrag.typeIdentifier], delegate: menuDropDelegate)
        .onChange(of: homePage) { _ in
            // The dots show for the turn. Their
            // fractional place is the paging model's,
            // settled by whoever turned the page (the
            // swipe's velocity spring, an edge turn,
            // a scrub, a clamp) — writing it again
            // here under a plain spring would override
            // the swipe settle's initial velocity.
            showPillDots()
        }
        .onChange(of: dockDragTouchActive) { active in
            // Dock drag cancelled by the system never
            // reaches onEnded; resolve where it stood
            // so isDragging/scroll-lock cannot stick.
            if !active {
                if dockDragEndedNormally {
                    dockDragEndedNormally = false
                } else if homeDragCoordinator.isDragging,
                          homeDragCoordinator.landing == nil,
                          homeDragCoordinator.source == .dock {
                    homeDragCoordinator.end(
                        location: homeDragCoordinator.location)
                }
            }
        }
        .onChange(of: isHomeEditMode) { editing in
            if !editing {
                // Wholly empty pages close up when edit
                // mode ends, as on iOS.
                homeLayoutStore.removeEmptyPages(
                    perPage: 4 * LCHomeDesign.rows(screenSize: size))
            }
        }
    }

    /// The diagnostics overlay's frame line: edit
    /// state, the screen size the layout formulas
    /// read, the safe-area top the edit controls
    /// read, and Settings' reported icon frame
    /// wherever it stands. Entering or leaving edit
    /// mode must change only the edit flag here.
    private func diagnosticsFrameLine(size: CGSize, safeTop: CGFloat) -> String {
        func num(_ value: CGFloat) -> String {
            String(format: "%.1f", Double(value))
        }
        let frame = homeLayoutStore.settingsInDock
            ? iconFrames.frames["settings"] : iconFrames.settingsFrame
        let frameText = frame.map {
            "\(num($0.minX)),\(num($0.minY)) \(num($0.width))x\(num($0.height))"
        } ?? "-"
        return "edit=\(isHomeEditMode ? 1 : 0) screen=\(num(size.width))x\(num(size.height)) "
            + "safeTop=\(num(safeTop)) settings=\(frameText) "
            + "inDock=\(homeLayoutStore.settingsInDock ? 1 : 0)"
    }

    /// Dock and pill over the icon layer, split
    /// out of homeScreen so neither expression
    /// carries the whole desktop at once.
    @ViewBuilder
    func homeDockAndPill(layout: LCHomePhoneLayout, size: CGSize, pageCount: Int) -> some View {
        // Dock and pill, pinned to the screen's
        // bottom edge. Their places do not move
        // in edit mode; the pill just shows the
        // page dots there instead of "搜索".
        VStack {
            Spacer()
            homeDock(layout: layout)
        }
        .padding(.bottom, layout.dockInset)
        .transition(.opacity)

        // The pill in its host, which alone observes
        // the paging model's progress: the dots
        // cross-fade per swipe frame without this
        // list (or the Dock beside it) re-rendering.
        LCHomePillHost(
            paging: homePagingModel,
            foregroundColor: .white,
            pageCount: pageCount,
            currentPage: min(homePage, max(pageCount - 1, 0)),
            editShowsDots: isHomeEditMode,
            tapOpensSearch: !isHomeEditMode,
            action: {
                withAnimation(LCHomeDesign.modeChange) {
                    isSearching = true
                }
            },
            onLongHold: {
                // The hidden-apps unlock, moved
                // from the old triple tap on the
                // app counter to a long hold on
                // the pill.
                Task { await authenticateUser() }
            },
            onScrubPage: { page in
                if page != homePage {
                    // A tick per page scrubbed
                    // past, and the pages glide
                    // to the new one instead of
                    // jumping a screenful.
                    UISelectionFeedbackGenerator().selectionChanged()
                    withAnimation(LCHomeDesign.pageSettle) {
                        homePage = page
                        homePagingModel.update(offset: -CGFloat(page) * size.width,
                                               progress: Double(page))
                    }
                }
            }
        )
        .position(
            x: size.width / 2,
            y: size.height - layout.dockInset - layout.dockHeight - layout.pillAboveDock
        )
        .transition(.opacity)
    }

    /// The drop target for an icon dragged out of its
    /// menu. The first move enters edit mode and
    /// picks the icon up through the shared drag, so
    /// it can be carried to a new place, into a
    /// folder, across pages or into the Dock, and
    /// letting go drops it there — the whole gesture
    /// is one drag, as on iOS.
    private var menuDropDelegate: LCHomeMenuDropDelegate {
        LCHomeMenuDropDelegate(
            coordinator: homeDragCoordinator,
            isInDock: { itemID in
                homeLayoutStore.dockItems.contains { $0.id == itemID }
            },
            onBegin: {
                enterHomeEditMode()
            }
        )
    }

    /// The page dots take the pill's place while the
    /// pages move and for a beat after, as on iOS.
    /// Showing is guarded: re-assigning the visible
    /// flag and rebuilding the hide timer on every
    /// call (a page turn reports in several ways at
    /// once) invalidated this list each time for no
    /// change.
    func showPillDots() {
        homePagingModel.setDotsVisible(true)
        schedulePillDotsHide()
    }

    /// A swipe is running: dots up, and no hide
    /// timer while it runs — a long pull must not
    /// lose its dots mid-swipe.
    func holdPillDots() {
        homePagingModel.setDotsVisible(true)
        pillDotsWorkItem?.cancel()
        pillDotsWorkItem = nil
    }

    /// The swipe ended: the dots linger a beat, then
    /// the search pill comes back.
    func releasePillDots() {
        if homePagingModel.dotsVisible {
            schedulePillDotsHide()
        }
    }

    private func schedulePillDotsHide() {
        pillDotsWorkItem?.cancel()
        let work = DispatchWorkItem { [homePagingModel] in
            homePagingModel.setDotsVisible(false)
        }
        pillDotsWorkItem = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.4, execute: work)
    }

    /// The dragged icon's ghost: the app's icon,
    /// Settings' artwork, or a folder's tile, with
    /// its name under it as it stands on the desktop
    /// (old zc HomeLiftedIconCopy). It appears as
    /// exactly the icon picked up, then rises under
    /// the finger — liftedScale, shadow in, name
    /// out, under lift. Held over another icon until
    /// a folder forms behind it, the ghost stays
    /// full-size in front of the glass with the
    /// target shrunk inside it, as the screenshot
    /// and old zc have it. Dropped, it flies to its
    /// place under drop, shrinking back to size,
    /// shadow out, name back in — no name landing in
    /// the Dock, and shrinking away into a folder
    /// tile instead of landing. An icon picked up
    /// inside a folder is in neither items nor the
    /// Dock, so it is resolved from its id. The real
    /// icon stays hidden the whole flight and takes
    /// over in the frame the ghost arrives.
    @ViewBuilder
    func dragGhost(layout: LCHomePhoneLayout, size: CGSize) -> some View {
        // Looked up in tables built once for this
        // ghost, not searched linearly per app: the
        // folder tile alone used to scan the whole
        // app list for each of its nine minis, on
        // every list update while dragging.
        let itemID = homeDragCoordinator.draggingItemID
        let itemByID = Dictionary(
            (homeLayoutStore.items + homeLayoutStore.dockItems)
                .map { ($0.id, $0) },
            uniquingKeysWith: { first, _ in first })
        let appByID = Dictionary(
            sortedApps.map { ($0.appInfo.relativeBundlePath ?? "", $0) },
            uniquingKeysWith: { first, _ in first })
        let item = itemID.flatMap { itemByID[$0] }
            ?? itemID.flatMap { id -> LCHomeLayoutItem? in
                // Picked up inside a folder: an app, or
                // Settings standing among the apps.
                if id == "settings" { return .settings }
                guard id.hasPrefix("app:") else { return nil }
                return .app(String(id.dropFirst("app:".count)))
            }
        let app = item?.appID.flatMap { appByID[$0] }
        let title: String = {
            switch item {
            case .app:
                return app?.displayName ?? ""
            case .folder(let folder):
                return folder.name
            case .widget(let widget):
                return widget.title
            case .settings:
                return "lc.tabView.settings".loc
            case .empty, nil:
                return ""
            }
        }()
        // The host alone observes the ghost's place:
        // following the finger re-renders the ghost,
        // not this list. The landing still arrives
        // from the coordinator's discrete state.
        let ghostCols = item?.spanCols ?? 1
        let ghostRows = item?.spanRows ?? 1
        let ghostCellWidth = layout.columnPitch(screenWidth: size.width)
        // The grid's tileSize, mirrored: square unit,
        // icon plus a column pitch per extra column
        // and per extra row.
        let ghostTile = CGSize(
            width: ghostCols > 1
                ? CGFloat(ghostCols) * ghostCellWidth
                    - (ghostCellWidth - layout.iconSize)
                : layout.iconSize,
            height: layout.iconSize
                + CGFloat(max(ghostRows - 1, 0)) * ghostCellWidth)
        return LCHomeGhostHost(
            ghost: homeDragCoordinator.ghost,
            iconSize: layout.iconSize,
            tileSize: ghostTile,
            cellWidth: max(ghostCellWidth, ghostTile.width),
            title: title,
            landing: homeDragCoordinator.landing,
            raisedItemID: itemID,
            coordinator: homeDragCoordinator
        ) {
            Group {
                switch item {
                case .app:
                    if let app, let icon = app.appInfo.iconIsDarkIcon(darkModeIcon) {
                        Image(uiImage: icon)
                            .resizable()
                            .scaledToFit()
                            .frame(width: layout.iconSize, height: layout.iconSize)
                            .clipShape(RoundedRectangle(cornerRadius: layout.iconSize * LCHomeDesign.iconCornerFraction))
                    } else {
                        Color.clear.frame(width: layout.iconSize, height: layout.iconSize)
                    }
                case .folder(let folder):
                    LCHomeFolderTile(
                        members: folder.appIDs.compactMap { memberID in
                            memberID == LCHomeFolder.settingsMemberID
                                ? .settings
                                : appByID[memberID].map { .app($0) }
                        },
                        iconSize: ghostTile.width,
                        tileHeight: ghostTile.height,
                        darkModeIcon: darkModeIcon,
                        isLarge: folder.size >= 2,
                        isEditMode: true)
                case .widget(let widget):
                    if widget.isClock {
                        LCHomeClockFace(size: ghostTile)
                    } else {
                        LCHomeCalendarFace(size: ghostTile)
                    }
                case .settings:
                    LCHomeSettingsArtwork(size: layout.iconSize, isDark: darkModeIcon)
                case .empty, nil:
                    Color.clear.frame(width: layout.iconSize, height: layout.iconSize)
                }
            }
        }
    }

    /// Starts edit mode. From a menu item it waits
    /// for the menu to close first (old zc's
    /// menuCloseDuration): started at once, the
    /// icons began jiggling under the menu's
    /// shrinking preview, which landed on an icon
    /// already tilted and read as a few big wobbles
    /// before the normal jiggle. From empty desktop
    /// or a drag out of the menu it starts at once,
    /// cancelling any menu entry still waiting.
    func enterHomeEditMode(afterMenu: Bool = false) {
        guard !isHomeEditMode else { return }
        enterEditWorkItem?.cancel()
        enterEditWorkItem = nil
        if afterMenu {
            let work = DispatchWorkItem {
                homeEditEnteredAt = Date()
                withAnimation(LCHomeDesign.modeChange) {
                    isHomeEditMode = true
                }
            }
            enterEditWorkItem = work
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.4, execute: work)
        } else {
            homeEditEnteredAt = Date()
            withAnimation(LCHomeDesign.modeChange) {
                isHomeEditMode = true
            }
        }
    }

    /// Ends edit mode. From a blank-desktop tap it
    /// ignores the first beat after entering, so the
    /// release of the long press (or menu drag) that
    /// started edit mode cannot tap it straight back
    /// off; Done and a Dock icon tap end it at once.
    func exitHomeEditMode(fromBlankTap: Bool = false) {
        // A menu entry still waiting out the menu's
        // close is cancelled first, edit mode or not:
        // the guard below used to return before the
        // cancel when edit mode had not started yet,
        // so the pending entry fired anyway and the
        // desktop entered edit mode after the user
        // had already said done.
        enterEditWorkItem?.cancel()
        enterEditWorkItem = nil
        guard isHomeEditMode else { return }
        if fromBlankTap, let homeEditEnteredAt,
           Date().timeIntervalSince(homeEditEnteredAt) < 0.7 {
            return
        }
        withAnimation(LCHomeDesign.modeChange) { isHomeEditMode = false }
    }

    /// A widget from edit mode's plus menu, at the
    /// front of the desktop page showing: the real
    /// row count for this screen, and the page
    /// clamped to the desktop's own pages — added
    /// while a hidden-apps page shows, it used to
    /// land past the desktop's end by that page's
    /// number.
    func addWidgetFromMenu(kind: String) {
        let size = UIScreen.main.bounds.size
        let rows = LCHomeDesign.rows(screenSize: size)
        let perPage = 4 * rows
        let slots = lcHomePack(items: homeLayoutStore.items,
                               columns: 4, rows: rows).slotCount
        let normalPages = max(1, (slots + perPage - 1) / perPage)
        withAnimation(LCHomeDesign.reflow) {
            homeLayoutStore.addWidget(
                kind: kind,
                page: min(max(homePage, 0), normalPages - 1),
                rows: rows)
        }
    }

    func openSettingsFromHomeIcon() {
        if isHomeEditMode {
            withAnimation(LCHomeDesign.modeChange) { isHomeEditMode = false }
            return
        }
        sharedModel.selectedTab = .settings
        sharedModel.settingsDestination = nil
        sharedModel.showSettingsSheet = true
    }

    // MARK: - Home-screen Dock

    /// Apps by id, for the Dock and ghost lookups:
    /// built once per use instead of scanning the
    /// app list for every Dock slot.
    var homeAppByID: [String: LCAppModel] {
        Dictionary(sortedApps.map { ($0.appInfo.relativeBundlePath ?? "", $0) },
                   uniquingKeysWith: { first, _ in first })
    }

    /// The apps in the Dock, in Dock order — only
    /// those, for search's suggestions. The Dock is
    /// the user's own arrangement now (persisted in
    /// LCHomeLayoutStore, Settings in it by default,
    /// as in old zc): nothing is auto-filled from
    /// recent use, and a Dock app does not also stand
    /// on the desktop.
    var dockApps: [LCAppModel] {
        let byID = homeAppByID
        return homeLayoutStore.dockItems.compactMap { item in
            item.appID.flatMap { byID[$0] }
        }
    }

    /// One Dock slot as it shows right now: an icon,
    /// or the gap a drag is hovering (the others have
    /// slid aside for it). A full Dock shows no gap —
    /// the slot a drop would swap with is highlighted
    /// instead.
    private enum DockSlot: Identifiable {
        case item(LCHomeLayoutItem)
        case gap
        var id: String {
            switch self {
            case .item(let item): return item.id
            case .gap: return "dock-gap"
            }
        }
    }

    private var dockSlots: [DockSlot] {
        let visibleIDs = Set(sortedApps.compactMap {
            $0.appInfo.relativeBundlePath
        })
        var slots = homeLayoutStore.dockItems
            .filter { item in
                item.isSettings
                    || (item.appID.map { visibleIDs.contains($0) } ?? false)
            }
            .map { DockSlot.item($0) }
        if homeDragCoordinator.isDragging, let hover = homeDragCoordinator.dockHoverIndex {
            if homeDragCoordinator.source == .dock {
                // The dragged icon's own slot slides to
                // the hovered place (it renders invisible
                // there — the ghost is the icon). The
                // view itself must stay in the hierarchy
                // or its drag gesture is cancelled.
                if let from = slots.firstIndex(where: { $0.id == homeDragCoordinator.draggingItemID }) {
                    let dragged = slots.remove(at: from)
                    slots.insert(dragged, at: min(max(hover, 0), slots.count))
                }
            } else if homeLayoutStore.dockItems.count < LCHomeLayoutStore.dockCapacity {
                slots.insert(.gap, at: min(max(hover, 0), slots.count))
            }
        }
        return slots
    }

    /// The Dock, Apple-original style as in zContainer:
    /// nearly full width (17pt side inset on iPhone 17),
    /// 103.33pt tall, 39pt corners, clear Liquid Glass
    /// with the wallpaper showing through, label-less
    /// 64pt icons at 88pt pitch in one centered group
    /// — metrics from old zc HomePhoneLayout/HomeDesign,
    /// see LCHomeDesign. In edit mode its icons drag
    /// to the desktop (Settings included; it then
    /// stands there until dragged back) and desktop
    /// icons drag in, up to four.
    func homeDock(layout: LCHomePhoneLayout) -> some View {
        // The slots and the app table once for the
        // whole Dock: the animation value below used
        // to recompute the slots a second time, and
        // each icon searched the app list for itself.
        let slots = dockSlots
        let appByID = homeAppByID
        return HStack(spacing: layout.dockPitch - layout.iconSize) {
            ForEach(slots) { slot in
                switch slot {
                case .gap:
                    Color.clear
                        .frame(width: layout.iconSize, height: layout.iconSize)
                case .item(let item):
                    // Settings hides while its panel is
                    // open, leaving its Dock place empty
                    // as in old zc; opacity only, so the
                    // slot and its frame stay put.
                    dockIcon(item, size: layout.iconSize,
                             app: item.appID.flatMap { appByID[$0] })
                        .opacity(homeDragCoordinator.draggingItemID == item.id
                                 || (item.isSettings && settingsIconHidden)
                                 ? 0 : 1)
                        .animation(nil, value: settingsIconHidden)
                        .allowsHitTesting(!(item.isSettings && settingsIconHidden))
                }
            }
        }
        .frame(maxWidth: .infinity)
        .frame(height: layout.dockHeight)
        .lcHomeGlass(cornerRadius: LCHomeDesign.dockCornerRadius(screenWidth: UIScreen.main.bounds.width))
        .padding(.horizontal, layout.dockInset)
        // The gap opening and the icons sliding
        // aside ride reflow, the desktop's own
        // make-room curve — the Dock is not special.
        .animation(LCHomeDesign.reflow,
                   value: slots.map { $0.id })
    }

    /// Remembers a Dock icon's window frame in the
    /// non-publishing box, epsilon-guarded: layout
    /// reports it on every pass, and half a point of
    /// staleness is invisible to the Settings zoom
    /// and the drag pickup that read it.
    func storeDockIconFrame(_ frame: CGRect, for itemID: String) {
        if let existing = iconFrames.frames[itemID],
           existing.lcIsApproximatelyEqual(to: frame) {
            return
        }
        iconFrames.frames[itemID] = frame
    }

    /// One Dock icon: an app or Settings. An app
    /// icon is the desktop's own icon host, so its
    /// tap, its long-press menu (打开 / App 设置 /
    /// 编辑主屏幕 / 卸载 and the rest), dragging out
    /// of that menu and its signing pie are the
    /// desktop's, item for item; Settings keeps its
    /// artwork and its "编辑主屏幕" menu, as on the
    /// desktop. In edit mode both jiggle and drag,
    /// feeding the shared drag the grid resolves,
    /// and an app wears the minus badge at its
    /// top-left corner (Settings never does, and
    /// neither does a shared app), tapping it runs
    /// the same uninstall flow as the desktop's.
    @ViewBuilder
    func dockIcon(_ item: LCHomeLayoutItem, size: CGFloat,
                  app: LCAppModel?) -> some View {
        // A full Dock swaps on drop, but the slot it
        // would swap with wears no highlight of its
        // own: no scale, no shadow — the ghost over
        // the slot is the whole indication, as a
        // desktop slot the icon would land in shows
        // nothing either. The swap model is unchanged.
        let content = Group {
            if item.isSettings {
                // The apps' own icon host, as on the
                // desktop: the same long-press glass
                // and lift, the same one-item menu.
                LCGridSettingsIconHost(
                    iconSize: size,
                    darkModeIcon: darkModeIcon,
                    isEditMode: isHomeEditMode,
                    menuDragItemID: item.id,
                    onMenuDragOffer: { itemID in
                        homeDragCoordinator.offerMenuDrag(
                            itemID: itemID,
                            iconCenter: iconFrames.frames[item.id].map {
                                CGPoint(x: $0.midX, y: $0.midY)
                            })
                    },
                    onEditModeTap: { exitHomeEditMode() },
                    onOpen: { openSettingsFromHomeIcon() },
                    onEnterEditMode: {
                        enterHomeEditMode(afterMenu: true)
                    })
            } else if let app {
                LCGridIconHost(
                    app: app,
                    iconSize: size,
                    darkModeIcon: darkModeIcon,
                    actions: gridActions,
                    isEditMode: isHomeEditMode,
                    onMenuDragOffer: { itemID in
                        homeDragCoordinator.offerMenuDrag(
                            itemID: itemID,
                            iconCenter: iconFrames.frames[item.id].map {
                                CGPoint(x: $0.midX, y: $0.midY)
                            })
                    },
                    onEditModeTap: { exitHomeEditMode() },
                    onUninstall: {
                        lcHomeRunUninstallFlow(app: app, actions: gridActions)
                    })
            } else {
                RoundedRectangle(cornerRadius: size * LCHomeDesign.iconCornerFraction)
                    .fill(Color.white.opacity(0.25))
                    .frame(width: size, height: size)
            }
        }
        .frame(width: size, height: size)
        .overlay {
            if let app {
                LCHomeSigningPie(app: app, iconSize: size)
            }
        }
        .overlay(alignment: .topLeading) {
            if isHomeEditMode, let app, !app.uiIsShared {
                LCHomeMinusBadge(title: app.displayName) {
                    lcHomeRunUninstallFlow(app: app, actions: gridActions)
                }
                .offset(x: -19, y: -19)
            }
        }
        .background {
            // Remember the icon's window frame: Settings
            // zooms out of its Dock slot, and a running
            // app's window comes forward from its icon.
            GeometryReader { geo in
                Color.clear
                    .onAppear {
                        storeDockIconFrame(geo.frame(in: .global),
                                           for: item.id)
                    }
                    .onChange(of: geo.frame(in: .global)) { frame in
                        storeDockIconFrame(frame, for: item.id)
                    }
            }
        }
        .highPriorityGesture(
            DragGesture(minimumDistance: 4, coordinateSpace: .global)
                .updating($dockDragTouchActive) { _, active, _ in
                    active = true
                }
                .onChanged { value in
                    // Second touch must not steal/end the
                    // drag already in hand.
                    if let current = homeDragCoordinator.draggingItemID,
                       current != item.id,
                       homeDragCoordinator.landing == nil {
                        return
                    }
                    if homeDragCoordinator.draggingItemID != item.id {
                        homeDragCoordinator.begin(
                            itemID: item.id, source: .dock, location: value.location,
                            iconCenter: iconFrames.frames[item.id].map {
                                CGPoint(x: $0.midX, y: $0.midY)
                            })
                    } else {
                        homeDragCoordinator.update(location: value.location)
                    }
                    // The grid judges the hover, fed
                    // directly from this gesture — the
                    // Dock route of the shared drag.
                    homeDragCoordinator.notifyHover()
                }
                .onEnded { value in
                    guard homeDragCoordinator.draggingItemID == item.id,
                          homeDragCoordinator.source == .dock else {
                        return
                    }
                    dockDragEndedNormally = true
                    homeDragCoordinator.end(location: value.location)
                },
            including: isHomeEditMode ? .all : .none
        )
        .accessibilityLabel(Text(item.isSettings ? "lc.tabView.settings".loc : (app?.displayName ?? "")))
        .accessibilityAddTraits(.isButton)

        // The jiggle wraps the whole slot, outside the
        // Settings edit-mode branch below: inside the
        // content it was a fresh modifier on every
        // enter/exit (the branches are different
        // structural identities), its swing state reset,
        // and on exit the Settings icon snapped from its
        // tilted pose straight to rest instead of
        // settling — the one Dock icon that visibly
        // jumped, where app icons (which never branch)
        // settled. Outside, it survives the switch.
        return content
        .lcHomeJiggle(isActive: isHomeEditMode && !isFolderOpen
                          && homeDragCoordinator.draggingItemID != item.id,
                      seed: lcHomeStableSeed(item.id))
    }

    // MARK: - Floating top controls (home screen)

    /// Edit mode's glass controls where the status
    /// bar was: the edit menu at the top left —
    /// wallpaper and installing, the menu itself
    /// unchanged — and Done at the top right. Both
    /// keep the screenshots' glass capsule shape
    /// (66x28, old zc HomeEditCapsule) with a glyph
    /// inside instead of a word: a plus for the edit
    /// menu and a checkmark for Done. Outside edit
    /// mode the desktop carries no buttons at all.
    var homeTopControls: some View {
        HStack {
            if sharedModel.multiLCStatus != 2 {
                Menu {
                    // Two groups, five rows at most:
                    // the desktop itself (wallpaper,
                    // widgets behind their submenu),
                    // then installing. The widget kinds
                    // used to stand as their own section
                    // and the menu read as three lists.
                    Section {
                        Button("编辑壁纸", systemImage: "camera.macro", action: {
                            wallpaperPickerPresent = true
                        })
                        if LCHomeWallpaperStore.shared.isCustom {
                            Button("恢复默认壁纸", systemImage: "photo.on.rectangle", action: {
                                LCHomeWallpaperStore.shared.useDefault()
                            })
                        }
                        Menu("添加小组件",
                             systemImage: "square.grid.2x2") {
                            Button("时钟", systemImage: "clock", action: {
                                addWidgetFromMenu(kind: LCHomeWidget.clock)
                            })
                            Button("日历", systemImage: "calendar", action: {
                                addWidgetFromMenu(kind: LCHomeWidget.calendar)
                            })
                        }
                    }
                    Section {
                        Button("lc.appList.installFromIpa".loc, systemImage: "doc.badge.plus", action: {
                            choosingIPA = true
                        })
                        Button("lc.appList.installFromUrl".loc, systemImage: "link.badge.plus", action: {
                            Task{ await startInstallFromUrl() }
                        })
                    }
                } label: {
                    // No interactive glass of our own on
                    // the Menu label: iOS morphs the label
                    // into the menu platter with its own
                    // glass, and a second interactive
                    // layer deforming under the press made
                    // the morph flicker on device. The
                    // checkmark keeps its interactive
                    // glass — it morphs nowhere.
                    editIconButton(systemName: "plus", isInteractive: false)
                }
                // The menu's own tint, not white: a
                // white tint made every row's icon
                // white on the light menu platter —
                // invisible. The capsule glyph below
                // keeps its white on regular glass.
                .tint(.primary)
                .accessibilityLabel(Text("编辑"))
            }
            Spacer()
            Button {
                exitHomeEditMode()
            } label: {
                editIconButton(systemName: "checkmark")
            }
            .buttonStyle(.plain)
            .accessibilityLabel(Text("lc.common.done".loc))
        }
    }

    /// One of edit mode's glass capsules with its
    /// glyph centered in it. The capsule drawn is
    /// 66x28; the touch area is 44 tall around it
    /// (old zc HomeEditCapsule), so the button takes
    /// taps across the whole status-bar band it
    /// stands in, not just on the glass.
    func editIconButton(systemName: String, isInteractive: Bool = true) -> some View {
        Image(systemName: systemName)
            .font(.system(size: 15, weight: .semibold))
            .foregroundStyle(.white)
            .frame(width: LCHomeDesign.editCapsuleWidth,
                   height: LCHomeDesign.editCapsuleHeight)
            // Regular glass, not the Dock's clear:
            // the white glyph must read over a light
            // wallpaper, and the plus morphs into
            // the menu platter from this capsule.
            .lcHomeGlass(cornerRadius: LCHomeDesign.editCapsuleHeight / 2,
                         isCapsule: true, isInteractive: isInteractive,
                         style: .regular)
            .frame(minHeight: 44)
            .contentShape(Rectangle())
    }

    var gridActions: LCAppGridActions {
        LCAppGridActions(
            onLaunch: { app, iconRect in gridLaunchApp(app, from: iconRect) },
            onLaunchMultitaskToggle: { app, iconRect in gridLaunchApp(app, multitask: !(app.shouldLaunchInMultitaskMode), from: iconRect) },
            onLaunchSmallWindow: { app, iconRect in gridLaunchApp(app, multitask: true, smallWindow: true, from: iconRect) },
            onOpenSettings: { app in
                openNavigationView(view: AnyView(LCAppSettingsView(model: app)))
            },
            onOpenDataFolder: { app in gridOpenDataFolder(app) },
            onCopyLaunchUrl: { app in gridCopyLaunchUrl(app) },
            onSaveIcon: { app in await gridSaveIcon(app) },
            onCreateAppClip: { app in await gridCreateAppClip(app) },
            onUninstall: { app, deleteData in await gridUninstallApp(app, deleteData: deleteData) },
            onError: { message in
                errorInfo = message
                errorShow = true
            },
            onEnterEditMode: { enterHomeEditMode(afterMenu: true) }
        )
    }

    /// Launch plainly, with no icon zoom of our
    /// own: the icon used to grow to full screen and
    /// fade before the real launch, which read as a
    /// launch animation the app then repeated.
    /// Settings keeps its zoom; apps just open. The
    /// icon frame still travels with the launch so a
    /// running app's window can come forward from
    /// its icon.
    func gridLaunchApp(_ app: LCAppModel, multitask: Bool? = nil, smallWindow: Bool = false, from iconRect: CGRect? = nil) {
        gridLaunchAppNow(app, multitask: multitask, smallWindow: smallWindow, from: iconRect)
    }

    func gridLaunchAppNow(_ app: LCAppModel, multitask: Bool? = nil, smallWindow: Bool = false, from iconRect: CGRect? = nil) {
        // Already running: bring it to the front, exactly like the banner's run button.
        if multitask == nil, #available(iOS 16.0, *),
           let folderName = app.uiSelectedContainer?.folderName,
           MultitaskManager.isUsing(container: folderName) {
            var found = false
            if #available(iOS 16.1, *) {
                found = MultitaskWindowManager.openExistingAppWindow(dataUUID: folderName)
            }
            if !found {
                found = MultitaskDockManager.shared.bringMultitaskViewToFront(uuid: folderName, from: iconRect)
            }
            if found {
                return
            }
        }

        Task {
            if app.appInfo.isLocked && !sharedModel.isHiddenAppUnlocked {
                do {
                    if !(try await LCUtils.authenticateUser()) {
                        return
                    }
                } catch {
                    errorInfo = error.localizedDescription
                    errorShow = true
                    return
                }
            }

            if smallWindow {
                // One-shot: the next multitask window
                // created opens small, whatever the global
                // maximized default says; the window's
                // controller consumes it at creation (Ann
                // 2026-11-27). Written only here, after
                // auth, so a declined launch leaves nothing
                // behind.
                UserDefaults.standard.set(false, forKey: "LCNextLaunchMaximizedOverride")
                UserDefaults.standard.set(Date().timeIntervalSinceReferenceDate, forKey: "LCNextLaunchMaximizedOverrideStamp")
            }

            do {
                try await app.runApp(multitask: multitask)
            } catch {
                errorInfo = error.localizedDescription
                errorShow = true
            }
        }
    }

    func gridOpenDataFolder(_ app: LCAppModel) {
        guard let folderName = app.uiSelectedContainer?.folderName,
              let url = URL(string: "shareddocuments://\(LCPath.dataPath.path)/\(folderName)") else {
            return
        }
        UIApplication.shared.open(url)
    }

    func gridCopyLaunchUrl(_ app: LCAppModel) {
        guard let relativeBundlePath = app.appInfo.relativeBundlePath else {
            return
        }
        if let folderName = app.uiSelectedContainer?.folderName {
            UIPasteboard.general.string = "livecontainer://livecontainer-launch?bundle-name=\(relativeBundlePath)&container-folder-name=\(folderName)"
        } else {
            UIPasteboard.general.string = "livecontainer://livecontainer-launch?bundle-name=\(relativeBundlePath)"
        }
    }

    func gridSaveIcon(_ app: LCAppModel) async {
        guard let style = await promptForGeneratedIconStyle() else {
            return
        }
        do {
            guard let image = app.appInfo.generateLiveContainerWrappedIcon(with: style),
                  let imageData = image.pngData() else {
                throw CocoaError(.fileWriteUnknown)
            }
            let rawDisplayName = app.appInfo.displayName() ?? app.displayName
            let displayName = rawDisplayName.replacingOccurrences(of: "/", with: "_")
            try LCIconExportHelper.exportPNG(imageData: imageData, fileName: "\(displayName) Icon.png")
        } catch {
            errorInfo = error.localizedDescription
            errorShow = true
        }
    }

    func gridCreateAppClip(_ app: LCAppModel) async {
        guard let style = await promptForGeneratedIconStyle() else {
            return
        }
        do {
            guard let profile = app.appInfo.generateWebClipConfig(
                withContainerId: app.uiSelectedContainer?.folderName,
                iconStyle: style
            ) else {
                throw CocoaError(.propertyListReadCorrupt)
            }
            let data = try PropertyListSerialization.data(fromPropertyList: profile, format: .xml, options: 0)
            installMdm(data: data)
        } catch {
            errorInfo = error.localizedDescription
            errorShow = true
        }
    }

    func gridUninstallApp(_ app: LCAppModel, deleteData: Bool) async {
        do {
            guard let bundlePath = app.appInfo.bundlePath() else {
                throw CocoaError(.fileNoSuchFile)
            }
            let fileManager = FileManager.default
            try fileManager.removeItem(atPath: bundlePath)
            removeApp(app: app)

            if deleteData {
                for container in app.appInfo.containers {
                    let dataUUID = container.folderName
                    try fileManager.removeItem(at: LCPath.dataPath.appendingPathComponent(dataUUID))
                    LCUtils.removeAppKeychain(dataUUID: dataUUID)
                    DataManager.shared.model.appDataFolderNames.removeAll { $0 == dataUUID }
                }
            }
        } catch {
            errorInfo = error.localizedDescription
            errorShow = true
        }
    }

    
    func openWebView(urlString: String) async {
        guard var urlToOpen = URLComponents(string: urlString), urlToOpen.url != nil else {
            errorInfo = "lc.appList.urlInvalidError".loc
            errorShow = true
            return
        }
        if urlToOpen.scheme == nil || urlToOpen.scheme! == "" {
            urlToOpen.scheme = "https"
        }
        
        if urlToOpen.scheme?.lowercased() == "itms-services" {
            await installFromPlist(urlStr: urlString)
            return
        }
        
        if urlToOpen.scheme != "https" && urlToOpen.scheme != "http" {
            var appToLaunch : LCAppModel? = nil
            var appListsToConsider = [sharedModel.apps]
            if sharedModel.isHiddenAppUnlocked || !LCUtils.appGroupUserDefault.bool(forKey: "LCStrictHiding") {
                appListsToConsider.append(sharedModel.hiddenApps)
            }
            appLoop:
            for appList in appListsToConsider {
                for app in appList {
                    if let schemes = app.appInfo.urlSchemes() {
                        for scheme in schemes {
                            if let scheme = scheme as? String, scheme == urlToOpen.scheme {
                                appToLaunch = app
                                break appLoop
                            }
                        }
                    }
                }
            }


            guard let appToLaunch = appToLaunch else {
                errorInfo = "lc.appList.schemeCannotOpenError %@".localizeWithFormat(urlToOpen.scheme!)
                errorShow = true
                return
            }
            
            if appToLaunch.appInfo.isLocked && !sharedModel.isHiddenAppUnlocked {
                do {
                    if !(try await LCUtils.authenticateUser()) {
                        return
                    }
                } catch {
                    errorInfo = error.localizedDescription
                    errorShow = true
                    return
                }
            }
            
            do {
                try await appToLaunch.runApp(urlStr: urlToOpen.url!.absoluteString)
            } catch {
                errorInfo = error.localizedDescription
                errorShow = true
            }
            
            return
        }
        webViewURL = urlToOpen.url!
        if webViewOpened {
            webViewOpened = false
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.1, execute: {
                webViewOpened = true
            })
        } else {
            webViewOpened = true
        }
    }


    
    /// Runs one local-file install job. Only ever called by the
    /// serial queue processor — entry points enqueue instead.
    func performInstallApp(_ fileUrl:URL) async {
        // A local file job is all install phase: stamp the capsule.
        downloadHelper.downloadName = fileUrl.lastPathComponent
        downloadHelper.downloadIconURL = nil
        downloadHelper.isInstallingPhase = true
        // Keep a copy in the downloads library (Ann 2026-11-24):
        // imports used to be deleted after install, so a package
        // could only ever be installed once. A file that already
        // lives in the library (install launched from the
        // downloads page) is used in place — no copy, no delete.
        // With package keeping off (Ann 2026-11-27) no copy is
        // made at all: the file is installed and removed as
        // before the library existed.
        let store = LCDownloadStore.shared
        let inStore = fileUrl.standardizedFileURL.path.hasPrefix(store.folderURL.standardizedFileURL.path + "/")
        let record = inStore
            ? store.packages.first { store.fileURL(for: $0).standardizedFileURL == fileUrl.standardizedFileURL }
            : (saveDownloadedPackages ? store.beginImport(sourceFileURL: fileUrl) : nil)
        do {
            self.installprogressVisible = true
            try await installIpaFile(fileUrl)
            if !inStore {
                try FileManager.default.removeItem(at: fileUrl)
            }
            if let record {
                finalizeDownloadRecord(record)
            }
        } catch is InstallUserAbort {
            // Aborted at a prompt: nothing was installed, so no
            // source-file removal and no record finalizing either.
            // A copy made for THIS import is removed again (Ann
            // 2026-11-25: aborting must not leave the package in
            // the downloads library); a package that already lived
            // in the library stays, of course.
            lastInstallAborted = true
            if !inStore, let record {
                store.remove(record)
            }
            self.installprogressVisible = false
        } catch {
            errorInfo = error.localizedDescription
            errorShow = true
            self.installprogressVisible = false
        }
    }

    /// Points a downloads-library record at the app that was
    /// just installed from it: real name/version from the parsed
    /// IPA, plus a copy of the installed app's icon when it has
    /// been generated already (the downloads page also resolves
    /// icons live from installed apps, so this is best-effort).
    func finalizeDownloadRecord(_ record: LCDownloadedPackage) {
        guard let bundleID = lastInstalledBundleID else { return }
        let store = LCDownloadStore.shared
        store.updateMetadata(record, appName: lastInstalledName ?? record.appName, bundleID: bundleID, version: lastInstalledVersion)
        if let app = (sharedModel.apps + sharedModel.hiddenApps).first(where: { $0.appInfo.bundleIdentifier() == bundleID }) {
            let base = app.uiIsShared ? LCPath.lcGroupBundlePath : LCPath.bundlePath
            let icon = base.appendingPathComponent(app.appInfo.relativeBundlePath).appendingPathComponent("LCAppIconLight.png")
            if FileManager.default.fileExists(atPath: icon.path) {
                store.attachIcon(record, fromIconFile: icon)
            }
        }
    }
    
    nonisolated func decompress(_ path: String, _ destination: String ,_ progress: Progress) async -> Int32 {
        extract(path, destination, progress)
    }
    
    /// Asks which bundle to replace when an install lands on an
    /// existing app. Presented as a UIKit alert from the key
    /// window's topmost view controller (Ann 2026-11-24): the old
    /// SwiftUI alert was attached to this view — the apps tab —
    /// so installing from anywhere else (the downloads page, say)
    /// could only show it after switching to this tab. Same
    /// wording and choices as that alert. Returns nil when the
    /// user aborts the installation.
    private func chooseReplaceOption(options: [AppReplaceOption]) async -> AppReplaceOption? {
        await withCheckedContinuation { continuation in
            DispatchQueue.main.async {
                let alert = UIAlertController(
                    title: "lc.appList.installation".loc,
                    message: "lc.appList.installReplaceTip".loc,
                    preferredStyle: .alert)
                for option in options {
                    alert.addAction(UIAlertAction(
                        title: option.isReplace ? option.nameOfFolderToInstall : "lc.appList.installAsNew".loc,
                        style: option.isReplace ? .destructive : .default
                    ) { _ in
                        continuation.resume(returning: option)
                    })
                }
                alert.addAction(UIAlertAction(
                    title: "lc.appList.abortInstallation".loc,
                    style: .cancel
                ) { _ in
                    continuation.resume(returning: nil)
                })
                guard let presenter = Self.topMostViewController() else {
                    continuation.resume(returning: nil)
                    return
                }
                presenter.present(alert, animated: true)
            }
        }
    }

    private static func topMostViewController() -> UIViewController? {
        let keyWindow = UIApplication.shared.connectedScenes
            .compactMap { $0 as? UIWindowScene }
            .flatMap { $0.windows }
            .first { $0.isKeyWindow }
        var controller = keyWindow?.rootViewController
        while let presented = controller?.presentedViewController {
            controller = presented
        }
        return controller
    }

    func installIpaFile(_ url:URL) async throws {
        let fm = FileManager()
        lastInstalledBundleID = nil
        lastInstalledVersion = nil
        lastInstalledName = nil
        lastInstallAborted = false

        let installProgress = Progress.discreteProgress(totalUnitCount: 100)
        self.downloadHelper.installProgressPercentage = 0.0
        self.installObserver = installProgress.observe(\.fractionCompleted) { p, v in
            DispatchQueue.main.async {
                self.downloadHelper.installProgressPercentage = Float(p.fractionCompleted)
            }
        }
        let decompressProgress = Progress.discreteProgress(totalUnitCount: 100)
        installProgress.addChild(decompressProgress, withPendingUnitCount: 80)
        let payloadPath = fm.temporaryDirectory.appendingPathComponent("Payload")
        if fm.fileExists(atPath: payloadPath.path) {
            try fm.removeItem(at: payloadPath)
        }
        
        // decompress
        guard await decompress(url.path, fm.temporaryDirectory.path, decompressProgress) == 0 else {
            throw "lc.appList.urlFileIsNotIpaError".loc
        }

        let payloadContents = try fm.contentsOfDirectory(atPath: payloadPath.path)
        var appBundleName : String? = nil
        for fileName in payloadContents {
            if fileName.hasSuffix(".app") {
                appBundleName = fileName
                break
            }
        }
        guard let appBundleName = appBundleName else {
            throw "lc.appList.bundleNotFondError".loc
        }

        let appFolderPath = payloadPath.appendingPathComponent(appBundleName)
        
        guard let newAppInfo = LCAppInfo(bundlePath: appFolderPath.path) else {
            throw "lc.appList.infoPlistCannotReadError".loc
        }
        lastInstalledBundleID = newAppInfo.bundleIdentifier()
        lastInstalledVersion = newAppInfo.version()
        lastInstalledName = newAppInfo.displayName()

        var appRelativePath = "\(newAppInfo.bundleIdentifier()!.sanitizeNonACSII()).app"
        var outputFolder = LCPath.bundlePath.appendingPathComponent(appRelativePath)
        var appToReplace : LCAppModel? = nil
        // Folder exist! show alert for user to choose which bundle to replace
        var sameBundleIdApp = sharedModel.apps.filter { app in
            return app.appInfo.bundleIdentifier()! == newAppInfo.bundleIdentifier()
        }
        if sameBundleIdApp.count == 0 {
            sameBundleIdApp = sharedModel.hiddenApps.filter { app in
                return app.appInfo.bundleIdentifier()! == newAppInfo.bundleIdentifier()
            }
            
            // we found a hidden app, we need to authenticate before proceeding
            if sameBundleIdApp.count > 0 && !sharedModel.isHiddenAppUnlocked {
                let authenticated: Bool
                do {
                    authenticated = try await LCUtils.authenticateUser()
                } catch {
                    errorInfo = error.localizedDescription
                    errorShow = true
                    self.installprogressVisible = false
                    return
                }
                if !authenticated {
                    // Declined the unlock: a user abort, not an
                    // error — and not a success either.
                    self.installprogressVisible = false
                    throw InstallUserAbort()
                }
            }
            
        }
        
        if autoReplaceNextInstall, let existingApp = sameBundleIdApp.first {
            // Batch update from the sources page: replace the existing app in
            // place without asking. Settings/data carry over via appToReplace.
            appRelativePath = existingApp.appInfo.relativeBundlePath
            if existingApp.uiIsShared {
                outputFolder = LCPath.lcGroupBundlePath.appendingPathComponent(appRelativePath)
            } else {
                outputFolder = LCPath.bundlePath.appendingPathComponent(appRelativePath)
            }
            appToReplace = existingApp
            try fm.removeItem(at: outputFolder)
        } else if fm.fileExists(atPath: outputFolder.path) || sameBundleIdApp.count > 0 {
            appRelativePath = "\(newAppInfo.bundleIdentifier()!)_\(Int(CFAbsoluteTimeGetCurrent())).app"
            
            var replaceOptions = [AppReplaceOption(isReplace: false, nameOfFolderToInstall: appRelativePath)]

            for app in sameBundleIdApp {
                replaceOptions.append(AppReplaceOption(isReplace: true, nameOfFolderToInstall: app.appInfo.relativeBundlePath, appToReplace: app))
            }

            guard let installOptionChosen = await chooseReplaceOption(options: replaceOptions) else {
                // User cancelled the replace choice: a user abort,
                // not an error — and not a success either (the old
                // silent return was counted as installed).
                self.installprogressVisible = false
                try fm.removeItem(at: payloadPath)
                throw InstallUserAbort()
            }
            
            if let appToReplace = installOptionChosen.appToReplace, appToReplace.uiIsShared {
                outputFolder = LCPath.lcGroupBundlePath.appendingPathComponent(installOptionChosen.nameOfFolderToInstall)
            } else {
                outputFolder = LCPath.bundlePath.appendingPathComponent(installOptionChosen.nameOfFolderToInstall)
            }
            appRelativePath = installOptionChosen.nameOfFolderToInstall
            appToReplace = installOptionChosen.appToReplace
            if installOptionChosen.isReplace {
                try fm.removeItem(at: outputFolder)
            }
        }
        // Move it!
        try fm.moveItem(at: appFolderPath, to: outputFolder)
        let finalNewApp = LCAppInfo(bundlePath: outputFolder.path)
        finalNewApp?.relativeBundlePath = appRelativePath
        
        guard let finalNewApp else {
            errorInfo = "lc.appList.appInfoInitError".loc
            errorShow = true
            return
        }
        
        // patch and sign it
        var signError : String? = nil
        var signSuccess = false
        await withUnsafeContinuation({ c in
            if appToReplace?.uiDontSign ?? false || LCUtils.appGroupUserDefault.bool(forKey: "LCDontSignApp") {
                finalNewApp.dontSign = true
            }
            finalNewApp.patchExecAndSignIfNeed(completionHandler: { success, error in
                signError = error
                signSuccess = success
                c.resume()
            }, progressHandler: { signProgress in
                installProgress.addChild(signProgress!, withPendingUnitCount: 20)
            }, forceSign: false)
        })
        
        // we leave it unsigned even if signing failed
        if let signError {
            if signSuccess {
                errorInfo = "\("lc.appList.signSuccessWithError".loc)\n\n\(signError)"
            } else {
                errorInfo = signError.loc
            }
            errorShow = true
        }
        
        if let appToReplace {
            LCAppModel.copy(fromApp: appToReplace, toAppInfo: finalNewApp)
        } else {
            // enable SDK version spoof by defalut
            finalNewApp.spoofSDKVersion = true
        }
        finalNewApp.installationDate = Date.now
        
        // Awaited on the main actor, not dispatched
        // and forgotten: the install only counts as
        // finished once the new app is in the model,
        // so the desktop's installing placeholder and
        // the real icon hand over in the same beat.
        // Dispatched, the queue could end the install
        // session (and drop the placeholder) before
        // this ran, and the icon's arrival then
        // depended on a later re-render noticing it.
        await MainActor.run {
            if let appToReplace {
                let newAppModel = LCAppModel(appInfo: finalNewApp, delegate: self)
                
                if appToReplace.uiIsHidden {
                    sharedModel.hiddenApps.removeAll { $0 == appToReplace }
                    sharedModel.hiddenApps.append(newAppModel)
                } else {
                    sharedModel.apps.removeAll { $0 == appToReplace }
                    sharedModel.apps.append(newAppModel)
                }

            } else {
                let newAppModel = LCAppModel(appInfo: finalNewApp, delegate: self)
                sharedModel.apps.append(newAppModel)
                
                // add url schemes
                if let urlSchemes = finalNewApp.urlSchemes(), urlSchemes.count > 0 {
                    UserDefaults.lcShared().mutableArrayValue(forKey: "LCGuestURLSchemes")
                        .addObjects(from: urlSchemes as! [Any])
                }
            }

            // Put the finished app on the desktop in
            // this same beat, explicitly: relying on
            // the grid's onChange of the visible ids
            // alone left the placeholder's slot empty
            // until the next launch whenever that
            // change was coalesced with the install
            // session ending (placeholder leaving in
            // the same update). Reconcile is idempotent
            // for an update replacing an existing app.
            if !finalNewApp.isHidden {
                self.homeLayoutStore.reconcile(
                    visibleAppIDs: self.sharedModel.apps.compactMap {
                        $0.appInfo.relativeBundlePath
                    },
                    prune: false)
            }

            self.installprogressVisible = false
        }
    }
    
    func startInstallFromUrl() async {
        guard let installUrlStr = await installUrlInput.open(), installUrlStr.count > 0 else {
            return
        }
        if let url = URL(string:installUrlStr), url.scheme?.lowercased() == "itms-services" {
            await installFromPlist(urlStr: installUrlStr)
            return
        }
        enqueueInstall(.url(urlStr: installUrlStr, name: nil, iconURL: nil, autoReplace: false, bundleID: nil, version: nil))
    }
    
    /// Drain the serial install queue one app at a time. installFromUrl
    /// drops requests while another install runs, so queued installs must
    /// await each other; every queued install auto-replaces its old version.
    /// Adds one job to the serial install pipeline and kicks the
    /// processor. Duplicates of the running or an already-waiting
    /// job are ignored, so no request is ever lost or doubled.
    func enqueueInstall(_ job: InstallJob) {
        let key = job.dedupeKey
        guard currentInstallJobKey != key,
              !installQueue.contains(where: { $0.dedupeKey == key }) else {
            return
        }
        installQueue.append(job)
        downloadHelper.queuedInstallCount = installQueue.count
        // Source rows show a queued ring for this app right away
        // (Ann 2026-11-25).
        if case .url(_, _, _, _, let bundleID, _) = job, let bundleID {
            downloadHelper.setSourceInstallState(bundleID, .queued)
        }
        Task { await processInstallQueue() }
    }

    /// The single install processor: drains the queue strictly
    /// one job at a time. This is the only place the perform*
    /// install functions are called from, which is what makes the
    /// pipeline serial. It also drives the capsule's session state
    /// on the download helper and collects per-job errors for the
    /// end-of-session report instead of letting each one pop an
    /// alert mid-batch.
    func processInstallQueue() async {
        guard !isInstallQueueRunning else { return }
        isInstallQueueRunning = true
        sessionTotalJobs = 0
        sessionFailures = []
        sessionSuccesses = []
        sessionWasCancelled = false
        sessionAbortedJobs = 0
        downloadHelper.isInstallSessionActive = true
        defer {
            isInstallQueueRunning = false
            downloadHelper.isInstallSessionActive = false
            downloadHelper.isInstallingPhase = false
            downloadHelper.queuedInstallCount = 0
            reportSessionResults()
        }
        while !installQueue.isEmpty {
            let job = installQueue.removeFirst()
            currentInstallJobKey = job.dedupeKey
            sessionTotalJobs += 1
            downloadHelper.queuedInstallCount = installQueue.count
            downloadHelper.isInstallingPhase = false
            // An error already pending when the job starts is not
            // this job's — leave it for the normal alert path.
            let errorWasPending = errorShow
            switch job {
            case .url(let urlStr, let name, let iconURL, let autoReplace, let bundleID, let version):
                autoReplaceNextInstall = autoReplace
                await performInstallFromUrl(urlStr: urlStr, downloadName: name, downloadIconURL: iconURL, bundleID: bundleID, version: version)
                autoReplaceNextInstall = false
            case .file(let fileUrl):
                await performInstallApp(fileUrl)
            }
            var jobFailed = false
            if errorShow && !errorWasPending {
                sessionFailures.append((jobKey: job.dedupeKey, name: job.displayName, error: errorInfo))
                errorShow = false
                jobFailed = true
            }
            // A job the user aborted at a prompt counts as neither
            // success nor failure.
            let jobAborted = lastInstallAborted
            lastInstallAborted = false
            if jobAborted {
                sessionAbortedJobs += 1
            }
            // Same accounting for a job cancelled from its source
            // row (Ann 2026-11-25) — except the session carries on
            // with the rest of the queue.
            let jobCancelled = downloadHelper.consumeCurrentJobCancelled()
            if jobCancelled {
                sessionAbortedJobs += 1
            }
            if downloadHelper.cancelled {
                // The user stopped this job (and drained the rest
                // of the queue): it counts as neither success nor
                // failure, and no success card is shown for the
                // session — failures already recorded still are.
                sessionWasCancelled = true
            } else if !jobFailed && !jobAborted && !jobCancelled {
                switch job {
                case .url(_, _, _, let autoReplace, let bundleID, let version):
                    // The card's Open button must name the app that
                    // was ACTUALLY installed (parsed from the IPA by
                    // installIpaFile), not the source's declared
                    // bundle ID — the two differ for tweaked IPAs
                    // whose real ID was changed, and the declared
                    // one then opens nothing (Ann 2026-11-24).
                    sessionSuccesses.append((name: job.displayName, isUpdate: autoReplace, version: lastInstalledVersion ?? version, bundleID: lastInstalledBundleID ?? bundleID, isLocalFile: false))
                case .file:
                    sessionSuccesses.append((name: job.displayName, isUpdate: false, version: nil, bundleID: nil, isLocalFile: true))
                }
            }
            // The job's source row goes back to its plain button
            // (or to Open, once the refreshed app list lands).
            if case .url(_, _, _, _, let bundleID, _) = job, let bundleID {
                downloadHelper.clearSourceInstallState(bundleID)
            }
            currentInstallJobKey = nil
        }
    }

    /// Presents what a finished session collected. A single job:
    /// success shows the capsule's success card, failure keeps
    /// the classic error alert. A batch: one success card with
    /// update/install counts, or — when anything failed — a
    /// persistent mixed card whose tap opens the failure summary
    /// (names and messages, kept in batchSummaryText). A session
    /// the user cancelled shows no success card, but failures
    /// recorded before the cancel are still reported.
    func reportSessionResults() {
        let failures = sessionFailures
        let successes = sessionSuccesses
        let total = sessionTotalJobs
        let cancelled = sessionWasCancelled
        let abortedJobs = sessionAbortedJobs
        sessionFailures = []
        sessionSuccesses = []
        sessionWasCancelled = false
        sessionAbortedJobs = 0
        guard total > 0 else { return }

        if total <= 1 {
            if let failure = failures.first {
                errorInfo = failure.error
                errorShow = true
            } else if !cancelled, let success = successes.first {
                downloadHelper.installCompletion = success.isLocalFile
                    ? .localFile(name: success.name)
                    : .single(name: success.name, isUpdate: success.isUpdate, version: success.version, bundleID: success.bundleID)
            }
            return
        }

        let failedJobs = Set(failures.map { $0.jobKey }).count
        let updates = successes.filter { $0.isUpdate }.count
        let installs = successes.count - updates
        if !failures.isEmpty {
            var text = "lc.install.batchSummary.result %lld %lld".localizeWithFormat(total - failedJobs - abortedJobs, failedJobs)
            for failure in failures {
                text += "\n\(failure.name)：\(failure.error)"
            }
            batchSummaryText = text
            downloadHelper.installCompletion = .batch(done: total - failedJobs - abortedJobs, failed: failedJobs, updates: updates, installs: installs)
        } else if !cancelled && abortedJobs < total {
            downloadHelper.installCompletion = .batch(done: total - abortedJobs, failed: 0, updates: updates, installs: installs)
        }
    }

    func installFromPlist(urlStr: String) async {
        if sharedModel.multiLCStatus == 2 {
            errorInfo = "lc.appList.manageInPrimaryTip".loc
            errorShow = true
            return
        }
        
        var plistUrlStr = urlStr.trimmingCharacters(in: .whitespacesAndNewlines)
        
        if plistUrlStr.lowercased().hasPrefix("itms-services://") {
            if let urlComponents = URLComponents(string: plistUrlStr),
               let queryItems = urlComponents.queryItems,
               let urlParam = queryItems.first(where: { $0.name == "url" })?.value {
                plistUrlStr = urlParam
            } else {
                errorInfo = "lc.appList.plistInvalidError".loc
                errorShow = true
                return
            }
        }
        
        guard let plistUrl = URL(string: plistUrlStr) else {
            errorInfo = "lc.appList.urlInvalidError".loc
            errorShow = true
            return
        }
        
        do {
            let (data, _) = try await URLSession.shared.data(from: plistUrl)
            
            guard let plist = try PropertyListSerialization.propertyList(from: data, options: [], format: nil) as? [String: Any],
                  let items = plist["items"] as? [[String: Any]],
                  let firstItem = items.first,
                  let assets = firstItem["assets"] as? [[String: Any]] else {
                errorInfo = "lc.appList.plistParseError".loc
                errorShow = true
                return
            }
            
            var ipaUrlStr: String?
            for asset in assets {
                if let kind = asset["kind"] as? String, kind == "software-package",
                   let url = asset["url"] as? String {
                    ipaUrlStr = url
                    break
                }
            }
            
            guard let ipaUrlStr else {
                errorInfo = "lc.appList.plistNoIpaError".loc
                errorShow = true
                return
            }
            
            enqueueInstall(.url(urlStr: ipaUrlStr, name: nil, iconURL: nil, autoReplace: false, bundleID: nil, version: nil))

        } catch {
            errorInfo = error.localizedDescription
            errorShow = true
        }
    }
    
    /// Downloads (when remote) and installs one URL job. Only
    /// ever called by the serial queue processor, so installs can
    /// never overlap — the old "drop the request while busy" gate
    /// is gone because the queue now provides the serialization.
    func performInstallFromUrl(urlStr: String, downloadName: String? = nil, downloadIconURL: URL? = nil, bundleID: String? = nil, version: String? = nil) async {

        if sharedModel.multiLCStatus == 2 {
            errorInfo = "lc.appList.manageInPrimaryTip".loc
            errorShow = true
            return
        }
        
        guard var installUrl = URL(string: urlStr) else {
            errorInfo = "lc.appList.urlInvalidError".loc
            errorShow = true
            return
        }
        
        self.installprogressVisible = true
        defer {
            self.installprogressVisible = false
        }
        
        if installUrl.isFileURL {
            // install from local, we directly call local install method
            let fileExtension = installUrl.pathExtension.lowercased()
            if fileExtension != "ipa" && fileExtension != "tipa" {
                errorInfo = "lc.appList.urlFileIsNotIpaError".loc
                errorShow = true
                return
            }
            
            let fm = FileManager.default
            var didStartAccessing = false
            if !fm.isReadableFile(atPath: installUrl.path),
               let bookmarkData = LCUtils.appGroupUserDefault.data(forKey: "LCLaunchExtensionFileBookmark") {
                do {
                    var isStale = false
                    let resolvedURL = try URL(
                        resolvingBookmarkData: bookmarkData,
                        options: URL.BookmarkResolutionOptions(rawValue: 1 << 10),
                        relativeTo: nil,
                        bookmarkDataIsStale: &isStale
                    )
                    installUrl = resolvedURL
                    didStartAccessing = resolvedURL.startAccessingSecurityScopedResource()
                } catch {
                    errorInfo =  "Failed to resolve shared IPA bookmark: \(error.localizedDescription)"
                    errorShow = true
                    return
                }
            }

            if !fm.isReadableFile(atPath: installUrl.path) && !didStartAccessing {
                didStartAccessing = installUrl.startAccessingSecurityScopedResource()
            }

            if !fm.isReadableFile(atPath: installUrl.path) && !didStartAccessing {
                errorInfo = "lc.appList.ipaAccessError".loc
                errorShow = true
                return
            }
            
            defer {
                if didStartAccessing {
                    installUrl.stopAccessingSecurityScopedResource()
                }
            }
            
            // Imports through this path are kept in the
            // downloads library too (Ann 2026-11-24), copied
            // while the security-scoped access above is active
            // — unless package keeping is off (Ann 2026-11-27).
            let importStore = LCDownloadStore.shared
            let importInStore = installUrl.standardizedFileURL.path.hasPrefix(importStore.folderURL.standardizedFileURL.path + "/")
            let importRecord = importInStore || !saveDownloadedPackages ? nil : importStore.beginImport(sourceFileURL: installUrl)
            do {
                downloadHelper.isInstallingPhase = true
                try await installIpaFile(installUrl)
                if let importRecord {
                    finalizeDownloadRecord(importRecord)
                }
            } catch is InstallUserAbort {
                lastInstallAborted = true
                // Same rule as the file-job path (Ann 2026-11-25):
                // an import copy made for an install the user then
                // aborted is removed from the library again.
                if let importRecord {
                    importStore.remove(importRecord)
                }
            } catch {
                errorInfo = error.localizedDescription
                errorShow = true
            }
            
            do {
                // delete ipa if it's in inbox
                var shouldDelete = false
                if let documentsDirectory = fm.urls(for: .documentDirectory, in: .userDomainMask).first {
                    let inboxURL = documentsDirectory.appendingPathComponent("Inbox")
                    shouldDelete = installUrl.deletingLastPathComponent().standardizedFileURL == inboxURL.standardizedFileURL
                }
                if shouldDelete {
                    try fm.removeItem(at: installUrl)
                }
            } catch {
                errorInfo = error.localizedDescription
                errorShow = true
            }
            return
        }
        
        do {
            let fileManager = FileManager.default
            // Downloads land in the downloads library and are
            // KEPT after install (Ann 2026-11-24) — the old
            // temp-folder download + delete-after-install flow
            // meant a package could only ever be installed once.
            // With package keeping off (Ann 2026-11-27) that old
            // flow is exactly what happens: download to a temp
            // file, install from it, then delete it — the
            // engine's record hooks all accept a nil record id.
            let store = LCDownloadStore.shared
            let record = saveDownloadedPackages
                ? store.beginDownload(sourceURL: urlStr, name: downloadName, bundleID: bundleID, version: version, iconURL: downloadIconURL)
                : nil
            let destinationURL = record.map { store.fileURL(for: $0) }
                ?? fileManager.temporaryDirectory.appendingPathComponent("LCInstall-\(UUID().uuidString).ipa")
            if fileManager.fileExists(atPath: destinationURL.path) {
                try fileManager.removeItem(at: destinationURL)
            }

            downloadHelper.downloadName = downloadName ?? installUrl.lastPathComponent
            downloadHelper.downloadIconURL = downloadIconURL
            // The source row's ring takes over from here: it reads
            // the helper's progress for this bundle ID (Ann
            // 2026-11-25).
            if let bundleID {
                downloadHelper.activeSourceBundleID = bundleID
                downloadHelper.setSourceInstallState(bundleID, .downloading)
            }
            do {
                try await downloadHelper.download(url: installUrl, to: destinationURL, recordID: record?.id)
            } catch {
                if let record {
                    if downloadHelper.currentJobCancelled || downloadHelper.cancelled {
                        // Cancelled by the user (Ann 2026-11-25) —
                        // from the source row's menu or the capsule's
                        // cancel-all alike: a cancel is not a pause,
                        // so the package leaves the library entirely.
                        store.remove(record)
                    } else {
                        // Keep the interrupted download listed so it
                        // can be resumed from the downloads page.
                        store.markPartial(record, downloadedBytes: downloadHelper.downloadedSize, totalBytes: downloadHelper.totalSize, resumeData: downloadHelper.lastResumeData)
                    }
                } else {
                    // No library record: the partial temp file
                    // goes away with the failure.
                    try? fileManager.removeItem(at: destinationURL)
                }
                throw error
            }
            if downloadHelper.currentJobCancelled || downloadHelper.cancelled {
                if let record {
                    store.remove(record)
                } else {
                    try? fileManager.removeItem(at: destinationURL)
                }
                return
            }
            if let record {
                store.markCompleted(record)
            }
            downloadHelper.isInstallingPhase = true
            if let bundleID {
                downloadHelper.setSourceInstallState(bundleID, .installing)
            }
            do {
                try await installIpaFile(destinationURL)
            } catch {
                // Installed or not, an unkept package's temp
                // file never lingers.
                if record == nil {
                    try? fileManager.removeItem(at: destinationURL)
                }
                throw error
            }
            if let record {
                finalizeDownloadRecord(record)
            } else {
                try? fileManager.removeItem(at: destinationURL)
            }
        } catch is InstallUserAbort {
            // The download itself completed (the record stays
            // completed); only the install was aborted.
            lastInstallAborted = true
        } catch {
            errorInfo = error.localizedDescription
            errorShow = true
        }
        
    }
    
    func removeApp(app: LCAppModel) {
        DispatchQueue.main.async {
            sharedModel.apps.removeAll { now in
                return app == now
            }
            sharedModel.hiddenApps.removeAll { now in
                return app == now
            }
            
        }
    }
    
    func changeAppVisibility(app: LCAppModel) {
        DispatchQueue.main.async {
            if app.appInfo.isHidden {
                sharedModel.apps.removeAll { now in
                    return app == now
                }
                if !sharedModel.hiddenApps.contains(app) {
                    sharedModel.hiddenApps.append(app)
                }
                UserDefaults.lcShared().mutableArrayValue(forKey: "LCGuestURLSchemes")
                    .removeObjects(in: app.appInfo.urlSchemes() as! [Any])
            } else {
                sharedModel.hiddenApps.removeAll { now in
                    return app == now
                }
                if !sharedModel.apps.contains(app) {
                    sharedModel.apps.append(app)
                }
                UserDefaults.lcShared().mutableArrayValue(forKey: "LCGuestURLSchemes")
                    .addObjects(from: app.appInfo.urlSchemes() as! [Any])
            }
            
        }
    }
    
    func launchAppWithBundleId(bundleId : String, container : String?, urlStr: String? = nil, forceJIT: Bool? = nil) async {
        if bundleId == "" {
            return
        }
        var appFound : LCAppModel? = nil
        var isFoundAppLocked = false
        // Callers pass two different keys under this one parameter:
        // the URL handler passes the bundle FOLDER name (which is
        // what relativeBundlePath holds), while the install
        // success card's Open button passes the app's real bundle
        // ID. Match either, or the card's button can never find
        // its app (Ann 2026-11-24: Open → "app not found").
        for app in sharedModel.apps {
            if app.appInfo.relativeBundlePath == bundleId || app.appInfo.bundleIdentifier() == bundleId {
                appFound = app
                if app.appInfo.isLocked {
                    isFoundAppLocked = true
                }
                break
            }
        }
        if appFound == nil && !LCUtils.appGroupUserDefault.bool(forKey: "LCStrictHiding") {
            for app in sharedModel.hiddenApps {
                if app.appInfo.relativeBundlePath == bundleId || app.appInfo.bundleIdentifier() == bundleId {
                    appFound = app
                    isFoundAppLocked = true
                    break
                }
            }
        }
        
        if appFound == nil && bundleId == "builtinSideStore" {
            appFound = LCAppModel(appInfo: BuiltInSideStoreAppInfo.shared)
        }
        
        if isFoundAppLocked && !sharedModel.isHiddenAppUnlocked {
            do {
                let result = try await LCUtils.authenticateUser()
                if !result {
                    return
                }
            } catch {
                errorInfo = error.localizedDescription
                errorShow = true
                return
            }
        }
        
        guard let appFound else {
            errorInfo = "lc.appList.appNotFoundError".loc
            errorShow = true
            return
        }

        do {
            try await appFound.runApp(multitask: nil, containerFolderName: container, urlStr: urlStr, forceJIT: forceJIT)
        } catch {
            errorInfo = error.localizedDescription
            errorShow = true
        }
        
    }
    
    func authenticateUser() async {
        do {
            if !(try await LCUtils.authenticateUser()) {
                return
            }
        } catch {
            errorInfo = error.localizedDescription
            errorShow = true
            return
        }
    }
    
    func jitLaunch(appName: String, classicMode: UInt) async {
        await jitLaunch(withScript: "", appName: appName, classicMode: classicMode)
    }

    func jitLaunch(withScript script: String, appName: String, classicMode: UInt) async {
        await MainActor.run {
            jitLog = ""
        }
        let enableJITTask = Task {
            
            let _ = await LCUtils.askForJIT(withScript: script, appName: appName, classicMode: classicMode) { newMsg in
                Task { await MainActor.run {
                    self.jitLog += "\(newMsg)\n"
                }}
            }
            guard let _ = JITEnablerType(rawValue: LCUtils.appGroupUserDefault.integer(forKey: "LCJITEnablerType")) else {
                return
            }
        }
        guard let result = await jitAlert.open(), result else {
            UserDefaults.standard.removeObject(forKey: "selected")
            enableJITTask.cancel()
            return
        }
        LCSharedUtils.launchToGuestApp(withClassicMode: classicMode)

    }
    
    func jitLaunch(withPID pid: Int, withScript script: String? = nil, appName: String) async {
        await MainActor.run {
            let encodedData = script?.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed)
                
            
            if let jitEnabler = JITEnablerType(rawValue: LCUtils.appGroupUserDefault.integer(forKey: "LCJITEnablerType")) {
                if jitEnabler == .StosDebug || jitEnabler == .StosDebugLC {
                    let encoded = encodedData.map { "&script=\($0)" } ?? ""
                    if jitEnabler == .StosDebugLC {
                        if let app = sharedModel.apps.first(where: { app in
                            return app.appInfo.urlSchemes().contains("stosdebug") &&
                            (sharedModel.multiLCStatus != 2 || app.appInfo.isShared)
                        }) {
                            if var url = URL(string: "stosdebug://enableJIT?bundleId=\(Bundle.main.bundleIdentifier!)&appName=\(appName)&pid=\(pid)&relaunchApp=false& forcePID=true\(encoded)") {
                                Task { await openWebView(urlString: url.absoluteString) }
                            }
                        } else {
                            errorInfo = "StosDebug is not found. Please install it first and switch it to shared app."
                            errorShow = true
                            return
                        }
                    } else {
                        if var url = URL(string: "stosdebug://enableJIT?bundleId=\(Bundle.main.bundleIdentifier!)&appName=\(appName)&pid=\(pid)&forcePID=true\(encoded)") {
                            UIApplication.shared.open(url)
                        }
                    }
                    return
                }
                
                let encoded = encodedData.map { "&script-data=\($0)" } ?? ""
                if let url = URL(string: "stikjit://enable-jit?bundle-id=\(Bundle.main.bundleIdentifier!)&pid=\(pid)\(encoded)") {
                    if jitEnabler == .StikJITLC {
                        if let app = sharedModel.apps.first(where: { app in
                            return app.appInfo.urlSchemes().contains("stikjit") &&
                            (sharedModel.multiLCStatus != 2 || app.appInfo.isShared)
                        }) {
                            Task { await openWebView(urlString: url.absoluteString) }
                        } else {
                            errorInfo = "StikDebug is not found. Please install it first and switch it to shared app."
                            errorShow = true
                            return
                        }
                    } else {
                        UIApplication.shared.open(url)
                    }
                }
            }
        }
    }

    func showRunWhenMultitaskAlert() async -> Bool? {
        return await runWhenMultitaskAlert.open()
    }
    
    func installMdm(data: Data) {
        safariViewURL = URL(string:"data:application/x-apple-aspen-config;base64,\(data.base64EncodedString())")!
        safariViewOpened = true
    }
    
    func openNavigationView(view: AnyView) {
        navigateTo = view
        isNavigationActive = true
    }
    
    func promptForGeneratedIconStyle() async -> GeneratedIconStyle? {
        if #available(iOS 18.0, *) {
            return await generatedIconStyleSelector.open()
        } else {
            return .Light
        }
        
    }
    
    func closeNavigationView() {
        isNavigationActive = false
        navigateTo = nil
    }
    
    func copyError() {
        UIPasteboard.general.string = errorInfo
    }
    
    func handleURL(url : URL) {
        if url.isFileURL {
            enqueueInstall(.url(urlStr: url.absoluteString, name: nil, iconURL: nil, autoReplace: false, bundleID: nil, version: nil))
            return
        }
        
        if url.scheme == "sidestore" && UserDefaults.sideStoreExist() {
            UserDefaults.standard.setValue(url.absoluteString, forKey: "launchAppUrlScheme")
            LCUtils.openSideStore(delegate: self)
            return
        }
        
        if url.host == "open-web-page" || url.host == "open-url" {
            if let urlComponent = URLComponents(url: url, resolvingAgainstBaseURL: false), let queryItem = urlComponent.queryItems?.first {
                if queryItem.value?.isEmpty ?? true {
                    return
                }
                
                if let decodedData = Data(base64Encoded: queryItem.value ?? ""),
                   let decodedUrl = String(data: decodedData, encoding: .utf8) {
                    Task { await openWebView(urlString: decodedUrl) }
                }
            }
        } else if url.host == "livecontainer-launch" {
            if let components = URLComponents(url: url, resolvingAgainstBaseURL: false) {
                var bundleId : String? = nil
                var containerName : String? = nil
                var forceJIT: Bool? = nil
                var urlStr: String? = nil
                for queryItem in components.queryItems ?? [] {
                    if queryItem.name == "bundle-name", let bundleId1 = queryItem.value {
                        bundleId = bundleId1
                    } else if queryItem.name == "container-folder-name", let containerName1 = queryItem.value {
                        containerName = containerName1
                    } else if queryItem.name == "jit", let forceJIT1 = queryItem.value {
                        if forceJIT1 == "true" {
                            forceJIT = true
                        } else if forceJIT1 == "false" {
                            forceJIT = false
                        }
                    } else if queryItem.name == "open-url" {
                        if let decodedData = Data(base64Encoded: queryItem.value ?? ""),
                           let decodedUrl = String(data: decodedData, encoding: .utf8) {
                            urlStr = decodedUrl
                        }
                    }
                }
                if let bundleId, bundleId != "ui"{
                    Task { await launchAppWithBundleId(bundleId: bundleId, container: containerName, urlStr: urlStr, forceJIT: forceJIT) }
                }
            }
        } else if url.host == "install" {
            if let components = URLComponents(url: url, resolvingAgainstBaseURL: false) {
                var installUrl : String? = nil
                for queryItem in components.queryItems ?? [] {
                    if queryItem.name == "url", let installUrl1 = queryItem.value {
                        installUrl = installUrl1
                    }
                }
                if let installUrl {
                    enqueueInstall(.url(urlStr: installUrl, name: nil, iconURL: nil, autoReplace: false, bundleID: nil, version: nil))
                }
            }
        }
    }
    
}

extension View {
    func apply<V: View>(@ViewBuilder _ block: (Self) -> V) -> V { block(self) }
}

/// The ghost with its place: the only view that
/// observes the ghost model, so following the
/// finger re-renders this and nothing above it.
/// Everything else about the ghost (which icon,
/// its name, the landing) is discrete and arrives
/// as values from the list.
/// The drag-diagnostics readout: the grid's last
/// judgement line over the frame line, small
/// monospaced text on a dark plate at the desktop's
/// top, mounted only while Settings' toggle is on.
/// It alone observes the diagnostics model, so the
/// per-move writes re-render this and nothing else.
struct LCHomeDiagnosticsOverlay: View {
    @ObservedObject var diagnostics: LCHomeDiagnosticsModel
    let frameLine: String

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(frameLine)
            Text(diagnostics.line.isEmpty ? "drag -" : diagnostics.line)
        }
        .font(.system(size: 10, design: .monospaced))
        .foregroundStyle(.white)
        .padding(.horizontal, 8)
        .padding(.vertical, 5)
        .background(Color.black.opacity(0.55),
                    in: RoundedRectangle(cornerRadius: 8))
        .fixedSize()
        .accessibilityHidden(true)
    }
}

struct LCHomeGhostHost<Icon: View>: View {
    @ObservedObject var ghost: LCHomeGhostModel
    let iconSize: CGFloat
    var tileSize: CGSize? = nil
    let cellWidth: CGFloat
    let title: String
    let landing: LCHomeLanding?
    /// The dragged item and the coordinator holding
    /// whether its ghost already rose: a ghost view
    /// rebuilt mid-drag starts risen instead of
    /// shrinking and rising a second time.
    var raisedItemID: String? = nil
    var coordinator: LCHomeDragCoordinator? = nil
    @ViewBuilder let icon: () -> Icon

    var body: some View {
        LCHomeDragGhost(
            iconSize: iconSize,
            tileSize: tileSize,
            cellWidth: cellWidth,
            title: title,
            center: landing?.center ?? ghost.location,
            landing: landing,
            startsRaised: raisedItemID != nil
                && coordinator?.ghostRaisedItemID == raisedItemID,
            onRaised: { coordinator?.ghostRaisedItemID = raisedItemID }
        ) {
            icon()
        }
    }
}

/// The search pill with the pages' fractional
/// place: the only view that observes the paging
/// model's progress, so the dots cross-fade per
/// swipe frame without the list or Dock
/// re-rendering. The rest of the pill's state is
/// discrete and arrives as values.
struct LCHomePillHost: View {
    @ObservedObject var paging: LCHomePagingModel
    var foregroundColor: Color = .white
    let pageCount: Int
    let currentPage: Int
    let editShowsDots: Bool
    let tapOpensSearch: Bool
    let action: () -> Void
    var onLongHold: (() -> Void)? = nil
    var onScrubPage: ((Int) -> Void)? = nil

    var body: some View {
        LCHomeSearchPill(
            foregroundColor: foregroundColor,
            pageCount: pageCount,
            currentPage: currentPage,
            pageProgress: paging.progress,
            showsDots: editShowsDots || paging.dotsVisible,
            tapOpensSearch: tapOpensSearch,
            action: action,
            onLongHold: onLongHold,
            onScrubPage: onScrubPage
        )
    }
}

/// The dragged icon as it follows the finger and
/// flies to its place (old zc HomeLiftedIconCopy):
/// laid out like the cell it stands in for — icon
/// over name — anchored on the icon's centre, so
/// growing and shrinking never move it off the
/// finger or off its landing slot. It mounts as
/// exactly the icon picked up and rises under lift;
/// once the coordinator says it is landing, its
/// implicit drop animation on that value flies it
/// home, shrinking back to size (or away into a
/// folder), the shadow out and the name back in.
struct LCHomeDragGhost<Icon: View>: View {
    let iconSize: CGFloat
    var tileSize: CGSize? = nil
    let cellWidth: CGFloat
    let title: String
    /// The icon's centre on screen: the finger while
    /// dragging, the landing slot once dropped.
    let center: CGPoint
    let landing: LCHomeLanding?
    /// This drag's ghost already rose once (held by
    /// the coordinator): start risen, no second
    /// shrink-and-rise if the view was rebuilt.
    var startsRaised = false
    var onRaised: () -> Void = {}
    @ViewBuilder let icon: () -> Icon

    /// Whether the icon has risen under the finger
    /// since it was picked up.
    @State private var isRaised = false

    private var tileHeight: CGFloat {
        tileSize?.height ?? iconSize
    }

    private var cellHeight: CGFloat {
        tileHeight + LCHomeDesign.labelSpacing + LCHomeDesign.labelLineHeight
    }

    private var isUp: Bool {
        isRaised && landing == nil
    }

    var body: some View {
        VStack(spacing: LCHomeDesign.labelSpacing) {
            icon()
            Text(title)
                .font(.system(size: LCHomeDesign.labelFontSize, weight: .medium))
                .foregroundStyle(.white)
                .shadow(color: LCHomeDesign.labelShadow,
                        radius: LCHomeDesign.labelShadowRadius, y: 1)
                .lineLimit(1)
                .multilineTextAlignment(.center)
                .frame(maxWidth: .infinity,
                       minHeight: LCHomeDesign.labelLineHeight,
                       alignment: .top)
                // The name fades as the icon rises,
                // back in as it lands — unless it
                // lands in the Dock, where icons wear
                // no name, or into a folder, where it
                // shrinks away whole.
                .opacity(isUp || (landing?.intoDock ?? false)
                         || (landing?.intoFolder ?? false) ? 0 : 1)
        }
        .frame(width: cellWidth, height: cellHeight, alignment: .top)
        .scaleEffect(scale,
                     anchor: UnitPoint(x: 0.5,
                                       y: tileHeight / 2 / cellHeight))
        .opacity((landing?.intoFolder ?? false) ? 0 : 1)
        .shadow(color: .black.opacity(isUp ? LCHomeDesign.liftedShadowOpacity : 0),
                radius: LCHomeDesign.liftedShadowRadius,
                y: LCHomeDesign.liftedShadowOffset)
        .position(x: center.x,
                  y: center.y - tileHeight / 2 + cellHeight / 2)
        // The flight home is this implicit animation:
        // the drop's one reflow transaction begins
        // the landing, and the ghost alone rides the
        // drop curve to its place while the
        // neighbours reflow. No transaction is opened
        // for the ghost itself.
        .animation(LCHomeDesign.drop, value: landing)
        .onAppear {
            if startsRaised {
                isRaised = true
            } else {
                withAnimation(LCHomeDesign.lift) {
                    isRaised = true
                }
                onRaised()
            }
        }
    }

    /// How big the ghost shows: risen under the
    /// finger, shrinking into a folder, or the size
    /// of the icon it lands as.
    private var scale: CGFloat {
        if isUp {
            return CGFloat(LCHomeDesign.liftedScale)
        }
        if landing?.intoFolder ?? false {
            return CGFloat(LCHomeDesign.intoFolderScale)
        }
        return 1
    }
}

/// The desktop as a drop target for an icon dragged
/// out of its long-press menu (old zc's
/// HomeIconDropDelegate): once the menu is open it
/// has the touch, and only the drag session can
/// carry the finger on from there, so the first
/// move enters edit mode and picks the icon up
/// through the shared drag, and letting go drops
/// it where it hovers. Only a drag this desktop
/// offered is taken — the coordinator knows which
/// icon's menu is open, and a foreign drag
/// validates against nothing.
struct LCHomeMenuDropDelegate: DropDelegate {
    let coordinator: LCHomeDragCoordinator
    let isInDock: (String) -> Bool
    let onBegin: () -> Void

    func validateDrop(info: DropInfo) -> Bool {
        coordinator.menuDragItemID != nil
    }

    func dropEntered(info: DropInfo) {
        follow(info.location)
    }

    func dropUpdated(info: DropInfo) -> DropProposal? {
        follow(info.location)
        return DropProposal(operation: .move)
    }

    func dropExited(info: DropInfo) {
        finish(info.location)
    }

    func performDrop(info: DropInfo) -> Bool {
        finish(info.location)
        return true
    }

    private func follow(_ location: CGPoint) {
        guard let itemID = coordinator.menuDragItemID else { return }
        if coordinator.draggingItemID != itemID {
            onBegin()
            // An icon whose menu was opened inside a
            // folder starts as a folder drag, so the
            // folder edits with it and lets it out
            // past the panel's edge.
            let source: LCHomeDragSource
            if let folderID = coordinator.menuDragFolderID {
                source = .folder(folderID)
            } else {
                source = isInDock(itemID) ? .dock : .desktop
            }
            coordinator.begin(itemID: itemID, source: source,
                              location: location,
                              iconCenter: coordinator.menuDragIconCenter)
        } else {
            coordinator.update(location: location)
        }
        // The grid judges the hover, fed directly
        // from the drop's move — the menu route of
        // the shared drag, like the desktop, folder
        // and Dock gestures feed theirs.
        coordinator.notifyHover()
    }

    private func finish(_ location: CGPoint) {
        if coordinator.draggingItemID != nil,
           coordinator.draggingItemID == coordinator.menuDragItemID {
            coordinator.end(location: location)
        }
        coordinator.clearMenuDrag()
    }
}
