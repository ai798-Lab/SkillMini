# Skill Mini

**免费的 Mac 小工具：管理你所有 AI 工具里的 skill，给 Claude Code 和 Codex 做体检。数据只在本机。**

[官网](https://skillmini.cc/zh/) · [English](README.md)

![体检](docs/screenshots/checkup-zh.png)

skill 装得越多，描述占掉的上下文越多，功能也越容易重复。Skill Mini 把你装的所有 skill 放在一个窗口里，告诉你哪些该清理，一键处理。停用走官方开关，不动 skill 文件。

## 能做什么

![全部 Skill](docs/screenshots/skills-zh.png)


- **所有 AI 工具**：找出 Claude Code、Codex、Antigravity、Cursor、Trae、Gemini CLI、Kimi、Qoder 等工具里的 skill，再在后台补查没登记过的工具。可以按工具看，也可以切「我装的 / 工具自带 / 全部」。装在多个工具里的同一个 skill 合并成一行。工具自带的只能看。
- **体检**（打开就是这一页）：先给 Claude Code 和 Codex 的总分（清爽 / 有点挤 / 超载 / 爆仓），写明为什么扣分。Claude Code、Codex、Antigravity 各一张卡，看占了多少位置、几个放不下、几个没用过、几组重复。「先处理这几个」最多列四件最值得做的事和各能涨几分，还能看到和上次比的变化。点进某个工具看完整清单，每条写清理由，可以一键处理，也可以忽略。Antigravity 单独打分，不算进总分。其他工具只查重复和描述太长，不打分。
- **全部 Skill**：每个 skill 一张简介卡（做什么、产出什么、怎么叫它、依赖、来源），加上调用次数（近 90 天 / 历史 / 最近一次）。按次数排序，一眼看出哪些从来不用。
- **停用 / 启用**（Claude Code 和 Codex）：用官方开关，文件不动。
  - Claude Code：`~/.claude/settings.json` 里的 `skillOverrides`
  - Codex：`~/.codex/config.toml` 里加 `[[skills.config]] enabled = false`
  - 插件里的 skill 跟着插件一起开关（`enabledPlugins` / `[plugins."x"]`）。
- **查找设置**：可选的深度查找（文稿、桌面、下载、iCloud 云盘，默认关闭）、手动添加文件夹、已忽略的位置和原因。
- **删除**：放进 Skill Mini 自己的回收站，30 天内可以恢复。快捷方式类 skill 只删链接，真身不动。
- **菜单栏**：点图标就能找 skill 直接开关，看总分和先处理的事。关掉窗口后留在菜单栏，默认开机启动，两样都能在设置里关掉。
- **撤销**：每次操作后都能撤销。
- **安装**：支持 GitHub 地址、本地文件夹、`.zip`、`.skill`。装之前先查重复、描述长度和同名冲突。
- **16 种语言**：简体中文、繁體中文、English、日本語、한국어、Español、Français、Deutsch、Italiano、Português (Brasil)、Русский、Türkçe、العربية、ไทย、Tiếng Việt、Bahasa Indonesia。

改动配置前，会先把原文件备份到 `~/Library/Application Support/SkillMini/`。

## 运行要求

- macOS 14 及以上
- 从源码构建需要 Xcode 命令行工具（Swift 5.10+）

## 构建

```bash
swift test
```

```bash
./scripts/build.sh
```

```bash
open "dist/Skill Mini.app"
```

用假目录试所有按钮，不碰真实 skill：

```bash
open --env SKILLMINI_HOME=/tmp/skillmini-sandbox "dist/Skill Mini.app"
```

## 目录

| 位置 | 是什么 |
|---|---|
| `Sources/SkillMiniCore/` | 核心：扫描、开关、回收站、撤销、安装、体检规则 |
| `Sources/SkillMini/` | 界面（SwiftUI） |
| `intros/*.md` | 常见公开 skill 的简介卡（Markdown 是源文件）；写法见 `intros/简介写法.md` |
| `data/overlaps.json` | 人工整理的「功能重叠」组 |
| `loc/*.json` | 16 种语言的界面文字 |
| `tools/` | 辅助脚本（调用次数、盘点、多语言） |
| `Tests/` | 沙盒测试（假 home 目录） |

开发时把环境变量 `SKILLMINI_DATA_DIR` 指向仓库目录，改 `intros/` 不用重新打包就能看到。

## 已知限制

- Claude Code 的对话记录只保留约 50 天，所以 Claude 的「近 90 天」实际只覆盖这段时间。
- Codex 没有专门的调用记录，次数按「模型读取 SKILL.md」算；有些插件每轮都会读，次数偏高。
- 上下文额度是估算值：Claude Code 按约 8,000 字符算；Codex 按模型上下文的 2% 算，不知道是哪个模型时按约 2,000 token。
- Codex 从云端装的插件会计数和显示，但只能在 Codex 里停用。
- Claude 桌面版账号自带的插件（`design:`、`anthropic-skills:` 这类）由账号管理，在这里只能看。
- 简介卡目前只有中文，覆盖 60 个常见的公开 skill；没有简介卡的 skill 显示它自带的描述。

## 隐私

不用注册，没有统计，没有遥测。只在两种情况下联网：从 GitHub 安装 skill 时的 `git clone`，以及检查更新（可在设置里关掉）。详见 [PRIVACY.md](PRIVACY.md)（英文）。

## 许可证

[MIT](LICENSE) © 2026 ai798 Lab
