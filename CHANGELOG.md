# Changelog / 更新日志

All notable changes to Skill Mini are listed here. Versions follow [Semantic Versioning](https://semver.org/).
Skill Mini 每个版本的主要变化都记在这里，版本号遵循语义化版本。

## [0.3.3] - 2026-12-23

### Changed / 变化
- Codex scores now follow how Codex really builds its skill list: recent versions show the AI only names and locations, and the budget is 2% of your model's context, counted in tokens. Your score may change.
  Codex 的分数改按它真实的清单规则算：新版只给 AI 看名字和位置，额度是模型上下文的 2%，按 token 计。你的分数可能会变。
- "Since last time" starts over once, because scores under the old and new rules can't be compared.
  「和上次比」会重新开始记一次，新旧规则的分数不能直接比。
- A skill and the shortcuts pointing to it no longer count as duplicates. If you use shortcuts, your score may go up.
  原文件和指向它的快捷方式不再算重复。用快捷方式的人，分数可能变高。

### Fixed / 修复
- Turning off a Claude Code skill now works when its folder name differs from its skill name. Before, Skill Mini showed it as off while Claude still loaded it. Those skills will show as on again; turn them off once more.
  文件夹名和 Skill 名不同的 Claude Code Skill，现在能真正停用。以前 Skill Mini 显示已停用，Claude 却照样加载。这些 Skill 会重新显示为启用，需要再停用一次。
- When two Claude Code skills share a name, you can now turn off just one of them, as long as their folder names differ.
  两个同名的 Claude Code Skill，只要文件夹名不同，就能只停用其中一个。
- Skills are no longer called "never used" before usage has been counted.
  还没统计过调用次数时，不再说 Skill「没用过」。
- Before you remove an original that shortcuts point to, Skill Mini tells you how many will stop working. If your whole skills folder is a shortcut, skills in it can only be turned off, not removed.
  移走原文件前，会告诉你有几个快捷方式会失效。整个 skills 目录是快捷方式时，里面的 Skill 只能停用，不能移走。
- Plugins that Codex installed from the cloud are now counted. They are view-only here; turn them off in Codex.
  Codex 从云端装的插件现在会算进来。这些在 Skill Mini 里只能看，要停用请到 Codex 里操作。

## [0.3.2] - 2026-12-22

### Added / 新增
- Skill Mini now stays in the menu bar. Click the icon to find a Skill and switch it on or off, see your score and what to fix first, or open the main window.
  Skill Mini 常驻菜单栏：点图标就能找 Skill 直接开关，看分数和先处理的事，或者打开主窗口。
- Closing the window keeps it in the menu bar and hides the Dock icon. It opens at login by default. Both can be turned off in Settings.
  关掉窗口后留在菜单栏，Dock 图标收起；默认开机启动。两样都能在设置里关掉。

## [0.3.1] - 2026-12-22

### Added / 新增
- Checkup now shows why you lost points, how full each tool is, how many skills are left out, unused or duplicated, and what changed since last time.
  体检首页写明为什么扣分，每个工具占了多少、几个放不下、几个没用过、几组重复，以及和上次比的变化。
- "Fix these first": up to four things worth doing, with the points each one adds. Click to go straight there.
  「先处理这几个」：最多列四件最值得做的事，写明各能涨几分，点一下直接跳过去。
- Antigravity gets its own score, based on the 20,000-token limit in its official docs. It doesn't count toward the total.
  Antigravity 单独打分，额度按官方文档的 20,000 token 算，不算进总分。

### Fixed / 修复
- Content no longer covers the top bar when you scroll the Checkup page.
  体检页往下滚时，内容不再盖住顶栏。

## [0.3.0] - 2026-12-22

### Added / 新增
- Finds skills from every AI tool on your Mac, not just Claude Code and Codex: Antigravity, Cursor, Trae, Gemini CLI, Kimi, Qoder and more. A quick scan runs first, then a background search picks up tools it doesn't know yet.
  找出这台 Mac 上所有 AI 工具的 Skill，不只是 Claude Code 和 Codex：Antigravity、Cursor、Trae、Gemini CLI、Kimi、Qoder 等。先快扫，再在后台补查没登记过的工具。
- Tools in the sidebar, and three views: Mine, Bundled, All. Bundled skills are read-only. Identical copies in several tools are merged into one row you can expand.
  侧栏按工具查看；分「我装的 / 工具自带 / 全部」三档。自带的只能看。同一个 Skill 装在多个工具里时合并成一行，可展开看每一份。
- Settings › Search: optional deep search of Documents, Desktop, Downloads and iCloud Drive (off by default), add your own folders, and a list of every ignored location with the reason.
  设置 › 查找：可选的深度查找（默认关闭，查文稿、桌面、下载、iCloud 云盘）、手动添加文件夹、已忽略的位置及原因。

### Changed / 改进
- Checkup now opens with the combined score and one score each for Claude Code and Codex. Other tools are only checked for duplicates and long descriptions, stay folded into one line, and are not scored.
  体检首页先给合并总分和 Claude Code、Codex 两个分项。其他工具只查重复和描述太长，不打分，默认收成一行。
- Deleting a skill that several tools share now names every tool affected.
  删除多个工具共用的 Skill 前，会列出受影响的工具。

## [0.2.1] - 2026-12-21

### Added / 新增
- A Settings button at the bottom of the sidebar, so you don't need the menu or ⌘, to find settings.
  侧栏底部加了「设置」入口，不用靠菜单或 ⌘, 也能打开设置。
- Appearance setting in Settings › General: Use System Appearance (default), Light or Dark. Remembered across launches and applied to every window right away.
  设置 › 通用里加了「外观」：跟随系统外观（默认）、浅色、深色。重启后保持，切换后所有窗口马上生效。

### Changed / 改进
- "Rescan" always shows its label, not just an icon; "Install" now reads "Install Skill".
  「重新扫描」窄窗口下也带文字，不再只有一个图标；「安装」改成「安装 Skill」，说清装的是什么。
- Updates are now signed with a key used only by Skill Mini (previously shared with another app). 0.2.0 users update as usual; this release is still signed with the old key so they can install it.
  更新改用 Skill Mini 专用的签名密钥（之前和另一个 App 共用）。0.2.0 的用户照常更新：这一版仍用旧钥签名，保证能装上。

### Fixed / 修复
- Score deduction tips and ⓘ popovers were hard to read (white text on a light popover). They now follow the app's light/dark appearance with enough contrast.
  体检分数的扣分说明和 ⓘ 浮层字看不清（浅色浮层上压白字），现在跟随 App 深浅色，字和底对比清楚。
- "Install and Relaunch" no longer stalls when a sheet (privacy note, install panel, confirmation) is open; open sheets are closed first.
  弹窗（隐私说明、安装面板、确认框）开着时点「安装并重启」不再卡住，会先收起弹窗再重启。

## [0.2.0] - 2026-12-21

### Added / 新增
- Automatic updates via Sparkle. Skill Mini checks GitHub once a day and asks before installing anything. Turn it off in Settings.
  自动更新：每天到 GitHub 看一次有没有新版，装不装由你决定，可在设置里关掉。
- Settings window (⌘,): language, update checks, and an About page with version, website, GitHub, changelog, license and feedback links.
  设置窗口（⌘,）：语言、检查更新，以及关于页（版本号、官网、GitHub、更新日志、许可证、反馈入口）。
- First-launch privacy note: which folders are read, that nothing is uploaded, that removed skills go to the recycle bin, and that actions can be undone.
  第一次打开时的隐私说明：会读哪些目录、数据不上传、删除先进回收站、操作可以撤销。
- CHANGELOG.md and CONTRIBUTING.md.

### Changed / 改进
- Build numbers now increase with every version (needed for update checks).
  构建号随版本号递增（自动更新靠它判断新旧）。
- Narrow layouts in some languages: the health deduction row and the usage readout no longer get cut off.
  部分语言在窄窗口下的显示：体检扣分行、调用次数读数不再被截断。

### Fixed / 修复
- Trigger phrases no longer show doubled quotation marks.
  触发词不再出现两层引号。

## [0.1.0] - 2026-12-21

First public release: a free Mac app to manage and health-check your Claude Code and Codex skills. Local-first, no account, no telemetry. Interface in 16 languages.
首个公开版本：免费的 Mac 小工具，管理和体检你的 Claude Code、Codex skill。数据只在本机，不用登录，没有统计。界面支持 16 种语言。

[Unreleased]: https://github.com/ai798-Lab/SkillMini/compare/v0.2.1...HEAD
[0.2.1]: https://github.com/ai798-Lab/SkillMini/releases/tag/v0.2.1
[0.2.0]: https://github.com/ai798-Lab/SkillMini/releases/tag/v0.2.0
[0.1.0]: https://github.com/ai798-Lab/SkillMini/releases/tag/v0.1.0
