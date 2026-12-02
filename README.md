# EHX工具箱 iOS 壳工程

把 `https://mj.ynlqwlkj.cn/` 封装成原生 iOS App 的完整工程。编译产物是 **未签名 IPA**，
导入 **全能签 (ESign)** 用自己的证书重签即可安装。

- 原生 WKWebView 全屏承载，不是套皮 iframe
- 会话持久化：卡密登录后的 Cookie / localStorage 会保留，重开 App 不用重新登录
- 完整补齐壳能力：JS `alert/confirm/prompt`、`target=_blank` 新窗口、`tel:/alipays:/weixin:` 唤起、文件上传、视频内联播放
- 原生错误页 + 下拉刷新 + 顶部进度条 + 左右滑动返回
- 已关闭签名依赖，编译不需要开发者账号 / 证书

---

## 一、最快出 IPA：GitHub Actions 自动编译（不用 Mac）

仓库里已经带好了 `.github/workflows/build-ipa.yml`，推上去就自动编译，产物直接下载。

### 1. 建仓库

1. 打开 https://github.com/new
2. Repository name 随便填，比如 `ehx-toolbox`
3. 选 **Public**（Public 仓库的 Actions 分钟数免费，Private 会计额度）
4. 不要勾 README / .gitignore，直接 **Create repository**

### 2. 上传工程文件

**推荐用 GitHub Desktop**（网页上传会漏掉 `.github` 这种点开头的目录，导致 Action 不触发）：

1. 解压 `EHXToolbox-iOS.zip`
2. 安装并登录 GitHub Desktop → `File` → `Add local repository` → 选解压出来的文件夹
3. 如果提示 "not a git repository"，点 `create a repository` 直接创建
4. 左下角填一句提交信息 → `Commit to main` → 右上角 `Publish repository`
5. 发布时**取消勾选** `Keep this code private`（要 Public）

> 会用命令行的也可以：
> ```bash
> cd EHXToolbox-iOS
> git init && git add -A && git commit -m "init"
> git branch -M main
> git remote add origin https://github.com/<你的用户名>/ehx-toolbox.git
> git push -u origin main
> ```

### 3. 等编译

1. 仓库页面点 **Actions** 标签
2. 左侧选 `Build IPA`，右侧会出现运行记录（首次约 3–6 分钟）
3. 绿勾后点进去，页面最下方 **Artifacts** → 下载 `EHXToolbox-unsigned-ipa`
4. 解压得到 `EHXToolbox-v1.0.0-unsigned.ipa`

没自动跑就在 Actions 页面点 `Build IPA` → `Run workflow` 手动触发一次。

> 如果报 `macos-14 is not supported`，把 workflow 里 `runs-on: macos-14` 改成 `runs-on: macos-latest`，重新提交即可。

---

## 二、有 Mac：本地一条命令

```bash
cd EHXToolbox-iOS
chmod +x build_local.sh
./build_local.sh
```

脚本会自动装 XcodeGen、生成工程、关闭签名编译、打包出 `EHXToolbox-v1.0.0-unsigned.ipa`。

手动做也行：

```bash
brew install xcodegen
xcodegen generate
open EHXToolbox.xcodeproj   # 想改代码就在 Xcode 里改
```

---

## 三、全能签签名安装

1. 把 IPA 通过「文件 App / 微信 / 爱思 / 数据线」传到 iPhone
2. 全能签 → 底部 `签名` → 右上角 `+` → `导入文件` → 选那个 IPA
3. 点该 IPA → `签名` → 选择证书（自己的 p12+描述文件，或用它里面的免费证书）
4. 签名成功后在 `已签名` 里点 `安装`
5. 装完首次打开如果提示「未受信任的开发者」，去 `设置 → 通用 → VPN与设备管理` 信任对应证书

要点：

- **必须用未签名 IPA**（本工程产出的就是），全能签会自己重签、自动改 Bundle ID 和显示名
- 签名时可以顺手改 `App 名称`、`Bundle ID`、`版本号`，图标跟着工程走
- 免费证书一般 7 天掉签，到期重签一次即可，**卡密登录状态会丢**（重签等于重装，App 数据被清）

