import SwiftUI
import UIKit

/// The real system tab controller, using the same pass-through host as Untag.
/// Transparent child pages keep the SwiftUI navigation stacks underneath intact.
struct NativeMusicTabBar: UIViewControllerRepresentable {
    let selection: RecordingTab
    let darkSurface: Bool
    @Binding var height: CGFloat
    let onSelect: (RecordingTab) -> Void

    func makeUIViewController(context: Context) -> MusicTabHostController {
        let controller = MusicTabHostController()
        configure(controller)
        return controller
    }

    func updateUIViewController(_ controller: MusicTabHostController, context: Context) {
        configure(controller)
    }

    private func configure(_ controller: MusicTabHostController) {
        controller.onSelect = onSelect
        controller.onHeightChanged = { value in
            DispatchQueue.main.async {
                if abs(height - value) > 0.5 { height = value }
            }
        }
        let style: UIUserInterfaceStyle = darkSurface ? .dark : .light
        if controller.overrideUserInterfaceStyle != style { controller.overrideUserInterfaceStyle = style }
        controller.select(selection)
    }
}

private final class MusicTabHitView: UIView {
    weak var tabBar: UITabBar?

    override func hitTest(_ point: CGPoint, with event: UIEvent?) -> UIView? {
        guard let bar = tabBar, let hit = super.hitTest(point, with: event),
              hit.isDescendant(of: bar) else { return nil }
        return hit
    }
}

final class MusicTabHostController: UIViewController, UITabBarControllerDelegate {
    private let tabs = UITabBarController()
    private let items: [(RecordingTab, String)] = [
        (.home, "house"),
        (.deck, "music.note.list"),
        (.library, "square.stack"),
        (.search, "magnifyingglass")
    ]
    private var pendingSelection: RecordingTab = .home
    private var lastHeight: CGFloat = 0
    var onSelect: ((RecordingTab) -> Void)?
    var onHeightChanged: ((CGFloat) -> Void)?

    override func loadView() {
        view = MusicTabHitView()
        view.backgroundColor = .clear
    }

    override func viewDidLoad() {
        super.viewDidLoad()

        tabs.delegate = self
        tabs.viewControllers = items.enumerated().map { index, item in
            let page = UIViewController()
            page.view.backgroundColor = .clear
            page.view.accessibilityElementsHidden = true
            let tabItem = UITabBarItem(title: item.0.rawValue,
                                      image: UIImage(systemName: item.1),
                                      tag: index)
            tabItem.accessibilityLabel = item.0.rawValue
            tabItem.accessibilityIdentifier = "rebuild-tab-" + item.0.rawValue.lowercased()
            page.tabBarItem = tabItem
            return page
        }

        addChild(tabs)
        tabs.view.frame = view.bounds
        tabs.view.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        tabs.view.backgroundColor = .clear
        tabs.tabBar.tintColor = UIColor { traits in
            if traits.userInterfaceStyle == .dark {
                return UIColor(red: 0.76, green: 0.73, blue: 1, alpha: 1)
            }
            return UIColor(red: 0.17, green: 0.14, blue: 0.46, alpha: 1)
        }
        (view as? MusicTabHitView)?.tabBar = tabs.tabBar
        view.addSubview(tabs.view)
        tabs.didMove(toParent: self)
        select(pendingSelection)
    }

    func select(_ selection: RecordingTab) {
        guard let index = items.firstIndex(where: { $0.0 == selection }) else { return }
        pendingSelection = selection
        if isViewLoaded, tabs.selectedIndex != index {
            tabs.selectedIndex = index
        }
    }

    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        let frame = tabs.tabBar.convert(tabs.tabBar.bounds, to: view)
        let height = view.bounds.maxY - frame.minY - view.safeAreaInsets.bottom
        if height > 0, height < 150, abs(height - lastHeight) > 0.5 {
            lastHeight = height
            onHeightChanged?(height)
        }
    }

    func tabBarController(_ tabBarController: UITabBarController,
                          shouldSelect viewController: UIViewController) -> Bool {
        let index = viewController.tabBarItem.tag
        guard items.indices.contains(index) else { return false }
        onSelect?(items[index].0)
        return true
    }
}
