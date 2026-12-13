//
//  LCSettingsView.swift
//  LiveContainerSwiftUI
//
//  Created by s s on 2024/8/21.
//

import Foundation
import SwiftUI
import UIKit
import UserNotifications

enum JITEnablerType : Int, CaseIterable, Identifiable {
    var id: Int { rawValue }
    case SideJITServer = 0
    case StikJIT = 1
    case JITStreamerEBLegacy = 2
    case StikJITLC = 3
    case SideStore = 4
    case StosDebug = 5
    case StosDebugLC = 6

    var displayName: String {
        switch self {
        case .StikJIT: "StikDebug"
        case .StikJITLC: "StikDebug (Another LiveContainer/Multitask)"
        case .StosDebug: "StosDebug"
        case .StosDebugLC: "StosDebug (Another LiveContainer/Multitask)"
        case .SideStore: "SideStore"
        case .JITStreamerEBLegacy: "JitStreamer-EB (Relaunch)"
        case .SideJITServer: "SideJITServer/JITStreamer 2.0"
        }
    }
}


// iOS Settings-style row icon: white symbol on a
// colored rounded square, as zContainer's Settings
// rows draw theirs.
struct LCSettingsRowLabel: View {
    let title: String
    let systemImage: String
    let color: Color
    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: systemImage)
                .font(.system(size: 15, weight: .medium))
                .foregroundColor(.white)
                .frame(width: 29, height: 29)
                .background(color)
                .cornerRadius(7)
            Text(title)
        }
    }
}

struct LCSettingsView: View {
    @State var errorShow = false
    @State var errorInfo = ""
    @State var successShow = false
    @State var successInfo = ""

    @State private var certificateDataFound = false

    @StateObject private var certificateImportAlert = YesNoHelper()
    @StateObject private var certificateImportFromBuiltInSideStoreAlert = YesNoHelper()
    @StateObject private var certificateRemoveAlert = YesNoHelper()
    @StateObject private var certificateImportFileAlert = AlertHelper<URL>()
    @StateObject private var certificateImportPasswordAlert = InputHelper()


    @AppStorage("LCSwitchAppWithoutAsking") var silentSwitchApp = false
    @AppStorage("LCOpenWebPageWithoutAsking") var silentOpenWebPage = false
    @AppStorage("LCDontSignApp", store: LCUtils.appGroupUserDefault) var dontSignApp = false
    @AppStorage("LCStrictHiding", store: LCUtils.appGroupUserDefault) var strictHiding = false
    @AppStorage("dynamicColors", store: LCUtils.appGroupUserDefault) var dynamicColors = true
    @AppStorage(LCAppearance.defaultsKey, store: LCUtils.appGroupUserDefault) var appearanceModeRawValue = LCAppearanceMode.automatic.rawValue

    @AppStorage("LCSideJITServerAddress", store: LCUtils.appGroupUserDefault) var sideJITServerAddress : String = ""
    @AppStorage("LCDeviceUDID", store: LCUtils.appGroupUserDefault) var deviceUDID: String = ""
    @AppStorage("LCJITEnablerType", store: LCUtils.appGroupUserDefault) var JITEnabler: JITEnablerType = .SideJITServer

    @State var store : Store = .Unknown

    @AppStorage("LCLoadTweaksToSelf") var injectToLCItelf = false
    @AppStorage("LCIgnoreJITOnLaunch") var ignoreJITOnLaunch = false
    @AppStorage("LCSelected32BitEmulator", store: LCUtils.appGroupUserDefault) var selected32BitEmulator : String = ""
    @AppStorage("LCKeepSelectedWhenQuit") var keepSelectedWhenQuit = false
    @AppStorage("LCWaitForDebugger") var waitForDebugger = false
    @AppStorage("LCSharePrivateDataWithLiveProcess") var sharePrivateDataWithLiveProcess = false
    @AppStorage("BKNoWatchdogs") var disableLiveProcessWatchdog = false

