"""抽出代码里全部 L("…") 文案，写成 loc/_source.json：键 → 出现位置和那一行代码（给翻译看上下文）。"""
import sys, glob, json, re, os
sys.path.insert(0, os.path.dirname(__file__))
from swiftstr import scan

def keys(root='Sources'):
    out = {}
    for f in sorted(glob.glob(root + '/*/*.swift')):
        s = open(f).read()
        for a, b, t, interp in scan(s):
            if s[max(0, a-2):a] != 'L(' or interp: continue
            key = json.loads(t)  # Swift 与 JSON 的转义在这里够用
            line = s.count('\n', 0, a) + 1
            code = s.split('\n')[line-1].strip()
            e = out.setdefault(key, {'where': [], 'code': []})
            e['where'].append(f'{f.split("/")[-1]}:{line}')
            if len(e['code']) < 2: e['code'].append(code[:220])
    return out

RULES = [  # (代码里出现的写法, 类别, 给翻译的长度要求)
    (('SideItem(',), 'sidebar', '侧栏菜单项：宽约 120pt，英文 ≤ 14 字符'),
    (('SegKeys', 'Chip(', 'LCDTag(', 'MonoLabel(', 'splitCell(', 'unit', 'Readout', 'KeyHint', 'CatKey', 'title:'), 'label', '短标签/按键文字：越短越好，英文尽量 ≤ 16 字符，可以意译缩短'),
    (('Button(', 'Toggle(', 'Picker('), 'button', '按钮：动词开头，英文尽量 ≤ 24 字符'),
    (('.help(', 'InfoTip', 'popover'), 'tooltip', '悬停说明：长度不限，口语化讲清楚'),
    (('accessibilityLabel', 'accessibilityValue'), 'voiceover', '读屏文字：不显示，读起来通顺即可'),
    (('fail(', 'toast', 'SkillError', 'result ='), 'status', '底部提示条：一行显示，英文尽量 ≤ 90 字符，超出会被中间省略'),
    (('.alert(',), 'alert', '确认弹窗：标题写清动作和对象'),
]
def kind(code):
    for pats, k, note in RULES:
        if any(p in code for p in pats): return k, note
    return 'text', '正文：可以换行，长度适中'

if __name__ == '__main__':
    k = keys()
    for key, e in k.items():
        e['kind'], e['note'] = kind(' '.join(e['code']))
    json.dump(k, open('loc/_source.json', 'w'), ensure_ascii=False, indent=1)
    print(len(k), 'keys,', sum(1 for x in k if '%@' in x or '%1$@' in x), 'with placeholders')
