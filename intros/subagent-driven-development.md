---
name: subagent-driven-development
sourceHash: 8dde5589ee083fb4
type: 通用方法型
origin: 插件自带
---
## 一句话
按实施计划派子代理逐个做任务，每做完一个就评审

## 解决什么问题
- 手上有一份拆好的开发计划，任务之间比较独立，想一口气做完
- 想每个任务都由干净上下文的子代理实现，做完马上查规格和代码质量
- 长任务怕对话压缩后忘了进度，需要一份台账记录做到哪

## 产出什么
按计划逐个完成并提交的代码改动、每个任务的评审结论、进度台账和最终整体代码评审

## 怎么叫它
- 「按这个计划用子代理执行」
- 「subagent-driven development」
- 「把实施计划跑完」

## 依赖
代码仓库和 git；能派子代理的环境；配合 superpowers 插件里的 using-git-worktrees、finishing-a-development-branch 等技能
