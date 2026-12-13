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
    // Desktop drag diagnostics (temporary, for
    // screenshot debugging of folder drags and edit
    // layout): off by default, zero effect while off.
    @AppStorage("LCHomeDragDiagnostics") var homeDragDiagnostics = false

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
                                Label("lc.tabView.sources".loc, systemImage: "books.vertical")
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
                            Label("lc.tabView.tweaks".loc, systemImage: "wrench.and.screwdriver")
                        }
                        if UserDefaults.sideStoreExist() {
                            Button {
                                LCUtils.openSideStore()
                            } label: {
                                Label("SideStore", systemImage: "bag")
                            }
                        }
                        Button {
                            showHelp = true
                        } label: {
                            Label("Help", systemImage: "questionmark.circle")
                        }
                    }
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
                            Text("lc.settings.jitlessDiagnose".loc)
                        }

                    } header: {
                        Text("lc.settings.jitLess".loc)
                    } footer: {
                        Text("lc.settings.jitLessDesc".loc)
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
                                Text("lc.settings.multiLC".loc)
                            } else if sharedModel.multiLCStatus == 2 {
                                Text("lc.settings.multiLCIsSecond".loc)
                            }
                        }
                        .disabled(sharedModel.multiLCStatus == 2)

                        if sharedModel.multiLCStatus == 2 {
                            NavigationLink {
                                LCJITLessDiagnoseView()
                            } label: {
                                Text("lc.settings.jitlessDiagnose".loc)
                            }
                        }
                    }

                    if #available(iOS 16.1, *) {
                        NavigationLink {
                            LCMultitaskSettingView()
                        } label: {
                            Text("lc.appBanner.multitask".loc)
                        }
                    }

                    NavigationLink {
                        LCKeepAliveSettingsView()
                    } label: {
                        Text("lc.keepAlive.entry".loc)
                    }
                } header: {
                    Text("lc.settings.backgroundMultitask".loc)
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
                            Text("外观")
                            Spacer()
                            Text((LCAppearanceMode(rawValue: appearanceModeRawValue) ?? .automatic).displayName)
                                .foregroundStyle(.secondary)
                        }
                    }
                    Toggle(isOn: $homeDragDiagnostics) {
                        Text("桌面拖拽诊断")
                    }
                } header: {
                    Text("lc.settings.interface".loc)
                } footer: {
                    Text("开启后桌面顶部显示拖拽坐标与文件夹判定状态，用于截图排查；默认关闭。")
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

                Section {
                    if sharedModel.multiLCStatus != 2 {
                        NavigationLink {
                            LCStorageManagementView()
                        } label: {
                            Text("lc.settings.storageManagement".loc)
                        }
                    }
                    NavigationLink {
                        LCDataManagementView()
                    } label: {
                        Text("lc.settings.dataManagement".loc)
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
        // Drag-down close, as in zContainer (see
        // LCSettingsDragClose below): only inside
        // the morph, where lcSettingsClose exists.
        .background(LCSettingsDragClose(close: lcSettingsClose))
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

// MARK: - Drag-down close (zContainer zoom return)

// zContainer has no custom Settings drag code: on
// iOS 18+ Settings is a fullScreenCover with the
// system navigationTransition(.zoom) out of its
// icon (HomeScreenPresentation / HomeZoomSource in
// the old zc source), and dragging the open screen
// down is the system's interactive zoom dismissal
// — the panel follows the finger in both axes,
// scales down uniformly (content never stretches),
// its corners round continuously, and letting go
// past the system's threshold or with a flick
// shrinks it into the icon while letting go short
// springs it back. The thresholds and spring are
// the system's; zc's source carries no numbers for
// them. iOS 17 opens Settings as a sheet there,
// whose own drag-down does the same job.
//
// Here the morph is hand-drawn (the system zoom
// scales the whole presenting screen, wallpaper
// included), so the drag is hand-drawn too, on the
// same terms as the morph host's left-edge swipe:
// a UIKit pan moves the host view by transform
// alone, publishing nothing to SwiftUI per frame —
// per-frame publishes re-rendered the whole
// Settings list and stuttered. The numbers below
// are the edge swipe's, which already approximate
// the zoom return's feel: shrink 0.38 of travel
// over the screen width, corner radius travel/3
// capped at 28, flick past 36pt at 650pt/s, spring
// back 0.34s at damping 0.86. The release
// threshold is 120pt of downward travel (the edge
// swipe's is 110pt sideways; a downward pull has
// more room and the list's own overscroll eats the
// first points, so it sits a little further).
//
// The recognizer lives on the morph host's view,
// found by climbing from a probe in Settings'
// background to the presented controller's view.
// That is the one view whose transform moves the
// panel and nothing else — the desktop and
// wallpaper behind the clear host are untouched,
// exactly as in the morph's own shrink. It only
// attaches when the morph's close is handed down
// (lcSettingsClose); anywhere else Settings keeps
// whatever dismissal its presentation gives it.
//
// Letting go past the threshold calls the same
// lcSettingsClose the X button calls, so the panel
// shrinks into its icon on the morph's one close
// spring (response 0.40, damping 0.72). The drag's
// transform decays to identity over the same span
// (0.58s, damping 0.72 — the morph's own finish
// delay), so the panel glides from under the
// finger into the icon with no snap back to full
// screen first. The host's corner mask is left in
// place while that runs: the morph's own mask is
// square at full screen and rounds as it shrinks,
// and the intersection of the two masks is what
// keeps the four corners continuous through the
// handover instead of flashing square. It is
// cleared once the shrink has landed, in case the
// same host is reopened mid-close.
//
// Only Settings' root page drags closed. On a
// pushed page (Sources, Modules, …) the recognizer
// refuses and the left-edge swipe stays the
// navigation pop back to the root, as in zc, where
// the edge is only ever the pop. The root page's
// left-edge swipe back to the desktop predates
// this and stays: zc's root has no such swipe (its
// zoom return is the downward drag), but removing
// it is the morph host's call, not this file's.
// Within the root page the drag starts from the
// navigation bar at any scroll position, or from
// the list itself while it sits at its top; a
// downward drag mid-list scrolls the list, as the
// system zoom and sheet dismissals behave. Once
// the drag begins the list is frozen so it does
// not rubber-band underneath the moving panel.
private struct LCSettingsDragClose: UIViewRepresentable {
    /// The morph's close, or nil outside the morph,
    /// where no drag is installed at all.
    let close: (() -> Void)?

    func makeCoordinator() -> Coordinator {
        Coordinator()
    }

    func makeUIView(context: Context) -> ProbeView {
        let probe = ProbeView()
        probe.coordinator = context.coordinator
        context.coordinator.close = close
        return probe
    }

    func updateUIView(_ probe: ProbeView, context: Context) {
        context.coordinator.close = close
        probe.coordinator = context.coordinator
        probe.attachIfNeeded()
    }

    static func dismantleUIView(_ probe: ProbeView, coordinator: Coordinator) {
        coordinator.detach()
    }

    /// An inert marker in Settings' background: it
    /// takes no touches, it only reports where in
    /// the window Settings currently stands, which
    /// is how the coordinator finds the morph host
    /// and tells a settled panel from one still
    /// growing out of (or shrinking into) its icon.
    final class ProbeView: UIView {
        weak var coordinator: Coordinator?

        override init(frame: CGRect) {
            super.init(frame: frame)
            isUserInteractionEnabled = false
            backgroundColor = .clear
        }

        required init?(coder: NSCoder) {
            super.init(coder: coder)
            isUserInteractionEnabled = false
            backgroundColor = .clear
        }

        override func didMoveToWindow() {
            super.didMoveToWindow()
            attachIfNeeded()
        }

        func attachIfNeeded() {
            guard window != nil else { return }
            coordinator?.attach(from: self)
        }
    }

    final class Coordinator: NSObject, UIGestureRecognizerDelegate {
        var close: (() -> Void)?

        private weak var probe: ProbeView?
        private weak var hostView: UIView?
        private var pan: UIPanGestureRecognizer?
        /// The list frozen under the drag, restored
        /// when the finger lifts.
        private weak var frozenScrollView: UIScrollView?
        private var isDragging = false
        /// A spring-back or close decay is running;
        /// the panel is not re-grabbed mid-flight.
        private var isSettling = false
        private var clearMaskWorkItem: DispatchWorkItem?

        // MARK: Attaching to the morph host

        func attach(from probe: ProbeView) {
            self.probe = probe
            guard close != nil, pan == nil,
                  let window = probe.window else { return }
            // Climb to the highest view under the
            // window: in the morph that is the host
            // controller's clear full-screen view,
            // holding Settings and nothing else.
            var root: UIView = probe
            while let superview = root.superview,
                  !(superview is UIWindow) {
                root = superview
            }
            // Refuse anything that is not a presented
            // full-screen host: transforming a view
            // that also holds the desktop would drag
            // the wallpaper with the panel.
            guard root !== probe,
                  root.bounds.width >= window.bounds.width - 1,
                  root.bounds.height >= window.bounds.height - 1,
                  let host = Self.viewController(of: root),
                  host.presentingViewController != nil else { return }
            let pan = UIPanGestureRecognizer(
                target: self, action: #selector(handlePan(_:)))
            pan.delegate = self
            // One finger, like the system dismissal;
            // a second finger is a scroll or a zoom
            // somewhere else, never this.
            pan.maximumNumberOfTouches = 1
            root.addGestureRecognizer(pan)
            self.pan = pan
            hostView = root
        }

        func detach() {
            if let pan {
                hostView?.removeGestureRecognizer(pan)
            }
            pan = nil
            clearMaskWorkItem?.cancel()
            clearMaskWorkItem = nil
            restoreScrollView()
            if let hostView {
                hostView.transform = .identity
                hostView.layer.cornerRadius = 0
                hostView.layer.masksToBounds = false
            }
            hostView = nil
            probe = nil
        }

        private static func viewController(of view: UIView) -> UIViewController? {
            var responder: UIResponder? = view
            while let current = responder {
                if let controller = current as? UIViewController {
                    return controller
                }
                responder = current.next
            }
            return nil
        }

        // MARK: Whether the drag may begin

        func gestureRecognizerShouldBegin(
            _ gestureRecognizer: UIGestureRecognizer) -> Bool {
            guard close != nil, !isDragging, !isSettling,
                  let hostView, let window = hostView.window,
                  let pan = gestureRecognizer as? UIPanGestureRecognizer
            else { return false }
            // The panel must be settled full-screen:
            // mid-growth or mid-shrink the probe's
            // window frame is smaller than the window,
            // and grabbing it then would fight the
            // morph's own spring.
            if let probe {
                let frame = probe.convert(probe.bounds, to: window)
                guard frame.width >= window.bounds.width - 1 else {
                    return false
                }
            }
            // Something presented over Settings (the
            // help sheet, a file importer, an alert)
            // owns the screen.
            guard !hasPresentedViewController else { return false }
            // A pushed page keeps every gesture for
            // itself: the left-edge pop back to the
            // root, and its own scrolling. Only the
            // root page drags closed.
            if let navigation = settingsNavigationController(),
               navigation.viewControllers.count > 1 {
                return false
            }
            // Downward, predominantly: a sideways or
            // upward start is a scroll, a toggle, a
            // slider or the edge swipe, never this.
            // Once begun, the panel follows the finger
            // in every direction (see handlePan).
            let translation = pan.translation(in: window)
            let velocity = pan.velocity(in: window)
            let downward = (translation.y > 8
                            && translation.y >= abs(translation.x) * 0.6)
                || (velocity.y > 120 && velocity.y > abs(velocity.x))
            guard downward else { return false }
            // From the navigation bar the drag always
            // starts; from the list only at its top,
            // so a downward pull mid-list scrolls.
            // Editing text keeps the drag too: the
            // keyboard owns the bottom of the screen
            // and the field owns the touch.
            let location = pan.location(in: hostView)
            if location.y <= hostView.safeAreaInsets.top + 52 {
                return true
            }
            guard !isEditingText else { return false }
            if let scrollView = scrollView(at: location) {
                let top = -scrollView.adjustedContentInset.top
                return scrollView.contentOffset.y <= top + 1
            }
            return true
        }

        /// The list's own pan runs alongside ours
        /// until ours begins and freezes it; every
        /// other recognizer (the edge swipe, the
        /// navigation pop) excludes ours by the
        /// direction gate above.
        func gestureRecognizer(
            _ gestureRecognizer: UIGestureRecognizer,
            shouldRecognizeSimultaneouslyWith other: UIGestureRecognizer)
            -> Bool {
            other.view is UIScrollView
        }

        // MARK: The drag itself

        @objc private func handlePan(_ recognizer: UIPanGestureRecognizer) {
            guard let hostView, let window = hostView.window else { return }
            // Window coordinates, not the host's: once
            // the shrink transform scales the host, its
            // own coordinates divide the travel by the
            // scale and the release threshold would
            // trigger early.
            let translation = recognizer.translation(in: window)
            switch recognizer.state {
            case .began:
                isDragging = true
                clearMaskWorkItem?.cancel()
                clearMaskWorkItem = nil
                freezeScrollView(at: recognizer.location(in: hostView))
                applyDragTransform(translation)
            case .changed:
                applyDragTransform(translation)
            case .ended:
                let velocity = recognizer.velocity(in: window)
                finishDrag(translation: translation, velocity: velocity)
            case .cancelled, .failed:
                // The system took the gesture away (a
                // call, a sheet): spring back rather
                // than stick pulled down.
                if isDragging {
                    springBack()
                }
            default:
                break
            }
        }

        /// The panel follows the finger and shrinks
        /// as it is pulled down — uniformly, so the
        /// content scales and never stretches — with
        /// its corners rounding as it lifts off the
        /// desktop. Sideways travel follows too and
        /// shrinks a little; upward travel is
        /// rubber-banded, as the panel has nowhere
        /// to go above its own top edge. The centre
        /// follows at 0.8 of the finger vertically:
        /// with the shrink's own contribution the
        /// point under the finger tracks about 1:1
        /// in the upper half, where drags start.
        private func applyDragTransform(_ translation: CGPoint) {
            guard let hostView else { return }
            let width = hostView.bounds.width
            guard width > 0 else { return }
            let down = max(translation.y, 0)
            let shrinkDriver = down + 0.35 * abs(translation.x)
            let scale = max(1 - 0.38 * min(shrinkDriver / width, 1), 0.62)
            let shiftX = translation.x * 0.85
            let shiftY = translation.y >= 0
                ? translation.y * 0.8
                : translation.y * 0.35
            hostView.transform = CGAffineTransform(
                a: scale, b: 0, c: 0, d: scale, tx: shiftX, ty: shiftY)
            // The morph's drag radius (travel/3,
            // capped at 28), divided by the scale so
            // the visible radius is the radius meant.
            let radius = min(shrinkDriver / 3, 28)
            hostView.layer.cornerRadius = radius / scale
            hostView.layer.cornerCurve = .continuous
            hostView.layer.masksToBounds = translation != .zero
        }

        /// Let go: past 120pt down, or flicked down
        /// (the edge swipe's flick, turned), the drag
        /// has earned the close and the panel shrinks
        /// into its icon from where the finger left
        /// it, through the same close the X button
        /// calls. Short of that it springs back.
        private func finishDrag(translation: CGPoint, velocity: CGPoint) {
            guard let hostView else { return }
            isDragging = false
            restoreScrollView()
            let threshold = min(120, hostView.bounds.height * 0.15)
            let flicked = translation.y > 36 && velocity.y > 650
            if translation.y > threshold || flicked {
                isSettling = true
                close?()
                // Decay the drag's transform on the
                // morph close spring's own span while
                // the morph shrinks the panel into its
                // icon, so the two motions compose into
                // one glide home. The corner mask stays
                // for the handover (see the note at the
                // top) and is cleared after the shrink
                // lands, in case this host is reopened.
                UIView.animate(withDuration: 0.58, delay: 0,
                               usingSpringWithDamping: 0.72,
                               initialSpringVelocity: 0,
                               options: [.beginFromCurrentState],
                               animations: {
                                   hostView.transform = .identity
                               }, completion: { [weak self] _ in
                                   self?.isSettling = false
                               })
                let work = DispatchWorkItem { [weak self] in
                    guard let self, !self.isDragging else { return }
                    self.hostView?.layer.cornerRadius = 0
                    self.hostView?.layer.masksToBounds = false
                }
                clearMaskWorkItem = work
                DispatchQueue.main.asyncAfter(
                    deadline: .now() + 0.65, execute: work)
            } else {
                springBack()
            }
        }

        /// Let go short of the threshold: the panel
        /// springs back to full screen, corners
        /// flattening as it lands — the edge swipe's
        /// spring-back, unchanged.
        private func springBack() {
            guard let hostView else { return }
            isDragging = false
            clearMaskWorkItem?.cancel()
            clearMaskWorkItem = nil
            restoreScrollView()
            isSettling = true
            UIView.animate(withDuration: 0.34, delay: 0,
                           usingSpringWithDamping: 0.86,
                           initialSpringVelocity: 0,
                           options: [.beginFromCurrentState,
                                     .allowUserInteraction],
                           animations: {
                               hostView.transform = .identity
                               hostView.layer.cornerRadius = 0
                           }, completion: { [weak self] _ in
                               // The mask comes off only
                               // once the panel has landed:
                               // masksToBounds is not
                               // animatable, and clearing it
                               // in the animation block would
                               // square the corners for the
                               // whole spring back.
                               if let self, !self.isDragging {
                                   hostView.layer.masksToBounds = false
                               }
                               self?.isSettling = false
                           })
        }

        // MARK: The list under the drag

        /// Freezes the list the drag started on, so
        /// it does not rubber-band or keep scrolling
        /// under the moving panel. Its offset is
        /// already at the top (the begin gate saw to
        /// that, navigation-bar drags aside, where
        /// freezing simply holds the list still).
        private func freezeScrollView(at location: CGPoint) {
            guard let scrollView = scrollView(at: location) else { return }
            frozenScrollView = scrollView
            scrollView.panGestureRecognizer.isEnabled = false
            scrollView.isScrollEnabled = false
        }

        private func restoreScrollView() {
            guard let scrollView = frozenScrollView else { return }
            scrollView.isScrollEnabled = true
            scrollView.panGestureRecognizer.isEnabled = true
            frozenScrollView = nil
        }

        /// The scroll view under a point in the host,
        /// if the touch lands in one: Settings' list,
        /// or a pushed page's (which never reaches
        /// here — the begin gate refuses those).
        private func scrollView(at location: CGPoint) -> UIScrollView? {
            guard let hostView,
                  let hit = hostView.hitTest(location, with: nil)
            else { return nil }
            var view: UIView? = hit
            while let current = view, current !== hostView {
                if let scrollView = current as? UIScrollView {
                    return scrollView
                }
                view = current.superview
            }
            return nil
        }

        private var isEditingText: Bool {
            guard let hostView else { return false }
            var queue = [hostView]
            while !queue.isEmpty {
                let view = queue.removeFirst()
                if view.isFirstResponder,
                   view is UITextField || view is UITextView {
                    return true
                }
                queue.append(contentsOf: view.subviews)
            }
            return false
        }

        // MARK: Settings' own controllers

        /// Settings' navigation controller, found
        /// under the host. If it cannot be found the
        /// drag is allowed as if on the root page —
        /// the close button and the pop gesture are
        /// unaffected either way, but a pushed page
        /// would then drag all the way closed.
        private func settingsNavigationController() -> UINavigationController? {
            guard let hostView,
                  let host = Self.viewController(of: hostView)
            else { return nil }
            var queue = host.children
            while !queue.isEmpty {
                let controller = queue.removeFirst()
                if let navigation = controller as? UINavigationController {
                    return navigation
                }
                queue.append(contentsOf: controller.children)
            }
            return nil
        }

        /// Whether anything is presented over Settings,
        /// by the host or by a child of it (a sheet
        /// SwiftUI presents from inside the settings
        /// content reports on the child, not the
        /// host).
        private var hasPresentedViewController: Bool {
            guard let hostView,
                  let host = Self.viewController(of: hostView)
            else { return false }
            var queue: [UIViewController] = [host]
            while !queue.isEmpty {
                let controller = queue.removeFirst()
                if controller.presentedViewController != nil {
                    return true
                }
                queue.append(contentsOf: controller.children)
            }
            return false
        }
    }
}
