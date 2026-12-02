#!/bin/bash
# 在 macOS 上一键编译出未签名 IPA（可导入全能签 / 爱思 / ESign 自签）
set -euo pipefail

cd "$(dirname "$0")"
PROJECT="EHXToolbox.xcodeproj"
SCHEME="EHXToolbox"

echo "==> 检查环境"
xcodebuild -version
xcrun --sdk iphoneos --show-sdk-version

if ! command -v xcodegen >/dev/null 2>&1; then
  echo "==> 未检测到 xcodegen，尝试用 Homebrew 安装"
  if command -v brew >/dev/null 2>&1; then
    HOMEBREW_NO_AUTO_UPDATE=1 brew install xcodegen
  else
    echo "请先安装 Homebrew: https://brew.sh"
    exit 1
  fi
fi

echo "==> 生成 Xcode 工程"
xcodegen generate --spec project.yml

echo "==> 编译（关闭签名）"
rm -rf build Payload
xcodebuild \
  -project "$PROJECT" \
  -scheme "$SCHEME" \
  -configuration Release \
  -sdk iphoneos \
  -destination 'generic/platform=iOS' \
  -derivedDataPath build \
  CODE_SIGN_IDENTITY="" \
  CODE_SIGNING_REQUIRED=NO \
  CODE_SIGNING_ALLOWED=NO \
  CODE_SIGN_ENTITLEMENTS="" \
  ONLY_ACTIVE_ARCH=NO \
  clean build

APP="build/Build/Products/Release-iphoneos/${SCHEME}.app"
test -d "$APP" || { echo "编译失败，找不到 $APP"; exit 1; }

echo "==> 打包 IPA"
mkdir -p Payload
cp -R "$APP" Payload/
VERSION=$(/usr/libexec/PlistBuddy -c "Print :CFBundleShortVersionString" "$APP/Info.plist")
OUT="EHXToolbox-v${VERSION}-unsigned.ipa"
rm -f "$OUT"
zip -qry "$OUT" Payload
rm -rf Payload

echo ""
echo "完成: $(pwd)/$OUT"
echo "把这个 IPA 传到手机，用全能签导入 → 选证书签名 → 安装"
