import Testing
import UIKit
@testable import AppShellKit

/// Stands in for SwiftUI's own delegate.
private final class OriginalDelegate: NSObject, UITabBarControllerDelegate {
    var allows = true
    private(set) var selected: [UIViewController] = []

    func tabBarController(_ controller: UITabBarController, shouldSelect viewController: UIViewController) -> Bool { allows }
    func tabBarController(_ controller: UITabBarController, didSelect viewController: UIViewController) {
        selected.append(viewController)
    }
}

@Suite("Tab bar action on iOS 26")
struct TabBarActionInterceptorTests {
    private let controller = UITabBarController()
    private let tab = UIViewController()
    private let actionTab = UIViewController()
    private let original = OriginalDelegate()

    init() {
        controller.viewControllers = [tab, actionTab]
    }

    @Test("A tap on the action performs it once and never selects its tab")
    func actionIsNotSelected() {
        var count = 0
        let delegate = TabBarActionDelegate(original: original) { count += 1 }

        #expect(delegate.tabBarController(controller, shouldSelect: actionTab) == false)
        #expect(count == 1)
    }

    @Test("Other tabs are left to the original delegate")
    func otherTabsAreForwarded() {
        var count = 0
        let delegate = TabBarActionDelegate(original: original) { count += 1 }

        #expect(delegate.tabBarController(controller, shouldSelect: tab))
        original.allows = false
        #expect(delegate.tabBarController(controller, shouldSelect: tab) == false)
        #expect(count == 0)
    }

    @Test("Messages it doesn't handle reach the original delegate")
    func otherMessagesAreForwarded() {
        let delegate: any UITabBarControllerDelegate = TabBarActionDelegate(original: original) {}

        delegate.tabBarController?(controller, didSelect: tab)
        #expect(original.selected == [tab])
    }
}
