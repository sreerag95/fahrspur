import UIKit

@main
final class AppDelegate: UIResponder, UIApplicationDelegate {
    func application(_ app: UIApplication, didFinishLaunchingWithOptions o: [UIApplication.LaunchOptionsKey: Any]?) -> Bool { Log.shared.begin(); Parked.shared.begin(); return true }
    func application(_ a: UIApplication, configurationForConnecting s: UISceneSession, options: UIScene.ConnectionOptions) -> UISceneConfiguration {
        let c = UISceneConfiguration(name: nil, sessionRole: s.role); c.delegateClass = SceneDelegate.self; return c
    }
}

final class SceneDelegate: UIResponder, UIWindowSceneDelegate {
    var window: UIWindow?
    func scene(_ s: UIScene, willConnectTo session: UISceneSession, options: UIScene.ConnectionOptions) {
        guard let s = s as? UIWindowScene else { return }
        let w = UIWindow(windowScene: s)
        w.rootViewController = MainController()
        w.makeKeyAndVisible()
        window = w
        for c in options.urlContexts { Beside.shared.link(c.url) }
        if let i = options.shortcutItem { Errand.push(i.type) }
    }
    func scene(_ s: UIScene, openURLContexts c: Set<UIOpenURLContext>) { for x in c { Beside.shared.link(x.url) } }
    /// A long press on the icon.
    func windowScene(_ s: UIWindowScene, performActionFor i: UIApplicationShortcutItem, completionHandler done: @escaping (Bool) -> Void) { Errand.push(i.type); done(true) }
}
