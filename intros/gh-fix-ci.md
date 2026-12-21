---
name: gh-fix-ci
sourceHash: 7621a3560d788fb2
type: 外部工具接入型
origin: 插件自带
---
## 一句话
排查并修复 GitHub PR 上没通过的自动检查

## 解决什么问题
- PR 页面上 GitHub Actions 检查一片红，不知道哪里出错
- 想快速拿到失败日志的关键片段和原因

## 产出什么
失败检查清单、日志片段和修复方案；你同意后再改代码并复查

## 怎么叫它
- 「PR 的 CI 挂了帮我看看」
- 「修一下 GitHub Actions 失败」

## 依赖
GitHub CLI（gh）已登录，含 repo 和 workflow 权限；Codex 的 GitHub 插件
