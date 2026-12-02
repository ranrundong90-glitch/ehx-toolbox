import UIKit
import WebKit

/// 整个 App 只有这一个页面：一个全屏 WKWebView 承载站点，
/// 补上原生的弹窗、外链、进度、下拉刷新、错误重试等壳能力。
final class WebViewController: UIViewController {

    // MARK: - 子视图

    private var webView: WKWebView!
    private let progressBar = UIProgressView(progressViewStyle: .bar)
    private let refreshControl = UIRefreshControl()
    private let errorView = LoadErrorView()
    private let loadingView = UIActivityIndicatorView(style: .large)

    private var progressObservation: NSKeyValueObservation?
    private var didFinishFirstLoad = false

    // MARK: - 生命周期

    override func loadView() {
        let container = UIView()
        container.backgroundColor = AppConfig.themeColor
        view = container
    }

    override var preferredStatusBarStyle: UIStatusBarStyle { .darkContent }

    override func viewDidLoad() {
        super.viewDidLoad()
        if AppConfig.forceLightAppearance {
            overrideUserInterfaceStyle = .light
        }
        setupWebView()
        setupProgressBar()
        setupErrorView()
        setupLoadingView()
        loadStartPage()
    }

    deinit {
        progressObservation?.invalidate()
    }

    // MARK: - 搭建

    private func makeConfiguration() -> WKWebViewConfiguration {
        let config = WKWebViewConfiguration()

        // 用默认（持久化）数据仓库：卡密登录后的 Cookie / localStorage 会保留，
        // 下次打开 App 无需重新输入卡密。
        config.websiteDataStore = .default()

        config.defaultWebpagePreferences.allowsContentJavaScript = true
        config.defaultWebpagePreferences.preferredContentMode = .mobile
        config.allowsInlineMediaPlayback = true
        config.mediaTypesRequiringUserActionForPlayback = []
        config.preferences.javaScriptCanOpenWindowsAutomatically = true
        config.suppressesIncrementalRendering = false

        if #available(iOS 14.0, *) {
            config.limitsNavigationsToAppBoundDomains = false
        }

        let script = WKUserScript(
            source: AppConfig.bootstrapJavaScript,
            injectionTime: .atDocumentStart,
            forMainFrameOnly: false
        )
        config.userContentController.addUserScript(script)

