import SwiftUI
import UIKit

@objc(SceneDelegate)
class SceneDelegate: UIResponder, UIWindowSceneDelegate {
    var window: UIWindow?

    func scene(
        _ scene: UIScene,
        willConnectTo session: UISceneSession,
        options connectionOptions: UIScene.ConnectionOptions
    ) {
        guard let windowScene = scene as? UIWindowScene else { return }
        let w = UIWindow(windowScene: windowScene)
        w.rootViewController = UIHostingController(rootView: DemoRootView())
        w.backgroundColor = UIColor(red: 0xF3 / 255.0, green: 0xEC / 255.0, blue: 0xE1 / 255.0, alpha: 1.0)
        w.makeKeyAndVisible()
        window = w
    }
}
