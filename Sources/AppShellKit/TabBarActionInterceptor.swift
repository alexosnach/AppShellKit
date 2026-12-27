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
/// Put it in the background of a tab's content. If the tab bar controller isn't found,
/// nothing changes: the tap reaches the `TabView` selection as usual.
struct TabBarActionInterceptor: UIViewRepresentable {
    let onAction: () -> Void

    func makeUIView(context: Context) -> InterceptorView {
        InterceptorView()
    }

    func updateUIView(_ view: InterceptorView, context: Context) {
        view.onAction = onAction
        view.install()
    }

    final class InterceptorView: UIView {
        var onAction: () -> Void = {}
        /// The tab bar controller holds its delegate weakly.
        private var delegate: TabBarActionDelegate?

        override func didMoveToWindow() {
            super.didMoveToWindow()
            install()
        }

        func install() {
            guard window != nil, let controller = tabBarController else { return }
            if let installed = controller.delegate as? TabBarActionDelegate {
                if installed === delegate { installed.onAction = onAction }
                return
            }
            let delegate = TabBarActionDelegate(original: controller.delegate, onAction: onAction)
            self.delegate = delegate
            controller.delegate = delegate
        }

        private var tabBarController: UITabBarController? {
            sequence(first: self as UIResponder, next: \.next).lazy.compactMap { $0 as? UITabBarController }.first
        }
    }
}

/// Refuses to select the last tab, which is the action's, and passes everything else to SwiftUI's delegate.
final class TabBarActionDelegate: NSObject, UITabBarControllerDelegate {
    var onAction: () -> Void

    /// `nonisolated(unsafe)`: the Objective-C runtime calls `responds(to:)` and `forwardingTarget(for:)`,
    /// which are nonisolated, but UIKit sends delegate messages only on the main thread.
    private nonisolated(unsafe) weak var original: (any UITabBarControllerDelegate)?

    init(original: (any UITabBarControllerDelegate)?, onAction: @escaping () -> Void) {
        self.original = original
        self.onAction = onAction
    }

    func tabBarController(_ controller: UITabBarController, shouldSelect viewController: UIViewController) -> Bool {
        guard viewController !== controller.viewControllers?.last else {
            onAction()
            return false
        }
        return original?.tabBarController?(controller, shouldSelect: viewController) ?? true
    }

    func tabBarController(_ controller: UITabBarController, shouldSelectTab tab: UITab) -> Bool {
        guard tab !== controller.tabs.last else {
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