---

## 四、想改东西就改这几个地方

| 想改什么 | 改哪里 |
| --- | --- |
| 加载的网址 | `Sources/AppConfig.swift` → `startURLString` |
| 桌面显示名 | `Resources/Info.plist` → `CFBundleDisplayName` |
| Bundle ID | `project.yml` → `PRODUCT_BUNDLE_IDENTIFIER` |
| 版本号 | `project.yml` → `MARKETING_VERSION` / `CURRENT_PROJECT_VERSION` |
| 图标 | 替换 `Resources/Assets.xcassets/AppIcon.appiconset/` 里的 PNG（重跑 `tools/make_icon.py` 也能重新生成一套） |
| 主题色 / 进度条颜色 | `Sources/AppConfig.swift` → `themeColor` / `accentColor` |
| 允许页面缩放 | `Sources/AppConfig.swift` → `allowsZoom = true` |
| 关掉下拉刷新 | `Sources/AppConfig.swift` → `enablesPullToRefresh = false` |
| 允许站内新域名 | `Sources/AppConfig.swift` → `internalHostSuffixes` 加后缀 |

改完重新 push，Actions 会重新编译。

---

## 附：不想折腾 GitHub 的备选

工程里还带了 `codemagic.yaml`，可以用 [Codemagic](https://codemagic.io) 的免费额度在网页上直接编译：

1. Codemagic 注册登录 → `Add application`
2. 选 `Other` → 直接上传 `EHXToolbox-iOS.zip`（不要解压）
3. 它会自动识别 `codemagic.yaml`，点 `Start new build`
4. 构建完成后在 Artifacts 里下载 `EHXToolbox-unsigned.ipa`

免费账户每月 500 分钟 macOS 构建时间，一次构建 5 分钟左右，够用很久。

---

## 五、常见问题

**打开白屏 / 一直转圈**
先确认网址在手机 Safari 里能打开。能打开但 App 里不行，多半是 UA 或证书链问题，
把 `AppConfig.mobileSafariUserAgent` 注释掉（用系统默认 UA）再编译一次试试。

**登录后关掉 App 再打开又要重新输卡密**
站点 Cookie 的 `SameSite=Lax` + `Secure` 在 WKWebView 里是正常的，能持久化。
如果确实丢，检查是不是每次都用全能签「重新安装」——重装必然清数据，不是 App 的问题。

**点了按钮没反应**
多半是页面用了 `window.open` 或自定义 scheme。本工程已经接管：
站内地址在当前页打开，站外地址交给 Safari，`alipays:` / `weixin:` 交给系统 App。
如果还有漏的，在 `WebViewController.swift` 的 `decidePolicyFor` 里加分支。

**安装时报「签名无效 / 描述文件不匹配」**
这是签名证书的问题，不是 IPA 的问题。换一个证书，或确认描述文件里的 UDID 包含这台设备。

**App Store 上架**
这工程是自签壳，没有 App Store 合规改造（引导页、Apple 登录、IAP 等），只适合自用/内部分发。

---

## 六、工程结构

```
EHXToolbox-iOS/
├── project.yml                      # XcodeGen 工程描述（不用手改 pbxproj）
├── Sources/
│   ├── AppConfig.swift              # 所有可调参数
│   ├── AppDelegate.swift
│   ├── SceneDelegate.swift
│   ├── WebViewController.swift      # 核心：WKWebView + 导航/弹窗代理
│   └── LoadErrorView.swift          # 原生错误页
├── Resources/
│   ├── Info.plist                   # ATS、方向、权限文案、启动屏
│   └── Assets.xcassets/             # AppIcon + 启动背景色
├── .github/workflows/build-ipa.yml  # 云端自动编译
├── build_local.sh                   # Mac 本地一键编译
└── tools/make_icon.py               # 图标生成脚本（1024 + 各尺寸）
```

最低支持 iOS 15.0，仅 iPhone（`TARGETED_DEVICE_FAMILY = 1`）。
