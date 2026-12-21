# Privacy

Skill Mini is local-first. It has no account, no analytics and no telemetry.

## What it reads

- Your skill folders: `~/.claude/skills`, `~/.codex/skills`, `~/.agents/skills`, plugin skill folders, and project-level skill folders it finds.
- Skill on/off settings: `~/.claude/settings.json` and `~/.codex/config.toml`.
- Usage counts: local Claude Code and Codex session logs (`~/.claude/projects`, `~/.codex/sessions`, `~/.codex/archived_sessions`). It only looks for skill invocations and keeps **skill names and counts**. The counts are cached in `~/Library/Application Support/SkillMini/usage.json`. Conversation content is not stored or sent anywhere.

## What it writes

- `~/.claude/settings.json` / `~/.codex/config.toml`, only when you turn a skill on or off. The original file is backed up first to `~/Library/Application Support/SkillMini/`.
- Deleted skills go to a recycle bin in `~/Library/Application Support/SkillMini/` and can be restored for 30 days.
- New skills you install go to `~/.claude/skills` or `~/.agents/skills`.

## Network

Skill Mini goes online in only two cases:

- `git clone` from github.com, when you install a skill from a GitHub URL.
- Update checks: once a day (or when you click "Check for Updates") it downloads `appcast.xml` from the latest GitHub Release, via the [Sparkle](https://sparkle-project.org) framework. The request carries the app version in its user agent and nothing else; system profiling is off. You can turn automatic checks off in Settings.

Your skills, settings and conversation logs never leave your Mac.

## Contact

Open an issue on GitHub.
