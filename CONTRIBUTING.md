# Contributing / 参与贡献

Thanks for helping with Skill Mini. Bug reports, translations and small focused pull requests are all welcome.
感谢参与 Skill Mini。欢迎报 bug、改翻译、提小而专注的 PR。

## Report a problem / 反馈问题

Open an issue: https://github.com/ai798-Lab/SkillMini/issues
Please include your macOS version, the Skill Mini version (Settings → About), what you did and what you expected.
Don't paste private skill contents or conversation logs.
请写上 macOS 版本、Skill Mini 版本（设置 → 关于）、你做了什么、期望看到什么。不要贴私人 skill 内容或对话记录。

## Build from source / 从源码构建

Requirements: macOS 14+, Xcode 16 or the Swift 6 toolchain.

```bash
swift build                     # debug build
swift test                      # unit tests
./scripts/build.sh 0.2.0        # assemble dist/Skill Mini.app (ad-hoc signed)
```

Builds from source can't update themselves; "Check for Updates" opens the Releases page instead.
自己构建的版本不会自动更新，「检查更新」会打开下载页。

To try the app without touching your real skills, point it at a sandbox folder:
想不碰真实 skill 试用，可以指定一个沙盒目录：

```bash
SKILLMINI_HOME=/tmp/skillmini-sandbox open -n "dist/Skill Mini.app"
```

## Translations / 翻译

UI text lives in `loc/<language>.json`. Keys are the Simplified Chinese source strings; `loc/_source.json` lists every key with where it's used.
界面文字在 `loc/<语言>.json`，键是简体中文原文；`loc/_source.json` 列出每条文字用在哪里。

- Keep placeholders (`%@`, `%1$@`) and `⟦ ⟧` highlight markers exactly as they are.
- "Skill" stays in English with a capital S in every language.
- Plural forms use `key|one`, `key|few`, … per CLDR rules.
- After editing, run `python3 tools/l10n/extract.py` (if you changed Swift strings) and `python3 tools/l10n/check.py`. It must report 0 errors.

See `tools/l10n/` for the scripts. New languages need an entry in `Sources/SkillMiniCore/Loc.swift` and `scripts/build.sh`.

## Pull requests / 提交 PR

- One change per PR; describe what changed and how you tested it (screenshots for UI changes).
- `swift test` and `tools/l10n/check.py` must pass.
- New UI text goes through `L("…")` and needs translations for all languages (or a note asking for help).
- Skill Mini is local-first: no analytics, no telemetry, no new network calls without a clear reason in the PR.
- Anything that disables or removes skills must stay undoable.

By contributing you agree your work is released under the MIT License.
提交即表示你同意以 MIT 许可证发布你的贡献。
