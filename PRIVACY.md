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

The only network access is `git clone` from github.com, and only when you install a skill from a GitHub URL. Nothing else leaves your Mac.

## Contact

Open an issue on GitHub.
