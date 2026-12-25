//
//  TabBarAction.swift
//  AppShellKit
//

import SwiftUI

/// A button in the tab bar, set apart from the tabs: "+", "Compose", "Scan".
///
/// Looks like a tab but isn't one: tapping it performs a `NavigationCommand`
/// and the selected tab stays selected, unless the command changes it.
///
/// The system draws it: on iOS 27 with the `.prominent` tab role, on iOS 26
/// with `.search`, the only role that is set apart there.
///
/// ```swift
/// RootTabView(
///     tabs: [HomeTab(), ProfileTab()],
///     action: TabBarAction(
///         title: "New note",
///         icon: .system("plus"),
///         command: PresentModal(destination: NewNoteModal())
///     )
/// )
/// ```
public struct TabBarAction {
    /// The title. Also what VoiceOver reads; the bar may show the icon alone.
    public let title: String

    /// The icon.
    public let icon: TabIcon

    /// What a tap does. If it fails, everything it changed is rolled back
    /// (see `AppRouter.perform(_:)`).
    public let command: any NavigationCommand

    public init(title: String, icon: TabIcon, command: any NavigationCommand) {
        self.title = title
        self.icon = icon
        self.command = command
    }

    /// The selection value of the action's item in the tab bar. Reserved.
    static let itemID = "AppShellKit.TabBarAction"
}

extension TabRole {
    /// The role that sets an item apart from the other tabs.
    static var setApart: TabRole {
        #if compiler(>=6.4)   // the iOS 27 SDK
        if #available(iOS 27.0, *) { return .prominent }
        #endif
        return .search
    }
}