    @EnvironmentObject private var sharedModel : SharedModel
    @EnvironmentObject private var sourcesViewModel: AltStoreSourcesViewModel
    @EnvironmentObject private var downloadHelper: DownloadHelper
    // zContainer-style home (2026-12-12): Sources and
    // Tweaks moved here from the old tab bar. They are
    // pushed inside this page's NavigationView (their
    // embedded form drops their own), so a left-edge
    // swipe in them pops back to Settings like any
    // pushed page. As sheets that swipe reached the
    // morph host's edge gesture instead and froze.
    @State private var showSources = false
    @Environment(\.dismiss) private var dismissSettings
    // The morph's explicit close (shrink back into
    // the desktop Settings icon, as the left-edge
    // swipe return does). dismiss() must not be
    // used while this is set: it bypasses the morph
    // host and vanishes the panel at once, which
    // animated differently from — and laggier
    // than — the swipe return. The X button and
    // the drag-down close at the bottom of this
    // file both go through it, so every way out
    // shrinks into the icon on the same spring.
    @Environment(\.lcSettingsClose) private var lcSettingsClose
    @State private var showTweaks = false
    @State private var showHelp = false
    @AppStorage("LCSourceUpdateBadgeCount") private var sourceUpdateBadgeCount = 0

    // Downloads-library switches (Ann 2026-11-27): the
    // downloads page itself (on by default; turning it
    // off also turns package keeping off — there would
    // be nowhere to see the packages), and keeping
    // installed packages in it.
    @AppStorage("LCSaveDownloadedPackages") var saveDownloadedPackages = true
    @AppStorage("LCDownloadsPageEnabled") var downloadsPageEnabled = true
    @State private var isViewAppeared = false

    let storeName = LCUtils.getStoreName()

    init() {
        _certificateDataFound = State(initialValue: LCSharedUtils.certificatePassword() != nil)
        _store = State(initialValue: LCUtils.store())
    }