        return config
    }

    private func setupWebView() {
        let web = WKWebView(frame: .zero, configuration: makeConfiguration())
        web.translatesAutoresizingMaskIntoConstraints = false

        web.customUserAgent = AppConfig.mobileSafariUserAgent
        web.navigationDelegate = self
        web.uiDelegate = self
        web.allowsBackForwardNavigationGestures = AppConfig.enablesSwipeBack
        web.allowsLinkPreview = AppConfig.allowsLinkPreview
        web.scrollView.contentInsetAdjustmentBehavior = AppConfig.extendsUnderStatusBar ? .never : .always
        web.scrollView.keyboardDismissMode = .interactive
        web.scrollView.bounces = true
        web.scrollView.backgroundColor = AppConfig.themeColor
        web.isOpaque = true
        web.backgroundColor = AppConfig.themeColor
        if #available(iOS 15.0, *) {
            web.underPageBackgroundColor = AppConfig.themeColor
        }
        if !AppConfig.allowsZoom {
            web.scrollView.pinchGestureRecognizer?.isEnabled = false
        }

        view.addSubview(web)
        NSLayoutConstraint.activate([
            web.topAnchor.constraint(equalTo: view.topAnchor),
            web.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            web.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            web.bottomAnchor.constraint(equalTo: view.bottomAnchor)
        ])
        webView = web
    }

    private func setupProgressBar() {
        guard AppConfig.showsProgressBar else { return }
        progressBar.translatesAutoresizingMaskIntoConstraints = false
        progressBar.progressTintColor = AppConfig.accentColor
        progressBar.trackTintColor = .clear
        progressBar.progress = 0
        view.addSubview(progressBar)
        NSLayoutConstraint.activate([
            progressBar.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor),
            progressBar.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            progressBar.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            progressBar.heightAnchor.constraint(equalToConstant: 2)
        ])

        progressObservation = webView.observe(\.estimatedProgress, options: [.new]) { [weak self] web, _ in
            guard let self = self else { return }
            let progress = Float(web.estimatedProgress)
            self.progressBar.setProgress(progress, animated: true)
            self.progressBar.isHidden = progress >= 1.0
        }
    }

    private func setupErrorView() {
        errorView.translatesAutoresizingMaskIntoConstraints = false
        errorView.onRetry = { [weak self] in
            self?.errorView.hide()
            self?.loadStartPage()
        }
        view.addSubview(errorView)
        NSLayoutConstraint.activate([
            errorView.topAnchor.constraint(equalTo: view.topAnchor),
            errorView.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            errorView.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            errorView.bottomAnchor.constraint(equalTo: view.bottomAnchor)
        ])
    }

    private func setupLoadingView() {
        loadingView.translatesAutoresizingMaskIntoConstraints = false
        loadingView.color = AppConfig.accentColor
        loadingView.hidesWhenStopped = true
        view.addSubview(loadingView)
        NSLayoutConstraint.activate([
            loadingView.centerXAnchor.constraint(equalTo: view.centerXAnchor),
            loadingView.centerYAnchor.constraint(equalTo: view.centerYAnchor)
        ])
        loadingView.startAnimating()

        if AppConfig.enablesPullToRefresh {
            refreshControl.tintColor = AppConfig.accentColor
            refreshControl.addTarget(self, action: #selector(pullToRefresh), for: .valueChanged)
            webView.scrollView.refreshControl = refreshControl
        }
    }

    // MARK: - 加载

    private func loadStartPage() {
        if !didFinishFirstLoad { loadingView.startAnimating() }
        var request = URLRequest(url: AppConfig.startURL)
        request.cachePolicy = .useProtocolCachePolicy
        request.timeoutInterval = 30
        // 站点的会话靠 Cookie 维持，必须带上
        request.httpShouldHandleCookies = true
        webView.load(request)
    }

    func reload() {
        errorView.hide()
        if webView.url == nil {
            loadStartPage()
        } else {
            webView.reload()
        }
    }

    @objc private func pullToRefresh() {
        webView.reload()
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.0) { [weak self] in
            self?.refreshControl.endRefreshing()
        }
    }

    func handleAppBecameActive() {
        // 从后台回到前台时，若页面还停在空白态就补一次加载
        if webView.url == nil && !webView.isLoading {
            loadStartPage()
        }
    }

    // MARK: - 链接分流

    func openExternalURL(_ url: URL) {
        if isInternal(url) {
            webView.load(URLRequest(url: url))
        } else {
            UIApplication.shared.open(url, options: [:], completionHandler: nil)
        }
    }

    private func isInternal(_ url: URL) -> Bool {
        guard let host = url.host?.lowercased() else { return false }
        for suffix in AppConfig.internalHostSuffixes {
            if host == suffix || host.hasSuffix("." + suffix) { return true }
        }
        return false
    }

    private func isWebScheme(_ url: URL) -> Bool {
        guard let scheme = url.scheme?.lowercased() else { return false }
        return ["http", "https"].contains(scheme)
    }

    /// 非 http(s) 的自定义 scheme（alipays:、weixin:、tel:、mailto: …）交给系统
    private func handOffToSystem(_ url: URL) {
        UIApplication.shared.open(url, options: [:]) { [weak self] ok in
            if !ok {
                self?.presentSimpleAlert(title: "打不开这个链接", message: url.absoluteString)
            }
        }
    }

    private func presentSimpleAlert(title: String, message: String) {
        let alert = UIAlertController(title: title, message: message, preferredStyle: .alert)
        alert.addAction(UIAlertAction(title: "知道了", style: .default))
        present(alert, animated: true)
    }
}

// MARK: - WKNavigationDelegate

extension WebViewController: WKNavigationDelegate {

    func webView(
        _ webView: WKWebView,
        decidePolicyFor navigationAction: WKNavigationAction,
        decisionHandler: @escaping (WKNavigationActionPolicy) -> Void
    ) {
        guard let url = navigationAction.request.url else {
            decisionHandler(.allow)
            return
        }

        let scheme = url.scheme?.lowercased() ?? ""

        // 非 web scheme：跳支付、打电话、发邮件等，全交给系统。
        // about / blob / data / javascript 是页面内部资源，直接放行。
        let passthroughSchemes: Set<String> = ["about", "blob", "data", "javascript"]
        if !isWebScheme(url), !passthroughSchemes.contains(scheme) {
            handOffToSystem(url)
            decisionHandler(.cancel)
            return
        }

        // 主框架跳外站：用系统浏览器打开，别把用户困在壳里
        if navigationAction.targetFrame?.isMainFrame == true,
           isWebScheme(url),
           !isInternal(url) {
            UIApplication.shared.open(url, options: [:], completionHandler: nil)
            decisionHandler(.cancel)
            return
        }

        decisionHandler(.allow)
    }

