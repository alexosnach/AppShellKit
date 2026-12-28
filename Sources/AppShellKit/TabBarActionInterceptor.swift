//
//  TabBarActionInterceptor.swift
//  AppShellKit
//

import SwiftUI

/// Performs the tab bar's action on iOS 26 without letting UIKit select the action's tab.
///
/// SwiftUI can only take a selection back after UIKit has made it. On iOS 26 that breaks
/// the layout: screens pushed later in the other tabs get no safe area and start under
/// the navigation bar. So the tap is answered where UIKit asks for permission, and the
/// empty tab is never selected. iOS 27 doesn't have the problem and doesn't use this.
///
/// Put it in the background of every tab's content and keep it there while there is no action:
/// UIKit holds the delegate weakly, and SwiftUI doesn't put its own back once ours has replaced
/// it. If ours went away with the action, nobody would tell the app which tab is selected.
///
/// If the tab bar controller isn't found, nothing changes: the tap reaches the `TabView`
/// selection as usual.
struct TabBarActionInterceptor: UIViewRepresentable {
    /// One for all tabs, held by whoever shows the `TabView`.
    let delegate: TabBarActionDelegate

    /// `nil` means there is no action, so the last tab is an ordinary one.
    let onAction: (() -> Void)?

    func makeUIView(context: Context) -> InterceptorView {
        InterceptorView(delegate: delegate)
    }

    func updateUIView(_ view: InterceptorView, context: Context) {
        delegate.onAction = onAction
        view.install()
    }

    final class InterceptorView: UIView {
        private let delegate: TabBarActionDelegate

        init(delegate: TabBarActionDelegate) {
            self.delegate = delegate
            super.init(frame: .zero)
        }

        @available(*, unavailable)
        required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

        override func didMoveToWindow() {
            super.didMoveToWindow()
            install()
        }

        func install() {
            guard window != nil, let controller = tabBarController else { return }
            delegate.install(in: controller)
        }

        private var tabBarController: UITabBarController? {
            sequence(first: self as UIResponder, next: \.next).lazy.compactMap { $0 as? UITabBarController }.first
        }
    }
}

/// Refuses to select the last tab while it is the action's, and passes everything else to SwiftUI's delegate.
final class TabBarActionDelegate: NSObject, UITabBarControllerDelegate {
    /// `nil` while there is no action: then every tab can be selected.
    var onAction: (() -> Void)?

    /// `nonisolated(unsafe)`: the Objective-C runtime calls `responds(to:)` and `forwardingTarget(for:)`,
    /// which are nonisolated, but UIKit sends delegate messages only on the main thread.
    private nonisolated(unsafe) weak var original: (any UITabBarControllerDelegate)?

    /// Takes the place of the controller's delegate and forwards to it. Does nothing if already there.
    func install(in controller: UITabBarController) {
        guard controller.delegate !== self else { return }
        original = controller.delegate
        controller.delegate = self
    }

    func tabBarController(_ controller: UITabBarController, shouldSelect viewController: UIViewController) -> Bool {
        if let onAction, viewController === controller.viewControllers?.last {
            onAction()
            return false
        }
        return original?.tabBarController?(controller, shouldSelect: viewController) ?? true
    }

    func tabBarController(_ controller: UITabBarController, shouldSelectTab tab: UITab) -> Bool {
        if let onAction, tab === controller.tabs.last {
            onAction()
            return false
        }
        return original?.tabBarController?(controller, shouldSelectTab: tab) ?? true
    }

    override nonisolated func responds(to selector: Selector!) -> Bool {
        super.responds(to: selector) || original?.responds(to: selector) == true
    }

    override nonisolated func forwardingTarget(for selector: Selector!) -> Any? {
        original?.responds(to: selector) == true ? original : super.forwardingTarget(for: selector)
    }
}
