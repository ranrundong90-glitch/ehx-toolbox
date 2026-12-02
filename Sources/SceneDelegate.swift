import UIKit

final class SceneDelegate: UIResponder, UIWindowSceneDelegate {

    var window: UIWindow?
    private var controller: WebViewController?

    func scene(
        _ scene: UIScene,
        willConnectTo session: UISceneSession,
        options connectionOptions: UIScene.ConnectionOptions
    ) {
        guard let windowScene = scene as? UIWindowScene else { return }

        let web = WebViewController()
        controller = web

        let window = UIWindow(windowScene: windowScene)
        if AppConfig.forceLightAppearance {
            window.overrideUserInterfaceStyle = .light
        }
        window.rootViewController = web
        window.makeKeyAndVisible()
        self.window = window

        // 从外部（比如别处分享的链接）唤起 App 时，直接打开对应地址
        if let url = connectionOptions.urlContexts.first?.url {
            web.openExternalURL(url)
        }
    }

    func sceneDidBecomeActive(_ scene: UIScene) {
        controller?.handleAppBecameActive()
    }

    func scene(_ scene: UIScene, openURLContexts URLContexts: Set<UIOpenURLContext>) {
        guard let url = URLContexts.first?.url else { return }
        controller?.openExternalURL(url)
    }
}
