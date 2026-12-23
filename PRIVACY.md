# Privacy

Skill Mini is local-first. It has no account, no analytics and no telemetry.

## What it reads

- Your skill folders: `~/.claude/skills`, `~/.codex/skills`, `~/.agents/skills`, plugin skill folders, and project-level skill folders it finds.
- Skill folders of other AI tools (Antigravity, Cursor, Trae, Gemini CLI and so on). To find tools it doesn't know, it looks through folder names in the hidden folders of your home folder, `~/Library/Application Support` and installed apps, and opens only the `SKILL.md` files it finds there. The list of locations is cached in `~/Library/Application Support/SkillMini/discovery.json`.
- Documents, Desktop, Downloads and iCloud Drive, only if you turn on Deep Search in Settings. It is off by default and needs Full Disk Access, which you grant yourself.
- Folders you add yourself in Settings.
- Skill on/off settings: `~/.claude/settings.json` and `~/.codex/config.toml`.
- The model's context size, to estimate Codex's skill list budget: `~/.codex/models_cache.json`.
- Which Codex versions you used recently: only the version number at the start of the last few days' session logs in `~/.codex/sessions` (or the most recent one if there are none).
- Usage counts: local Claude Code and Codex session logs (`~/.claude/projects`, `~/.codex/sessions`, `~/.codex/archived_sessions`). It only looks for skill invocations and keeps **skill names and counts**. The counts are cached in `~/Library/Application Support/SkillMini/usage.json`. Conversation content is not stored or sent anywhere.

## What it writes

- `~/.claude/settings.json` / `~/.codex/config.toml`, only when you turn a skill on or off. The original file is backed up first to `~/Library/Application Support/SkillMini/`.
- Deleted skills go to a recycle bin in `~/Library/Application Support/SkillMini/` and can be restored for 30 days.
- Checkup history, for the "Since last time" comparison: date, score, how many skills are left out, and the locations of your skills (last 60 changes), in `~/Library/Application Support/SkillMini/health-history.json`.
- New skills you install go to `~/.claude/skills` or `~/.agents/skills`.
- A macOS login item, so Skill Mini opens in the menu bar when you log in. It is on by default; turn it off in the welcome screen, in the menu bar panel the first time it opens, or in Settings.

## Network

Skill Mini goes online in only two cases:

- `git clone` from github.com, when you install a skill from a GitHub URL.
- Update checks: once a day (or when you click "Check for Updates") it downloads `appcast.xml` from the latest GitHub Release, via the [Sparkle](https://sparkle-project.org) framework. The request carries the app version in its user agent and nothing else; system profiling is off. You can turn automatic checks off in Settings.

Your skills, settings and conversation logs never leave your Mac.

## Contact

Open an issue on GitHub.
