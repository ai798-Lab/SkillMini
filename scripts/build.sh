#!/bin/zsh
# 构建 Skill Mini.app：release 编译 → 组装 .app → 带上简介卡和统计脚本 → ad-hoc 签名
set -euo pipefail
cd "$(dirname "$0")/.."
VERSION="${1:-0.1.0}"
[[ "$VERSION" =~ '^[0-9]+\.[0-9]+\.[0-9]+$' ]] || { print -u2 "版本号要三段数字，如 0.2.0"; exit 2; }
# 构建号由版本号算出：主×10000 + 次×100 + 补丁（0.2.0 → 200，0.10.3 → 1003）。
# 版本号只增不减，构建号就跟着递增，Sparkle 靠它判断有没有新版。次版本号和补丁号都要小于 100。
parts=(${(s:.:)VERSION})
(( parts[2] < 100 && parts[3] < 100 )) || { print -u2 "次版本号和补丁号都要小于 100"; exit 2; }
BUILD=$(( parts[1] * 10000 + parts[2] * 100 + parts[3] ))
# 自动更新：更新源是 GitHub Release 最新版附带的 appcast.xml；公钥在 Config/，私钥只在发版人的钥匙串里
FEED_URL="https://github.com/ai798-Lab/SkillMini/releases/latest/download/appcast.xml"
SPARKLE_KEY="$(tr -d '[:space:]' < Config/SparklePublicKey.txt 2>/dev/null || true)"
SPARKLE_FW=".build/artifacts/sparkle/Sparkle/Sparkle.xcframework/macos-arm64_x86_64/Sparkle.framework"
APP="dist/Skill Mini.app"
swift build -c release
[[ -d "$SPARKLE_FW" ]] || { print -u2 "找不到 Sparkle.framework，先运行 swift package resolve"; exit 1; }
rm -rf "$APP"
mkdir -p "$APP/Contents/Frameworks"
ditto "$SPARKLE_FW" "$APP/Contents/Frameworks/Sparkle.framework"   # ditto 保留框架里的符号链接
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources/SkillMiniData/data" "$APP/Contents/Resources/SkillMiniData/tools"
cp .build/release/SkillMini "$APP/Contents/MacOS/SkillMini"
strip -S "$APP/Contents/MacOS/SkillMini"   # 去掉调试信息：里面有编译时的源码路径，会带上电脑用户名
cp -R intros "$APP/Contents/Resources/SkillMiniData/intros"
cp data/overlaps.json "$APP/Contents/Resources/SkillMiniData/data/"
cp tools/usage.py tools/inventory.py "$APP/Contents/Resources/SkillMiniData/tools/"
# 界面多语言：译文 json + 每种语言一个 .lproj（让系统自带的编辑 / 窗口菜单也跟着换语言）
mkdir -p "$APP/Contents/Resources/SkillMiniData/loc"
for f in loc/*.json; do [[ "$(basename $f)" == _* ]] || cp "$f" "$APP/Contents/Resources/SkillMiniData/loc/"; done
LANGS=(zh-Hans zh-Hant en ja ko es fr de it pt-BR ru ar tr vi id th)
for l in $LANGS; do mkdir -p "$APP/Contents/Resources/$l.lproj"; print '"CFBundleDisplayName" = "Skill Mini";' > "$APP/Contents/Resources/$l.lproj/InfoPlist.strings"; done
LOC_XML=""; for l in $LANGS; do LOC_XML="$LOC_XML<string>$l</string>"; done
[ -f Resources/AppIcon.icns ] && cp Resources/AppIcon.icns "$APP/Contents/Resources/"
# 品牌强调色（橙）：编译 AccentColor，让系统控件（列表选中、开关、按钮）跟着变色
xcrun actool Resources/Assets.xcassets --compile "$APP/Contents/Resources" --platform macosx --minimum-deployment-target 14.0 --output-format human-readable-text >/dev/null
cat > "$APP/Contents/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
  <key>CFBundleName</key><string>Skill Mini</string>
  <key>CFBundleDevelopmentRegion</key><string>zh-Hans</string>
  <key>CFBundleLocalizations</key><array>${LOC_XML}</array>
  <key>CFBundleDisplayName</key><string>Skill Mini</string>
  <key>CFBundleIdentifier</key><string>com.ai798lab.skillmini</string>
  <key>CFBundleExecutable</key><string>SkillMini</string>
  <key>CFBundlePackageType</key><string>APPL</string>
  <key>CFBundleShortVersionString</key><string>${VERSION}</string>
  <key>CFBundleVersion</key><string>${BUILD}</string>
  <key>CFBundleIconFile</key><string>AppIcon</string>
  <key>NSAccentColorName</key><string>AccentColor</string>
  <key>LSMinimumSystemVersion</key><string>14.0</string>
  <key>NSHighResolutionCapable</key><true/>
  <key>SUFeedURL</key><string>${FEED_URL}</string>
  <key>SUPublicEDKey</key><string>${SPARKLE_KEY}</string>
  <key>SUEnableAutomaticChecks</key><true/>
  <key>SUScheduledCheckInterval</key><integer>86400</integer>
  <key>LSApplicationCategoryType</key><string>public.app-category.developer-tools</string>
</dict></plist>
PLIST
codesign --force --deep --sign - "$APP"
echo "==> 已生成 $APP（版本 $VERSION，构建号 $BUILD）"
