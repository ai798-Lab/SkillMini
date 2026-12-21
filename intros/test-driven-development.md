---
name: test-driven-development
sourceHash: 64b03fce4aee5a97
type: 通用方法型
origin: 插件自带
---
## 一句话
要求 AI 写代码前先写会失败的测试

## 解决什么问题
- AI 写完功能才补测试，测试形同虚设
- 修 bug 后同样的问题又冒出来
- 想让 AI 写出的代码有可靠的自动测试兜底

## 产出什么
不产出独立文件；AI 按「先写失败测试、再写最少代码、再整理」的顺序写代码和测试

## 怎么叫它
- 一般自动生效，开始写新功能或修 bug 时触发
- 「用 TDD 来做」

## 依赖
项目要有可运行的测试工具（如 npm test、pytest）；来自 superpowers 插件
