//
//  RootTabView.swift
//  AppShellKit
//
//  Created by alex on 18/11/2026.
//

import SwiftUI

/// The app's root container: the system tab bar where every tab has its own stack.
///
/// What the container guarantees (the same in every app):
/// - every tab has its own `NavigationStack` and its own `StackRouter`;
/// - a tab's stack is preserved when switching tabs;
/// - with a single tab and no `action`, no tab bar is shown — just that tab's stack;
/// - every screen's environment contains its tab's `StackRouter` and the shared `AppRouter`;
/// - modals from `AppRouter.present(_:)` appear above the tab bar, with their own stack;
/// - URL schemes and universal links are routed to `AppRouter.open(_:)`.
///
/// What the app decides: the list of tabs, the colors and the deep link
/// handlers. All of it is injected from outside (DI); the container knows no
/// concrete tab.
///
/// Colors are configured independently:
/// - `accentColor` — the app-wide accent, inherited by every screen;
/// - `tabBarSelectedColor` — the selected tab color, tab bar only.
///   When not set, the tab bar uses `accentColor` too.
///
/// The tab bar is the system one: Liquid Glass, VoiceOver, Dynamic Type and
/// the layout on every device, iPhone Duo included, come from Apple.
/// There is deliberately no unselected color: the Liquid Glass tab bar
/// (verified on iOS 27.2) ignores every public API for it.
///
/// ```swift
/// RootTabView(
///     tabs: [HomeTab(), ProfileTab()],
///     accentColor: .blue,              // screens
///     tabBarSelectedColor: .orange     // tab bar only
/// )
/// ```
public struct RootTabView: View {
    /// Tabs in display order.
    let tabs: [any TabDescriptor]

    /// The app accent color for the content of every tab.
    let accentColor: Color

    /// The selected tab color. `nil` means `accentColor`.
    let tabBarSelectedColor: Color?

    /// The button set apart in the tab bar. `nil` means there is none.
    let action: TabBarAction?

    /// Told about every link that arrives through `onOpenURL`.
    let onDeepLink: ((URL, DeepLinkResult) -> Void)?

    /// App-wide navigation. Created once for the container's lifetime.
    @State private var router: AppRouter

    /// Answers taps on the action on iOS 26. Lives as long as the container: the tab bar
    /// controller holds it weakly and must not lose it when `action` becomes `nil`.
    @State private var actionDelegate = TabBarActionDelegate()

    /// - Parameters:
    ///   - tabs: Tabs in display order. Must not be empty; `id`s must be unique.
    ///   - accentColor: The app accent. Defaults to the app's accent color
    ///     (`AccentColor` in the asset catalog, if the app has one).
    ///   - tabBarSelectedColor: The selected tab color, tab bar only. Defaults to `accentColor`.
    ///   - action: A button set apart in the tab bar, such as "+". Defaults to none.
    ///   - deepLinks: Deep link handlers, asked in order. Defaults to none.
    ///   - onDeepLink: Called with every URL scheme or universal link and what
    ///     happened to it, so the app can report unknown or invalid links (to
    ///     analytics, or by telling the user). Defaults to none.
    public init(
        tabs: [any TabDescriptor],
        accentColor: Color = .accentColor,
        tabBarSelectedColor: Color? = nil,
        action: TabBarAction? = nil,
        deepLinks: [any DeepLinkHandler] = [],
        onDeepLink: ((URL, DeepLinkResult) -> Void)? = nil
    ) {
        precondition(!tabs.isEmpty, "RootTabView needs at least one tab")
        precondition(
            !tabs.contains { $0.id == TabBarAction.itemID },
            "The tab id '\(TabBarAction.itemID)' is reserved"
        )
        self.tabs = tabs
        self.accentColor = accentColor
        self.tabBarSelectedColor = tabBarSelectedColor
        self.action = action
        self.onDeepLink = onDeepLink
        _router = State(initialValue: AppRouter(tabIDs: tabs.map(\.id), deepLinkHandlers: deepLinks))
    }