    var body: some View {
        NavigationView {
            Form {
                if sharedModel.multiLCStatus != 2 {
                    Section {
                        NavigationLink(isActive: $showSources) {
                            LCSourcesView(embedded: true)
                                .environmentObject(sharedModel)
                                .environmentObject(downloadHelper)
                                .environmentObject(sourcesViewModel)
                        } label: {
                            HStack {
                                LCSettingsRowLabel(title: "lc.tabView.sources".loc, systemImage: "books.vertical.fill", color: .orange)
                                Spacer()
                                if sourceUpdateBadgeCount > 0 {
                                    Text("\(sourceUpdateBadgeCount)")
                                        .foregroundStyle(.secondary)
                                }
                            }
                        }
                        NavigationLink(isActive: $showTweaks) {
                            LCTweaksView(embedded: true)
                                .environmentObject(sharedModel)
                        } label: {
                            LCSettingsRowLabel(title: "lc.tabView.tweaks".loc, systemImage: "wrench.and.screwdriver.fill", color: .gray)
                        }
                        if UserDefaults.sideStoreExist() {
                            Button {
                                LCUtils.openSideStore()
                            } label: {
                                LCSettingsRowLabel(title: "SideStore", systemImage: "bag.fill", color: .blue)
                            }
                        }
                        Button {
                            showHelp = true
                        } label: {
                            LCSettingsRowLabel(title: "Help", systemImage: "questionmark.circle.fill", color: .green)
                        }
                    }
                }
                Section {
                    NavigationLink {
                        AppsSettingsView()
                    } label: {
                        LCSettingsRowLabel(title: "lc.tabView.apps".loc, systemImage: "square.grid.2x2.fill", color: .indigo)
                    }
                    SettingsAddAppRow()
                }
                Section{
                    Toggle(isOn: $dynamicColors) {
                        Text("lc.settings.dynamicColors".loc)
                    }
                    // Appearance (zContainer style):
                    // automatic / light / dark preview
                    // cards, with the home-wallpaper
                    // entry below them on that page.
                    NavigationLink {
                        LCAppearanceSettingsView()
                    } label: {
                        HStack {
                            LCSettingsRowLabel(title: "外观", systemImage: "sun.max.fill", color: .blue)
                            Spacer()
                            Text((LCAppearanceMode(rawValue: appearanceModeRawValue) ?? .automatic).displayName)
                                .foregroundStyle(.secondary)
                        }
                    }
                    NavigationLink {
                        WallpaperSettingsView()
                    } label: {
                        LCSettingsRowLabel(title: "zc.settings.wallpaper".loc, systemImage: "photo.fill", color: .teal)
                    }
                } header: {
                    Text("lc.settings.interface".loc)
                }

                Section {
                    Toggle(isOn: $silentSwitchApp) {
                        Text("lc.settings.silentSwitchApp".loc)
                    }
                    Toggle(isOn: $silentOpenWebPage) {
                        Text("lc.settings.silentOpenWebPage".loc)
                    }
                    Toggle(isOn: $dontSignApp) {
                        Text("lc.settings.dontSign".loc)
                    }
                    Button {
                        clearNotifications()
                    } label: {
                        Text("lc.settings.clearNotifications".loc)
                    }
                } header: {
                    Text("lc.settings.behavior".loc)
                } footer: {
                    VStack(alignment: .leading) {
                        Text("lc.settings.silentSwitchAppDesc".loc)
                        Text("lc.settings.silentOpenWebPageDesc".loc)
                        Text("lc.settings.dontSignDesc".loc)
                    }
                }

                if sharedModel.isHiddenAppUnlocked {
                    Section {
                        Toggle(isOn: $strictHiding) {
                            Text("lc.settings.strictHiding".loc)
                        }
                    } footer: {
                        Text("lc.settings.strictHidingDesc".loc)
                    }
                }

                // Source Management (Ann 2026-11-27): the
                // manage-sources entry that used to sit
                // here is gone (the sources tab manages
                // its own); the section now carries the
                // downloads-library switches. Hidden in
                // the second instance, which has no
                // sources tab.
                if sharedModel.multiLCStatus != 2 {
                    Section {
                        Toggle(isOn: $downloadsPageEnabled) {
                            Text("lc.settings.enableDownloadsPage".loc)
                        }
                        .onChange(of: downloadsPageEnabled) { enabled in
                            // Turning the downloads page off
                            // turns package keeping off with
                            // it.
                            if !enabled {
                                saveDownloadedPackages = false
                            }
                        }
                        Toggle(isOn: $saveDownloadedPackages) {
                            Text("lc.settings.savePackages".loc)
                        }
                        .disabled(!downloadsPageEnabled)
                    } header: {
                        Text("lc.settings.sourceManagement".loc)
                    }
                }

                // Background & Multitasking (Ann 2026-11-27):
                // Multiple LiveContainers, Multitask and
                // Background Keep-Alive used to be three
                // separate cards; they now share one group.
                // Each row keeps its own availability rules,
                // and the second-instance diagnose link that
                // lived in the multi-LC card stays with it.
                Section {
                    if (store != .Unknown && store != .ADP) || LCUtils.isAppGroupAltStoreLike() {
                        NavigationLink {
                            LCMultiLCManagementView()
                        } label: {
                            if sharedModel.multiLCStatus == 0 {
                                LCSettingsRowLabel(title: "lc.settings.multiLC".loc, systemImage: "square.on.square", color: .indigo)
                            } else if sharedModel.multiLCStatus == 2 {
                                LCSettingsRowLabel(title: "lc.settings.multiLCIsSecond".loc, systemImage: "square.on.square", color: .indigo)
                            }
                        }
                        .disabled(sharedModel.multiLCStatus == 2)

                        if sharedModel.multiLCStatus == 2 {
                            NavigationLink {
                                LCJITLessDiagnoseView()
                            } label: {
                                LCSettingsRowLabel(title: "lc.settings.jitlessDiagnose".loc, systemImage: "stethoscope", color: .pink)
                            }
                        }
                    }

                    if #available(iOS 16.1, *) {
                        NavigationLink {
                            LCMultitaskSettingView()
                        } label: {
                            LCSettingsRowLabel(title: "lc.appBanner.multitask".loc, systemImage: "rectangle.on.rectangle", color: .purple)
                        }
                    }

                    NavigationLink {
                        LCKeepAliveSettingsView()
                    } label: {
                        LCSettingsRowLabel(title: "lc.keepAlive.entry".loc, systemImage: "moon.fill", color: .indigo)
                    }
                } header: {
                    Text("lc.settings.backgroundMultitask".loc)
                }

                if sharedModel.multiLCStatus != 2 {
                    Section{
                        if !certificateDataFound {
                            Button {
                                Task{ await importCertificate() }
                            } label: {
                                Text("lc.settings.importCertificate".loc)
                            }
                        } else {
                            Button {
                                Task{ await removeCertificate() }
                            } label: {
                                Text("lc.settings.removeCertificate".loc)
                            }
                        }
                        if store == .AltStore || store == .SideStore {
                            Button {
                                Task{ await importCertificateFromSideStore() }
                            } label: {
                                if certificateDataFound {
                                    Text("lc.settings.refreshCertificateFromStore %@".localizeWithFormat(storeName))
                                } else {
                                    Text("lc.settings.importCertificateFromStore %@".localizeWithFormat(storeName))
                                }
                            }
                        }

                        NavigationLink {
                            LCJITLessDiagnoseView()
                        } label: {
                            LCSettingsRowLabel(title: "lc.settings.jitlessDiagnose".loc, systemImage: "stethoscope", color: .pink)
                        }

                    } header: {
                        Text("lc.settings.jitLess".loc)
                    } footer: {
                        Text("lc.settings.jitLessDesc".loc)
                    }
                }
                Section {
                    if JITEnabler == .SideJITServer || JITEnabler == .JITStreamerEBLegacy {
                        HStack {
                            Text("lc.settings.JitAddress".loc)
                            Spacer()
                            TextField(JITEnabler == .SideJITServer ? "http://x.x.x.x:8080" : "http://[fd00::]:9172", text: $sideJITServerAddress)
                                .multilineTextAlignment(.trailing)
                        }
                    }
                    if JITEnabler == .SideJITServer {
                        HStack {
                            Text("lc.settings.JitUDID".loc)
                            Spacer()
                            TextField("", text: $deviceUDID)
                                .multilineTextAlignment(.trailing)
                        }
                    }
                    Picker(selection: $JITEnabler) {
                        ForEach(JITEnablerType.allCases) { enablerType in
                            Text(enablerType.displayName).tag(enablerType)
                        }
                    } label: {
                        Text("lc.settings.jitEnabler".loc)
                    }

                } header: {
                    Text("JIT")
                } footer: {
                    Text("lc.settings.JitDesc".loc)
                }

                Section {
                    if sharedModel.multiLCStatus != 2 {
                        NavigationLink {
                            LCStorageManagementView()
                        } label: {
                            LCSettingsRowLabel(title: "lc.settings.storageManagement".loc, systemImage: "internaldrive.fill", color: .gray)
                        }
                    }
                    NavigationLink {
                        LCDataManagementView()
                    } label: {
                        LCSettingsRowLabel(title: "lc.settings.dataManagement".loc, systemImage: "folder.fill", color: .cyan)
                    }
                    Picker(selection: $selected32BitEmulator) {
                        ForEach(sharedModel.arm32EmuApps, id: \.self) { app in
                            Text("lc.common.none".loc).tag("")
                            Text(app.appInfo.displayName()).tag(app.appInfo.relativeBundlePath!)
                        }
                    } label: {
                        Text("lc.settings.selected32BitEmulator".loc)
                    }
                }

                Section {
                    HStack {
                        Image("GitHub")
                        Button("LiveContainer/LiveContainer") {
                            openGitHub()
                        }
                    }
                    HStack {
                        Image("Twitter")
                        Button("khanhduytran0") {
                            openTwitter()
                        }
                    }
                    HStack {
                        Image("GitHub")
                        Button("Huge_Black") {
                            openGitHub2()
                        }
                    }
                } header: {
                    Text("lc.settings.about".loc)
                } footer: {
                    Text("lc.settings.warning".loc)
                }

                VStack{
                    Text(LCUtils.getVersionInfo())
                        .foregroundStyle(.gray)
                        .onTapGesture(count: 5) {
                            sharedModel.developerMode = true
                        }
                }
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .center)
                    .background(Color(UIColor.systemGroupedBackground))
                    .listRowInsets(EdgeInsets())

                if sharedModel.developerMode {
                    Section {
                        Toggle(isOn: $injectToLCItelf) {
                            Text("lc.settings.injectLCItself".loc)
                        }
                        Toggle(isOn: $ignoreJITOnLaunch) {
                            Text("lc.settings.developer.ignoreJITOnLaunch".loc)
                        }
                        Toggle(isOn: $keepSelectedWhenQuit) {
                            Text("lc.settings.developer.keepSelectedWhenQuit".loc)
                        }
                        Toggle(isOn: $waitForDebugger) {
                            Text("lc.settings.developer.waitForDebugger".loc)
                        }
                        Toggle(isOn: $sharePrivateDataWithLiveProcess) {
                            Text("lc.settings.developer.sharePrivateData".loc)
                        }
                        Toggle(isOn: $disableLiveProcessWatchdog) {
                            Text("lc.settings.developer.disableWatchdog".loc)
                        }
                        Button {
                            export()
                        } label: {
                            Text("lc.settings.developer.exportCert".loc)
                        }
                        Button {
                            exportDyld()
                        } label: {
                            Text("lc.settings.developer.exportDyld".loc)
                        }
                        Button {
                            Task { await nukeSideStore() }
                        } label: {
                            Text("lc.settings.developer.nukeSideStore".loc)
                        }
                        Button {
                            exportMainBundle()
                        } label: {
                            Text("lc.settings.developer.exportMainBundle".loc)
                        }
                        Button {
                            resetSymbolOffsets()
                        } label: {
                            Text("lc.settings.developer.resetSymbolOffsets".loc)
                        }
                        Button {
                            presentFLEXOverlay()
                        } label: {
                            Text("lc.settings.developer.showFLEXOverlay".loc)
                        }
                        .disabled(NSClassFromString("FLEXManager") == nil)
                    } header: {
                        Text("lc.settings.developer.title".loc)
                    } footer: {
                        Text("lc.settings.injectLCItselfDesc".loc)
                    }
                }
            }
            .navigationBarTitle("lc.tabView.settings".loc)
            .toolbar {
                // Settings opens full-screen zooming out
                // of its Dock/desktop icon; this button
                // shrinks it back into that icon, the
                // same return as the left-edge swipe.
                ToolbarItem(placement: .topBarTrailing) {
                    Button {
                        if let lcSettingsClose {
                            lcSettingsClose()
                        } else {
                            dismissSettings()
                        }
                    } label: {
                        Image(systemName: "xmark.circle.fill")
                            .foregroundStyle(.secondary)
                    }
                    .accessibilityLabel(Text("lc.common.done".loc))
                }
            }
            .alert("lc.common.error".loc, isPresented: $errorShow){
            } message: {
                Text(errorInfo)
            }
            .alert("lc.common.success".loc, isPresented: $successShow){
            } message: {
                Text(successInfo)
            }
            .alert("lc.settings.importCertificate".loc, isPresented: $certificateImportAlert.show) {
                Button {
                    certificateImportAlert.close(result: true)
                } label: {
                    Text("lc.common.ok".loc)
                }

                Button("lc.common.cancel".loc, role: .cancel) {
                    certificateImportAlert.close(result: false)
                }
            } message: {
                Text("lc.settings.importCertificateDesc".loc)
            }
            .alert("lc.settings.removeCertificate".loc, isPresented: $certificateRemoveAlert.show) {
                Button(role: .destructive) {
                    certificateRemoveAlert.close(result: true)
                } label: {
                    Text("lc.common.ok".loc)
                }

                Button("lc.common.cancel".loc, role: .cancel) {
                    certificateRemoveAlert.close(result: false)
                }
            } message: {
                Text("lc.settings.removeCertificateDesc".loc)
            }
            .alert("lc.settings.importCertFromBuiltinSideStore".loc, isPresented: $certificateImportFromBuiltInSideStoreAlert.show) {
                Button {
                    certificateImportFromBuiltInSideStoreAlert.close(result: true)
                } label: {
                    Text("lc.common.ok".loc)
                }
                Button("lc.common.cancel".loc, role: .cancel) {
                    certificateImportFromBuiltInSideStoreAlert.close(result: false)
                }
            } message: {
                Text("lc.settings.importCertFromBuiltinSideStoreDesc".loc)
            }
            .betterFileImporter(isPresented: $certificateImportFileAlert.show, types: [.p12], multiple: false, callback: { fileUrls in
                certificateImportFileAlert.close(result: fileUrls[0])
            }, onDismiss: {
                certificateImportFileAlert.close(result: nil)
            })
            .textFieldAlert(
                isPresented: $certificateImportPasswordAlert.show,
                title: "lc.settings.importCertificateInputPassword".loc,
                text: $certificateImportPasswordAlert.initVal,
                placeholder: "",
                action: { newText in
                    certificateImportPasswordAlert.close(result: newText)
                },
                actionCancel: {_ in
                    certificateImportPasswordAlert.close(result: nil)
                    certificateImportPasswordAlert.show = false
                }
            )
        }
        .navigationViewStyle(StackNavigationViewStyle())
        .onChange(of: showSources) { shown in
            if shown {
                sharedModel.selectedTab = .sources
            } else {
                sharedModel.settingsDestination = nil
                if sharedModel.selectedTab == .sources {
                    sharedModel.selectedTab = .settings
                }
            }
        }
        .onChange(of: showTweaks) { shown in
            if shown {
                sharedModel.selectedTab = .tweaks
            } else {
                sharedModel.settingsDestination = nil
                if sharedModel.selectedTab == .tweaks {
                    sharedModel.selectedTab = .settings
                }
            }
        }
        .sheet(isPresented: $showHelp) {
            LCHelpView(isPresent: $showHelp)
        }
        .onAppear {
            // Deep link to Sources: Settings was opened
            // with a destination, present it once this
            // sheet's own presentation has settled.
            presentSettingsDestination()
        }
        .onChange(of: sharedModel.settingsDestination) { _ in
            presentSettingsDestination()
        }
        .onAppear() {
            if !isViewAppeared {
                guard sharedModel.selectedTab == .settings, let link = sharedModel.deepLink else { return }
                sharedModel.deepLink = nil
                handleURL(url: link)
                isViewAppeared = true
            }
        }
        .onChange(of: sharedModel.deepLink) { link in
            guard sharedModel.selectedTab == .settings, let link else { return }
            sharedModel.deepLink = nil
            handleURL(url: link)
        }
    }

    func presentSettingsDestination() {
        let destination = sharedModel.settingsDestination
        guard destination == .sources || destination == .tweaks else { return }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) {
            if destination == .sources {
                showSources = true
            } else if destination == .tweaks {
                showTweaks = true
            }
        }
    }

    func openGitHub() {
        UIApplication.shared.open(URL(string: "https://github.com/LiveContainer/LiveContainer")!)
    }

    func openGitHub2() {
        UIApplication.shared.open(URL(string: "https://github.com/hugeBlack")!)
    }

    func openTwitter() {
        UIApplication.shared.open(URL(string: "https://twitter.com/khanhduytran0")!)
    }

    func clearNotifications() {
        let notificationCenter = UNUserNotificationCenter.current()
        notificationCenter.removeAllDeliveredNotifications()
        notificationCenter.removeAllPendingNotificationRequests()
        if #available(iOS 16.0, *) {
            notificationCenter.setBadgeCount(0)
        } else {
            UIApplication.shared.applicationIconBadgeNumber = 0
        }
    }

    func export() {
        let fileManager = FileManager.default
        let documentsURL = fileManager.urls(for: .documentDirectory, in: .userDomainMask).first!

        // 1. Copy embedded.mobileprovision from the main bundle to Documents
        if let embeddedURL = Bundle.main.url(forResource: "embedded", withExtension: "mobileprovision") {
            let destinationURL = documentsURL.appendingPathComponent("embedded.mobileprovision")
            do {
                try fileManager.copyItem(at: embeddedURL, to: destinationURL)
                print("Successfully copied embedded.mobileprovision to Documents.")
            } catch {
                print("Error copying embedded.mobileprovision: \(error)")
            }
        } else {
            print("embedded.mobileprovision not found in the main bundle.")
        }

        // 2. Read "certData" from UserDefaults and save to cert.p12 in Documents
        if let certData = LCUtils.certificateData() {
            let certFileURL = documentsURL.appendingPathComponent("cert.p12")
            do {
                try certData.write(to: certFileURL)
                print("Successfully wrote certData to cert.p12 in Documents.")
            } catch {
                print("Error writing certData to cert.p12: \(error)")
            }
        } else {
            print("certData not found in UserDefaults.")
        }

        // 3. Read "certPassword" from UserDefaults and save to pass.txt in Documents
        if let certPassword = LCSharedUtils.certificatePassword() {
            let passwordFileURL = documentsURL.appendingPathComponent("pass.txt")
            do {
                try certPassword.write(to: passwordFileURL, atomically: true, encoding: .utf8)
                print("Successfully wrote certPassword to pass.txt in Documents.")
            } catch {
                print("Error writing certPassword to pass.txt: \(error)")
            }
        } else {
            print("certPassword not found in UserDefaults.")
        }
    }

    func exportMainBundle() {
        let url = Bundle.main.bundleURL
        let fileManager = FileManager.default
        let documentsURL = fileManager.urls(for: .documentDirectory, in: .userDomainMask).first!
        do {
            let destinationURL = documentsURL.appendingPathComponent(url.lastPathComponent)
            try fileManager.copyItem(at: url, to: destinationURL)
            print("Successfully copied main bundle to Documents.")
        } catch {
            print("Error copying main bundle \(error)")
        }
    }

    func resetSymbolOffsets() {
        LCUtils.appGroupUserDefault.removeObject(forKey: "symbolOffsetCache")
    }

    func presentFLEXOverlay() {
        let manager = (NSClassFromString("FLEXManager") as? NSObject.Type)?.perform(NSSelectorFromString("sharedManager"))
            .takeUnretainedValue() as? NSObject
        manager?.perform(NSSelectorFromString("showExplorer"))
    }

    func importCertificate() async {
        guard let doImport = await certificateImportAlert.open(), doImport else {
            return
        }
        guard let certificateURL = await certificateImportFileAlert.open() else {
            return
        }
        guard let certificatePassword = await certificateImportPasswordAlert.open() else {
            return
        }
        let certificateData : Data
        do {
            certificateData = try Data(contentsOf: certificateURL)
        } catch {
            errorInfo = error.localizedDescription
            errorShow = true
            return
        }

        guard let certTeamId = LCUtils.getCertTeamId(withKeyData: certificateData, password: certificatePassword),
              certTeamId == LCSharedUtils.teamIdentifier() else {
            errorInfo = "lc.settings.invalidCertError".loc
            errorShow = true
            return
        }

        LCUtils.appGroupUserDefault.set(certificateData, forKey: "LCCertificateData")
        LCUtils.appGroupUserDefault.set(certificatePassword, forKey: "LCCertificatePassword")
        LCUtils.appGroupUserDefault.set(NSDate.now, forKey: "LCCertificateUpdateDate")
        certificateDataFound = true

        UserDefaults.standard.set(LCSharedUtils.appGroupID(), forKey: "LCAppGroupID")
    }

    func importCertificateFromSideStore() async {
        if UserDefaults.sideStoreExist() {
            if let ans = await certificateImportFromBuiltInSideStoreAlert.open(), ans {
                let query: [String: Any] = [
                    kSecClass as String: kSecClassGenericPassword,
                    kSecAttrAccount as String: "signingCertificate",
                    kSecReturnData as String: true,
                    kSecMatchLimit as String: kSecMatchLimitOne,
                    kSecAttrService as String: "com.kdt.livecontainer",
                    kSecAttrSynchronizable as String: kSecAttrSynchronizableAny
                ]

                var item: CFTypeRef?
                let status = SecItemCopyMatching(query as CFDictionary, &item)

                guard status == errSecSuccess else {
                    if status == errSecItemNotFound {
                        errorInfo = "lc.settings.importCertFromBuiltinSideStore.certNotFounndErr".loc
                        errorShow = true
                    } else {
                        errorInfo = "Keychain read error: \(status)"
                        errorShow = true
                    }
                    return
                }

                guard let data = item as? Data else {
                    errorInfo = "Failed to decode certificate data"
                    errorShow = true
                    return
                }

                let passwordQuery: [String: Any] = [
                    kSecClass as String: kSecClassGenericPassword,
                    kSecAttrAccount as String: "signingCertificatePassword",
                    kSecReturnData as String: true,
                    kSecMatchLimit as String: kSecMatchLimitOne,
                    kSecAttrService as String: "com.kdt.livecontainer",
                    kSecAttrSynchronizable as String: kSecAttrSynchronizableAny
                ]

                var passwordItem: CFTypeRef?
                let passwordStatus = SecItemCopyMatching(passwordQuery as CFDictionary, &passwordItem)
                var password = ""
                if passwordStatus == errSecSuccess,
                   let passwordData = passwordItem as? Data,
                   let pwd = String(data: passwordData, encoding: .utf8) {
                    password = pwd
                }

                onSideStoreCertificateCallback(certificateData: data, password: password)

                return
            }
        }

        let storeScheme : String
        if store == .AltStore {
            storeScheme = "altstore-classic"
        } else {
            storeScheme = "sidestore"
        }

        guard let url = URL(string: "\(storeScheme.lowercased())://certificate?callback_template=livecontainer%3A%2F%2Fcertificate%3Fcert%3D%24%28BASE64_CERT%29%26password%3D%24%28PASSWORD%29") else {
            errorInfo = "Failed to initialize certificate import URL."
            errorShow = true
            return
        }
        await UIApplication.shared.open(url)
    }
    func onSideStoreCertificateCallback(certificateData: Data, password: String) {
        LCUtils.appGroupUserDefault.set(certificateData, forKey: "LCCertificateData")
        LCUtils.appGroupUserDefault.set(password, forKey: "LCCertificatePassword")
        LCUtils.appGroupUserDefault.set(NSDate.now, forKey: "LCCertificateUpdateDate")
        certificateDataFound = true
    }

    func removeCertificate() async {
        guard let doRemove = await certificateRemoveAlert.open(), doRemove else {
            return
        }

        LCUtils.appGroupUserDefault.set(nil, forKey: "LCCertificateData")
        LCUtils.appGroupUserDefault.set(nil, forKey: "LCCertificatePassword")
        LCUtils.appGroupUserDefault.set(nil, forKey: "LCCertificateUpdateDate")
        certificateDataFound = false

        UserDefaults.standard.set(nil, forKey: "LCAppGroupID")
    }

    func nukeSideStore() async {
        guard let doRemove = await certificateRemoveAlert.open(), doRemove else {
            return
        }
        do {
            let fm = FileManager.default
            let sidestoreAppGroupURL = LCPath.lcGroupDocPath.deletingLastPathComponent()
            try fm.removeItem(at: sidestoreAppGroupURL.appendingPathComponent("Database"))
            try fm.removeItem(at: sidestoreAppGroupURL.appendingPathComponent("Apps"))
        } catch {
            print("wtf \(error)")
        }
    }

    func exportDyld() {
        let url = URL(fileURLWithPath: "/usr/lib/dyld")
        let fileManager = FileManager.default
        let documentsURL = fileManager.urls(for: .documentDirectory, in: .userDomainMask).first!
        do {
            let destinationURL = documentsURL.appendingPathComponent(url.lastPathComponent)
            try fileManager.copyItem(at: url, to: destinationURL)
            print("Successfully copied dyld to Documents.")
        } catch {
            print("Error copying dyld \(error)")
        }
    }

    func handleURL(url: URL) {
        if url.host == "certificate" {
            if let components = URLComponents(url: url, resolvingAgainstBaseURL: false) {
                let queryItems = components.queryItems?.reduce(into: [String: String]()) { $0[$1.name.lowercased()] = $1.value } ?? [:]
                guard let encodedCert = queryItems["cert"]?.removingPercentEncoding,
                      let password = queryItems["password"],
                      let certData = Data(base64Encoded: encodedCert)
                else { return }

                onSideStoreCertificateCallback(certificateData: certData, password: password)

            }
        }
    }
}
