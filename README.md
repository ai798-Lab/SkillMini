# Skill Mini

**A free Mac app to manage the skills of every AI tool you use, and health-check Claude Code and Codex. Local-first.**

[Website](https://skillmini.cc) · [中文说明](README.zh-CN.md)

![Checkup](docs/screenshots/checkup.png)

The more skills you install, the more of the model's context their descriptions eat up, and the more they overlap. Skill Mini shows you everything you have in one window, tells you what to clean up, and lets you do it in one click — using the official on/off switches, without touching the skill files.

## Features

![All skills](docs/screenshots/skills.png)


- **Every AI tool**: finds skills from Claude Code, Codex, Antigravity, Cursor, Trae, Gemini CLI, Kimi, Qoder and more, then searches in the background for tools it doesn't know yet. Browse by tool, or switch between Mine, Bundled and All. Identical copies in several tools show as one row. Skills bundled with a tool are read-only.
- **Checkup** (the first page): a total score for Claude Code and Codex (Clean / Crowded / Overloaded / Maxed out) and why points were lost. One card each for Claude Code, Codex and Antigravity shows how full it is and how many skills are left out, unused or duplicated. "Fix these first" lists up to four things worth doing and the points each adds, and you can see what changed since last time. Open a tool for the full list, each with a reason: fix it in one click or ignore it. Antigravity is scored on its own and doesn't count toward the total. Other tools are only checked for duplicates and long descriptions, and are not scored.
- **All skills**: an intro card for each skill (what it does, what it produces, how to call it, dependencies, source), plus usage counts (last 90 days / all time / last used). Sort by usage to find the ones you never call.
- **Turn on / off** (Claude Code and Codex) with the official switches, files untouched:
  - Claude Code: `skillOverrides` in `~/.claude/settings.json`
  - Codex: `[[skills.config]] enabled = false` in `~/.codex/config.toml`
  - Plugin skills switch with their plugin (`enabledPlugins` / `[plugins."x"]`).
- **Search settings**: optional deep search of Documents, Desktop, Downloads and iCloud Drive (off by default), your own folders, and a list of ignored locations with reasons.
- **Delete** to Skill Mini's own recycle bin, restorable for 30 days. Symlinked skills only lose the link.
- **Menu bar**: click the icon to find a skill and switch it on or off, or see your score and what to fix first. The app stays there when you close the window and opens at login; both can be turned off in Settings.
- **Undo** after every action.
- **Install** from a GitHub URL, a local folder, `.zip` or `.skill`. Before installing it checks for duplicates, description length and name clashes.
- **16 languages**: English, 简体中文, 繁體中文, 日本語, 한국어, Español, Français, Deutsch, Italiano, Português (Brasil), Русский, Türkçe, العربية, ไทย, Tiếng Việt, Bahasa Indonesia.

Config files are backed up to `~/Library/Application Support/SkillMini/` before any change.

## Requirements

- macOS 14 or later
- Xcode command line tools (Swift 5.10+) to build from source

## Build

```bash
swift test
```

```bash
./scripts/build.sh
```

```bash
open "dist/Skill Mini.app"
```

Try every button on a fake home folder, without touching your real skills:

```bash
open --env SKILLMINI_HOME=/tmp/skillmini-sandbox "dist/Skill Mini.app"
```

## Project layout

| Path | What it is |
|---|---|
| `Sources/SkillMiniCore/` | Core: scanning, switches, recycle bin, undo, installer, checkup rules |
| `Sources/SkillMini/` | SwiftUI interface |
| `intros/*.md` | Intro cards for popular public skills (Markdown is the source); writing guide in `intros/简介写法.md` |
| `data/overlaps.json` | Hand-curated groups of overlapping skills |
| `loc/*.json` | UI strings for the 16 languages |
| `tools/` | Helper scripts (usage counting, inventory, localization) |
| `Tests/` | Sandbox tests on a fake home folder |

Set `SKILLMINI_DATA_DIR` to the repo folder while developing to see edits to `intros/` without rebuilding.

## Known limits

- Claude Code keeps session logs for about 50 days, so "last 90 days" for Claude covers only that window.
- Codex has no dedicated invocation log; usage is counted from reads of `SKILL.md`, which can run high for plugins that load every turn.
- Context budget is an estimate: about 8,000 characters for Claude Code; 2% of the model's context for Codex, or about 2,000 tokens if the model is unknown.
- Plugins Codex installed from the cloud are counted and shown, but can only be turned off in Codex itself.
- Skills that come with Claude desktop accounts (such as `design:` or `anthropic-skills:`) are managed by the account, so they are shown read-only.
- Intro cards are written in Chinese for now (60 popular public skills). Skills without a card show their own description.

## Privacy

No account, no analytics, no telemetry. It only goes online to `git clone` skills you install from GitHub and to check for updates (can be turned off). See [PRIVACY.md](PRIVACY.md).

## License

[MIT](LICENSE) © 2026 ai798 Lab