    func webView(_ webView: WKWebView, didStartProvisionalNavigation navigation: WKNavigation!) {
        errorView.hide()
    }

    func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
        didFinishFirstLoad = true
        loadingView.stopAnimating()
        progressBar.isHidden = true
        refreshControl.endRefreshing()
        errorView.hide()
    }

    func webView(_ webView: WKWebView, didFail navigation: WKNavigation!, withError error: Error) {
        handleLoadFailure(error)
    }

    func webView(
        _ webView: WKWebView,
        didFailProvisionalNavigation navigation: WKNavigation!,
        withError error: Error
    ) {
        handleLoadFailure(error)
    }

    /// 网页内容进程被系统回收：整页重载一次即可恢复
    func webViewWebContentProcessDidTerminate(_ webView: WKWebView) {
        loadStartPage()
    }

    private func handleLoadFailure(_ error: Error) {
        let nsError = error as NSError
        // 页面内的主动跳转取消不算失败
        if nsError.domain == NSURLErrorDomain,
           nsError.code == NSURLErrorCancelled { return }

        loadingView.stopAnimating()
        refreshControl.endRefreshing()
        progressBar.isHidden = true

        let detail: String
        switch nsError.code {
        case NSURLErrorNotConnectedToInternet, NSURLErrorNetworkConnectionLost:
            detail = "网络好像断了，连上 WiFi 或流量后再试"
        case NSURLErrorTimedOut:
            detail = "连接超时，站点可能正在维护"
        case NSURLErrorCannotFindHost, NSURLErrorCannotConnectToHost:
            detail = "找不到服务器，请稍后重试"
        case NSURLErrorAppTransportSecurityRequiresSecureConnection:
            detail = "站点安全策略拦截，请在 Info.plist 放开 ATS"
        default:
            detail = nsError.localizedDescription
        }
        errorView.show(message: "页面没打开", detail: detail)
    }
}

// MARK: - WKUIDelegate

extension WebViewController: WKUIDelegate {

    /// 站点里 window.open / target=_blank 的新窗口，在同一个 webView 里打开
    func webView(
        _ webView: WKWebView,
        createWebViewWith configuration: WKWebViewConfiguration,
        for navigationAction: WKNavigationAction,
        windowFeatures: WKWindowFeatures
    ) -> WKWebView? {
        guard let url = navigationAction.request.url else { return nil }
        if isWebScheme(url) {
            if isInternal(url) {
                webView.load(navigationAction.request)
            } else {
                UIApplication.shared.open(url, options: [:], completionHandler: nil)
            }
        } else {
            handOffToSystem(url)
        }
        return nil
    }

    // 以下三个必须实现，否则页面里的 alert / confirm / prompt 会静默失效
    func webView(
        _ webView: WKWebView,
        runJavaScriptAlertPanelWithMessage message: String,
        initiatedByFrame frame: WKFrameInfo,
        completionHandler: @escaping () -> Void
    ) {
        let alert = UIAlertController(title: nil, message: message, preferredStyle: .alert)
        alert.addAction(UIAlertAction(title: "好", style: .default) { _ in completionHandler() })
        present(alert, animated: true)
    }

    func webView(
        _ webView: WKWebView,
        runJavaScriptConfirmPanelWithMessage message: String,
        initiatedByFrame frame: WKFrameInfo,
        completionHandler: @escaping (Bool) -> Void
    ) {
        let alert = UIAlertController(title: nil, message: message, preferredStyle: .alert)
        alert.addAction(UIAlertAction(title: "取消", style: .cancel) { _ in completionHandler(false) })
        alert.addAction(UIAlertAction(title: "确定", style: .default) { _ in completionHandler(true) })
        present(alert, animated: true)
    }

    func webView(
        _ webView: WKWebView,
        runJavaScriptTextInputPanelWithPrompt prompt: String,
        defaultText: String?,
        initiatedByFrame frame: WKFrameInfo,
        completionHandler: @escaping (String?) -> Void
    ) {
        let alert = UIAlertController(title: nil, message: prompt, preferredStyle: .alert)
        alert.addTextField { field in field.text = defaultText }
        alert.addAction(UIAlertAction(title: "取消", style: .cancel) { _ in completionHandler(nil) })
        alert.addAction(UIAlertAction(title: "确定", style: .default) { [weak alert] _ in
            completionHandler(alert?.textFields?.first?.text)
        })
        present(alert, animated: true)
    }
}