    public var body: some View {
        Group {
            if let single = tabs.first, tabs.count == 1, action == nil {
                // A tab bar with one item switches nothing, so it is not shown.
                stackContent(for: single)
            } else {
                tabBar
            }
        }
        // Modals hang above the tab bar, so they never conflict with tab stacks.
        .sheet(item: modalBinding(for: .sheet), content: modalContent)
        .fullScreenCover(item: modalBinding(for: .fullScreen), content: modalContent)
        // URL schemes and universal links. Other sources call `AppRouter.open(_:)`.
        .onOpenURL { url in
            let result = router.open(url)
            onDeepLink?(url, result)
        }
        .environment(router)
    }

    /// The system tab bar with one stack per tab, plus the action if there is one.
    private var tabBar: some View {
        TabView(selection: tabBarSelection) {
            ForEach(tabs, id: \.id) { tab in
                Tab(value: tab.id) {
                    stackContent(for: tab)
                        .background { actionInterceptor }
                } label: {
                    Label {
                        Text(tab.title)
                    } icon: {
                        tab.icon.systemImage
                    }
                    .accessibilityLabel(tab.accessibilityLabel)
                }
                .badge(tab.badge)
            }
            if let action {
                Tab(value: TabBarAction.itemID, role: .setApart) {
                    // Never selected, so never shown.
                    Color.clear
                } label: {
                    Label {
                        Text(action.title)
                    } icon: {
                        action.icon.systemImage
                    }
                }
            }
        }
        .tint(tabBarSelectedColor ?? accentColor)
    }

    /// On iOS 26 a tap on the action must not select its tab: see `TabBarActionInterceptor`.
    /// There even while `action` is `nil`.
    @ViewBuilder private var actionInterceptor: some View {
        if #unavailable(iOS 27.0) {
            TabBarActionInterceptor(
                delegate: actionDelegate,
                onAction: action.map { action in
                    { router.tabBarItemTapped(TabBarAction.itemID, action: action) }
                }
            )
        }
    }

    /// The router's selected tab. A tap on the action performs it instead of selecting it.
    private var tabBarSelection: Binding<String> {
        Binding(
            get: { router.selectedTab },
            set: { router.tabBarItemTapped($0, action: action) }
        )
    }

    /// One tab's navigation stack. Shared by both layouts, so a single tab
    /// behaves exactly like a tab inside the tab bar.
    private func stackContent(for tab: any TabDescriptor) -> some View {
        stackContent(for: tab, stack: router.stack(for: tab.id))
    }

    /// A modal's navigation stack. Same builder as tabs, so screens work
    /// identically inside a tab and inside a modal.
    private func modalContent(_ modal: PresentedModal) -> some View {
        stackContent(for: modal.destination, stack: modal.stack)
            // Sheet-only modifiers; a full-screen cover ignores them.
            .presentationDragIndicator(modal.destination.sheet.dragIndicator)
            .presentationDetents(modal.destination.sheet.detents)
            // Sheets don't reliably inherit the presenter's environment.
            .environment(router)
    }

    /// Builds a navigation stack for any flow — tab or modal (DRY).
    private func stackContent(for flow: any NavigationFlow, stack: StackRouter) -> some View {
        NavigationStack(path: Bindable(stack).path) {
            // Root plus registered routes; erased to AnyView once per stack.
            // The factory gets the routers so it can inject them into view models.
            flow.makeStackContent(context: NavigationContext(stack: stack, app: router))
        }
        .environment(stack)
        // The tab bar's `.tint` would be inherited by content. Give screens the
        // app accent so the tab bar color doesn't leak into features.
        .tint(accentColor)
    }

    /// A binding that is non-`nil` only while a modal of the given style is shown.
    ///
    /// Splits the single `AppRouter.modal` into the two SwiftUI presenters.
    /// Setting it to `nil` (system swipe-down) dismisses through the router,
    /// so the router stays the single source of truth.
    ///
    /// The `id` check stops a closing old modal from dismissing a new one that
    /// has just replaced it.
    private func modalBinding(for style: ModalStyle) -> Binding<PresentedModal?> {
        let shownID = router.modal?.id
        return Binding(
            get: { router.modal?.destination.style == style ? router.modal : nil },
            set: { newValue in
                if newValue == nil, router.modal?.id == shownID { router.dismiss() }
            }
        )
    }
}
