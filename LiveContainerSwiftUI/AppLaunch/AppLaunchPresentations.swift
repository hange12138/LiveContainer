//
//  AppLaunchPresentations.swift
//  LiveContainerSwiftUI
//

import SwiftUI

/// Shows what AppLaunchCoordinator's flows ask for, wherever they start:
/// errors, which app an install replaces, whether to update or replace an
/// installed app, whether to stop the multitasking apps, the JIT wait,
/// download progress and the built-in browser. The root view applies it once,
/// through `appLaunchPresentations(_:)`.
///
/// Each presentation is its own modifier: chaining all six alerts/sheets in
/// one expression made the type checker fail to produce a diagnostic
/// (build #59), so the chain is split with explicit types throughout.
struct AppLaunchPresentations: ViewModifier {
    let coordinator: AppLaunchCoordinator

    func body(content: Content) -> some View {
        content
            .downloadCapsule(helper: coordinator.downloadHelper, sharedModel: coordinator.sharedModel)
            .modifier(AppLaunchErrorAlert(coordinator: coordinator))
            .modifier(AppLaunchInstallReplaceAlert(coordinator: coordinator))
            .modifier(AppLaunchUpdateAlert(coordinator: coordinator))
            .modifier(AppLaunchRunWhenMultitaskAlert(coordinator: coordinator))
            .modifier(AppLaunchJITSheet(coordinator: coordinator))
            .modifier(AppLaunchWebPageCover(coordinator: coordinator))
    }
}

private struct AppLaunchErrorAlert: ViewModifier {
    let coordinator: AppLaunchCoordinator

    func body(content: Content) -> some View {
        @Bindable var coordinator: AppLaunchCoordinator = coordinator
        let isPresented: Binding<Bool> = Binding<Bool>.isPresented(for: $coordinator.errorMessage)
        let message: String? = coordinator.errorMessage
        content.alert(
            "lc.common.error".loc,
            isPresented: isPresented,
            presenting: message
        ) { (message: String) in
            Button("lc.common.ok".loc) { }
            Button("lc.common.copy".loc) {
                UIPasteboard.general.string = message
            }
        } message: { (message: String) in
            Text(message)
        }
    }
}

private struct AppLaunchInstallReplaceAlert: ViewModifier {
    let coordinator: AppLaunchCoordinator

    func body(content: Content) -> some View {
        @Bindable var prompt: AppLaunchPrompt<AppReplaceOption> = coordinator.installReplacePrompt
        let options: [AppReplaceOption] = coordinator.installOptions
        let hasInstallAsNew: Bool = options.contains(where: { (option: AppReplaceOption) -> Bool in !option.isReplace })
        let tip: String = hasInstallAsNew ? "lc.appList.installReplaceTip".loc : "zc.update.pickCopyTip".loc
        content.alert("lc.appList.installation".loc, isPresented: $prompt.isPresented) {
            ForEach(options) { (option: AppReplaceOption) in
                let title: String = option.isReplace ? option.nameOfFolderToInstall : "lc.appList.installAsNew".loc
                let role: ButtonRole? = option.isReplace ? .destructive : nil
                Button(title, role: role) {
                    prompt.answer(option)
                }
            }
            Button("lc.appList.abortInstallation".loc, role: .cancel) {
                prompt.answer(nil)
            }
        } message: {
            // An update from Zeus offers only the copies it can replace.
            Text(tip)
        }
    }
}

private struct AppLaunchUpdateAlert: ViewModifier {
    let coordinator: AppLaunchCoordinator

    func body(content: Content) -> some View {
        @Bindable var prompt: AppLaunchPrompt<Bool> = coordinator.updatePrompt
        let confirmation: AppUpdateConfirmation? = coordinator.updateConfirmation
        let title: String = confirmation?.title ?? ""
        content.alert(title, isPresented: $prompt.isPresented, presenting: confirmation) { (confirmation: AppUpdateConfirmation) in
            let role: ButtonRole? = confirmation.isDestructive ? .destructive : nil
            Button(confirmation.confirmTitle, role: role) {
                prompt.answer(true)
            }
            Button("lc.common.cancel".loc, role: .cancel) {
                prompt.answer(false)
            }
        } message: { (confirmation: AppUpdateConfirmation) in
            Text(confirmation.message)
        }
    }
}

private struct AppLaunchRunWhenMultitaskAlert: ViewModifier {
    let coordinator: AppLaunchCoordinator

    func body(content: Content) -> some View {
        @Bindable var prompt: AppLaunchPrompt<Bool> = coordinator.runWhenMultitaskPrompt
        content.alert("lc.webView.runApp".loc, isPresented: $prompt.isPresented) {
            Button("lc.common.continue".loc, role: .destructive) {
                prompt.answer(true)
            }
            Button("lc.common.cancel".loc, role: .cancel) {
                prompt.answer(false)
            }
        } message: {
            Text("lc.appBanner.confirmRunWhenMultitasking".loc)
        }
    }
}

private struct AppLaunchJITSheet: ViewModifier {
    let coordinator: AppLaunchCoordinator

    func body(content: Content) -> some View {
        @Bindable var prompt: AppLaunchPrompt<Bool> = coordinator.jitPrompt
        let log: String = coordinator.jitLog
        content.sheet(isPresented: $prompt.isPresented, onDismiss: { prompt.answer(false) }) {
            JITWaitView(log: log, prompt: prompt)
        }
    }
}

private struct AppLaunchWebPageCover: ViewModifier {
    let coordinator: AppLaunchCoordinator

    func body(content: Content) -> some View {
        @Bindable var coordinator: AppLaunchCoordinator = coordinator
        let webPageURL: URL? = coordinator.webPageURL
        content.fullScreenCover(isPresented: $coordinator.isShowingWebPage, onDismiss: {
            // The page covered the Home Screen full screen, which took it
            // off the window until now.
            if #available(iOS 16.0, *), MultitaskDockManager.hasWindows {
                MultitaskDockManager.shared.keepWindowsAboveHomeScreen()
            }
        }) {
            if let webPageURL: URL = webPageURL {
                LCWebView(url: .constant(webPageURL), isPresent: $coordinator.isShowingWebPage) { (address: String) in
                    await coordinator.installFromPlist(urlStr: address)
                }
            }
        }
    }
}

extension View {
    /// Shows what the coordinator's install and launch flows ask for. Apply it
    /// once, to the root view of the main window.
    func appLaunchPresentations(_ coordinator: AppLaunchCoordinator) -> some View {
        modifier(AppLaunchPresentations(coordinator: coordinator))
    }
}
