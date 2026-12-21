# Changelog / 更新日志

All notable changes to Skill Mini are listed here. Versions follow [Semantic Versioning](https://semver.org/).
Skill Mini 每个版本的主要变化都记在这里，版本号遵循语义化版本。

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

[0.2.0]: https://github.com/ai798-Lab/SkillMini/releases/tag/v0.2.0
[0.1.0]: https://github.com/ai798-Lab/SkillMini/releases/tag/v0.1.0
