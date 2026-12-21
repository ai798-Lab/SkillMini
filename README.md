# Skill Mini

**A free Mac app to manage and health-check your Claude Code and Codex skills. Local-first.**

[中文说明](README.zh-CN.md)

![Checkup](docs/screenshots/checkup.png)

The more skills you install, the more of the model's context their descriptions eat up, and the more they overlap. Skill Mini shows you everything you have in one window, tells you what to clean up, and lets you do it in one click — using the official on/off switches, without touching the skill files.

## Features

![All skills](docs/screenshots/skills.png)


- **Checkup** (the first page): how many skills you have, how much context their descriptions take, and a grade (Clean / Crowded / Overloaded / Maxed out). Suggestions in four groups — safe to remove, duplicates, descriptions too long, worth keeping — each with a reason. Fix it in one click or ignore it.
- **All skills**: an intro card for each skill (what it does, what it produces, how to call it, dependencies, source), plus usage counts (last 90 days / all time / last used). Sort by usage to find the ones you never call.
- **Turn on / off** with the official switches, files untouched:
  - Claude Code: `skillOverrides` in `~/.claude/settings.json`
  - Codex: `[[skills.config]] enabled = false` in `~/.codex/config.toml`
  - Plugin skills switch with their plugin (`enabledPlugins` / `[plugins."x"]`).
- **Delete** to Skill Mini's own recycle bin, restorable for 30 days. Symlinked skills only lose the link.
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
- Context budget is an estimate (about 8,000 characters for both tools).
- Skills that come with Claude desktop accounts (such as `design:` or `anthropic-skills:`) are managed by the account and not shown.
- Intro cards are written in Chinese for now (60 popular public skills). Skills without a card show their own description.

## Privacy

No account, no analytics, no telemetry. It only goes online to `git clone` skills you install from GitHub and to check for updates (can be turned off). See [PRIVACY.md](PRIVACY.md).

## License

[MIT](LICENSE) © 2026 ai798 Lab
