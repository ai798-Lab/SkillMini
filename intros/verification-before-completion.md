---
name: verification-before-completion
sourceHash: 2befe7fc55bcadaa
type: 通用方法型
origin: 插件自带
---
## 一句话
逼 AI 在说「做完了」之前先跑命令验证

## 解决什么问题
- AI 经常没跑测试就说「已修好」「测试通过」
- 提交代码、开 PR 前想确保真有证据
- 子代理汇报成功，但实际可能没改对

## 产出什么
不产出文件；改变 AI 行为：每次宣布完成都附上刚跑过的验证结果

## 怎么叫它
- 一般自动生效，AI 要宣布完成、提交代码前触发
- 「先验证再说完成」

## 依赖
无（来自 superpowers 插件）
