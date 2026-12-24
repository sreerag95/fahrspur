import UIKit

@main
final class AppDelegate: UIResponder, UIApplicationDelegate {
    var window: UIWindow?
    func application(_ app: UIApplication, didFinishLaunchingWithOptions o: [UIApplication.LaunchOptionsKey: Any]?) -> Bool {
        Log.shared.begin()
        let w = UIWindow(frame: UIScreen.main.bounds)
        w.rootViewController = MainController()
        w.makeKeyAndVisible()
        window = w
        return true
    }
}
