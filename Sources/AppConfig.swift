import UIKit

/// 便捷构造 UIColor：UIColorHex(0xFF6FB5)
func UIColorHex(_ rgb: UInt32, alpha: CGFloat = 1.0) -> UIColor {
    UIColor(
        red: CGFloat((rgb >> 16) & 0xFF) / 255.0,
        green: CGFloat((rgb >> 8) & 0xFF) / 255.0,
        blue: CGFloat(rgb & 0xFF) / 255.0,
        alpha: alpha
    )
}

/// 全部可调项集中在这里，改这一个文件就能换站点 / 换名字。
enum AppConfig {

    // MARK: - 站点

    /// App 启动加载的地址
    static let startURLString = "https://mj.ynlqwlkj.cn/"

    static var startURL: URL {
        URL(string: startURLString) ?? URL(string: "about:blank")!
    }

    /// 站内域名（后缀匹配）：命中则留在 App 内，其余 http(s) 外链交给 Safari。
    static let internalHostSuffixes: [String] = [
        "ynlqwlkj.cn"
    ]

    // MARK: - 外观

    /// 桌面图标下的名字（建议 ≤ 6 个汉字，太长会被系统截断）
    static let displayName = "EHX工具箱"

    /// 页面主题色（与站点 theme-color 一致），用于根视图 / 错误页背景
    static let themeColor = UIColorHex(0xFFE9F6)

    /// 强调色，用于进度条 / 按钮 / 下拉刷新
    static let accentColor = UIColorHex(0xFF6FB5)

    // MARK: - 行为开关

    /// 是否允许双指缩放页面（工具类 App 建议关掉，避免误触把界面放大）
    static let allowsZoom = false

    /// 是否允许长按链接弹出预览
    static let allowsLinkPreview = false

    /// 是否显示顶部加载进度条
    static let showsProgressBar = true

    /// 是否开启下拉刷新
    static let enablesPullToRefresh = true

    /// 是否开启左右滑动返回上一页
    static let enablesSwipeBack = true

    /// 是否强制浅色模式（站点是浅色设计，避免深色模式下文字看不清）
    static let forceLightAppearance = true

    /// 页面是否顶到刘海/状态栏底下。
    /// 站点 CSS 没有用 env(safe-area-inset)，所以默认 false：让系统把内容让进安全区，
    /// 顶部标题栏不会被灵动岛/状态栏遮住。想要全屏沉浸感再改 true。
    static let extendsUnderStatusBar = false

    /// 启动时注入的 JS，可让站点识别"这是 iOS 壳"。站点不用也无副作用。
    static let bootstrapJavaScript = """
    window.__EHX_IOS_APP__ = true;
    window.__EHX_APP_VERSION__ = "1.0.0";
    """

    /// 伪装的 UA：完整移动版 Safari，避免站点把壳内浏览器判定为"不支持"
    static let mobileSafariUserAgent =
        "Mozilla/5.0 (iPhone; CPU iPhone OS 17_5 like Mac OS X) "
        + "AppleWebKit/605.1.15 (KHTML, like Gecko) Version/17.5 "
        + "Mobile/15E148 Safari/604.1"
}
