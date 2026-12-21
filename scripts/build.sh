#!/bin/zsh
# 构建 Skill Mini.app：release 编译 → 组装 .app → 带上简介卡和统计脚本 → ad-hoc 签名
set -euo pipefail
cd "$(dirname "$0")/.."
VERSION="${1:-0.1.0}"
APP="dist/Skill Mini.app"
swift build -c release
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources/SkillMiniData/data" "$APP/Contents/Resources/SkillMiniData/tools"
cp .build/release/SkillMini "$APP/Contents/MacOS/SkillMini"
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
  <key>CFBundleVersion</key><string>1</string>
  <key>CFBundleIconFile</key><string>AppIcon</string>
  <key>NSAccentColorName</key><string>AccentColor</string>
  <key>LSMinimumSystemVersion</key><string>14.0</string>
  <key>NSHighResolutionCapable</key><true/>
  <key>LSApplicationCategoryType</key><string>public.app-category.developer-tools</string>
</dict></plist>
PLIST
codesign --force --deep --sign - "$APP"
echo "==> 已生成 $APP"
