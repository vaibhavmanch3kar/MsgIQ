import SwiftUI
import SwiftData
import CoreSpotlight
import MsgIQCore

@main
struct MsgIQApp: App {
    @StateObject private var model = AppModel.shared

    var body: some Scene {
        WindowGroup {
            RootView()
                .environmentObject(model)
                .environmentObject(model.settings)
                .modelContainer(model.container)
        }
    }
}

private struct TextScale: ViewModifier {
    let size: DynamicTypeSize?
    func body(content: Content) -> some View {
        if let size { content.dynamicTypeSize(size) } else { content }
    }
}

struct RootView: View {
    @EnvironmentObject private var model: AppModel
    @EnvironmentObject private var settings: AppSettings
    @Environment(\.scenePhase) private var phase

    var body: some View {
        ZStack {
            Group {
                if settings.onboardingDone { MainTabs() } else { OnboardingView() }
            }
            if let toast = model.toast {
                VStack {
                    Spacer()
                    ToastView(text: toast)
                }
            }
            // Hides message text in the app switcher.
            if phase != .active && !model.isUITest { PrivacyCover() }
        }
        .tint(Theme.accent)
        .preferredColorScheme(settings.theme.scheme)
        .modifier(TextScale(size: settings.textScale))
        .environment(\.locale, Strings.locale)
        .id(settings.language)
        .animation(.snappy, value: model.toast)
        .sheet(item: $model.compose) { seed in
            ComposeView(seed: seed)
        }
        .onChange(of: phase) { _, now in
            guard now == .active else { return }
            model.refreshMode()
            Task {
                await model.runHousekeeping()
                await model.refreshDerived()
            }
        }
        .onContinueUserActivity(CSSearchableItemActionType) { _ in model.tab = .reminders }
        .onOpenURL { url in
            // iOS sends "im:NUMBER" or "sms:NUMBER" to the default messaging
            // app. Open a new message to that number; nothing is sent until
            // the user presses Send.
            if let scheme = url.scheme?.lowercased(), scheme == "im" || scheme == "sms" {
                var target = url.absoluteString
                if let colon = target.firstIndex(of: ":") { target = String(target[target.index(after: colon)...]) }
                if let query = target.firstIndex(of: "?") { target = String(target[..<query]) }
                target = target.trimmingCharacters(in: CharacterSet(charactersIn: "/"))
                model.tab = .messages
                model.compose = ComposeSeed(recipients: target.removingPercentEncoding ?? target)
                return
            }
            switch url.host {
            case "reminders": model.tab = .reminders
            case "finance": model.tab = .finance
            case "protection": model.tab = .protection
            default: model.tab = .messages
            }
        }
    }
}

struct PrivacyCover: View {
    var body: some View {
        ZStack {
            Rectangle().fill(.background).ignoresSafeArea()
            VStack(spacing: 14) {
                BrandMark(size: 84)
                Text("MsgIQ").font(.title2.weight(.bold))
            }
        }
    }
}

struct MainTabs: View {
    @EnvironmentObject private var model: AppModel
    @Query(filter: #Predicate<ThreadRecord> { $0.unread > 0 && $0.isArchived == false && $0.isBlocked == false && $0.isPrivate == false })
    private var unreadThreads: [ThreadRecord]

    var body: some View {
        TabView(selection: $model.tab) {
            Tab(L("Messages"), systemImage: "bubble.left.and.bubble.right.fill", value: AppTab.messages) {
                MessagesHome()
            }
            .badge(unreadThreads.count)
            Tab(L("Reminders"), systemImage: "bell.badge.fill", value: AppTab.reminders) {
                RemindersHome()
            }
            Tab(L("Finance"), systemImage: "chart.pie.fill", value: AppTab.finance) {
                FinanceHome()
            }
            Tab(L("Protection"), systemImage: "checkmark.shield.fill", value: AppTab.protection) {
                ProtectionHome()
            }
            Tab(L("Settings"), systemImage: "gearshape.fill", value: AppTab.settings) {
                SettingsHome()
            }
        }
    }
}
