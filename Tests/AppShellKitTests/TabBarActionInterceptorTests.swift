import SwiftUI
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
    private let lastTab = UIViewController()
    private let original = OriginalDelegate()
    private let delegate = TabBarActionDelegate()

    init() {
        controller.viewControllers = [tab, lastTab]
        controller.delegate = original
        delegate.install(in: controller)
    }

    @Test("A tap on the action performs it once and never selects its tab")
    func actionIsNotSelected() {
        var count = 0
        delegate.onAction = { count += 1 }

        #expect(delegate.tabBarController(controller, shouldSelect: lastTab) == false)
        #expect(count == 1)
    }

    @Test("Other tabs are left to the original delegate")
    func otherTabsAreForwarded() {
        var count = 0
        delegate.onAction = { count += 1 }

        #expect(delegate.tabBarController(controller, shouldSelect: tab))
        original.allows = false
        #expect(delegate.tabBarController(controller, shouldSelect: tab) == false)
        #expect(count == 0)
    }

    @Test("Messages it doesn't handle reach the original delegate")
    func otherMessagesAreForwarded() {
        controller.delegate?.tabBarController?(controller, didSelect: tab)
        #expect(original.selected == [tab])
    }

    @Test("Without an action the last tab is an ordinary one")
    func lastTabWithoutAction() {
        #expect(delegate.tabBarController(controller, shouldSelect: lastTab))
        original.allows = false
        #expect(delegate.tabBarController(controller, shouldSelect: lastTab) == false)
    }

    @Test("The action may go away and come back")
    func actionComesAndGoes() {
        var count = 0
        for round in 1...3 {
            delegate.onAction = { count += 1 }
            #expect(delegate.tabBarController(controller, shouldSelect: lastTab) == false)
            #expect(count == round)

            delegate.onAction = nil
            #expect(delegate.tabBarController(controller, shouldSelect: lastTab))
            #expect(count == round)
        }
        controller.delegate?.tabBarController?(controller, didSelect: tab)
        #expect(original.selected == [tab])
    }

    @Test("Installing again, as every tab does, never makes the delegate its own original")
    func installingAgain() {
        delegate.install(in: controller)
        #expect(controller.delegate === delegate)
        controller.delegate?.tabBarController?(controller, didSelect: tab)
        #expect(original.selected == [tab])
    }

    @Test("A new tab bar controller's delegate replaces the old one's")
    func newController() {
        let newController = UITabBarController()
        let newOriginal = OriginalDelegate()
        newController.delegate = newOriginal
        delegate.install(in: newController)

        #expect(newController.delegate === delegate)
        newController.delegate?.tabBarController?(newController, didSelect: tab)
        #expect(newOriginal.selected == [tab])
        #expect(original.selected.isEmpty)
    }
}

// MARK: - With a real TabView

@Observable private final class ActionSwitch {
    var isOn = false
}

private struct PlainTab: TabDescriptor {
    typealias Route = Never
    let id: String
    var title: String { id }
    var icon: TabIcon { .system("circle") }
    func makeRoot(context: NavigationContext) -> some View { Text(id) }
}

private struct SelectSecond: NavigationCommand {
    func execute(on router: AppRouter) throws { router.select("second") }
}

/// An app whose action comes and goes.
private struct SwitchingApp: View {
    let action: ActionSwitch

    var body: some View {
        RootTabView(
            tabs: [PlainTab(id: "first"), PlainTab(id: "second")],
            action: action.isOn ? TabBarAction(title: "Add", icon: .system("plus"), command: SelectSecond()) : nil
        )
    }
}

@Suite("Tab bar delegate with a real TabView")
struct TabBarDelegateLifetimeTests {
    /// iOS 27 doesn't use the interceptor: there SwiftUI's delegate must stay untouched.
    private var usesInterceptor: Bool {
        if #available(iOS 27.0, *) { false } else { true }
    }

    @Test("The tab bar never loses its delegate while the action comes and goes")
    func delegateStays() async throws {
        let action = ActionSwitch()
        let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 390, height: 844))
        window.rootViewController = UIHostingController(rootView: SwitchingApp(action: action))
        window.isHidden = false
        defer { window.isHidden = true }

        for isOn in [false, true, false, true, false] {
            action.isOn = isOn
            // SwiftUI may write the delegate once more at the end of its update, so look after it.
            try await Task.sleep(for: .milliseconds(500))
            let controller = try #require(tabBarController(in: window.rootViewController))
            // SwiftUI fills `viewControllers` on iOS 26 and `tabs` on iOS 27.
            #expect(max(controller.viewControllers?.count ?? 0, controller.tabs.count) == (isOn ? 3 : 2))
            let delegate = try #require(controller.delegate, "no delegate, action: \(isOn)")
            #expect((delegate is TabBarActionDelegate) == usesInterceptor)
            // Only SwiftUI's own delegate answers this one.
            #expect(delegate.responds(to: #selector(UITabBarControllerDelegate.tabBarController(_:didSelectTab:previousTab:)))
                || delegate.responds(to: #selector(UITabBarControllerDelegate.tabBarController(_:didSelect:))))
        }
    }

    private func tabBarController(in controller: UIViewController?) -> UITabBarController? {
        guard let controller else { return nil }
        if let found = controller as? UITabBarController { return found }
        return controller.children.lazy.compactMap { tabBarController(in: $0) }.first
    }
}
