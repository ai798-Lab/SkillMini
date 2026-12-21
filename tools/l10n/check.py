"""检查译文：键齐不齐、占位符对不对、品牌词和数字有没有丢、复数变体合不合法。
用法：python3 tools/l10n/check.py [语言…]   不写就检查 loc/ 下全部。"""
import json, re, sys, glob, os
os.chdir(os.path.join(os.path.dirname(__file__), '..', '..'))
src = json.load(open('loc/_source.json'))
PLURAL = {'en': ['one'], 'de': ['one'], 'it': ['one'], 'es': ['one'], 'tr': ['one'], 'fr': ['one'], 'pt-BR': ['one'],
          'ru': ['one', 'few', 'many'], 'ar': ['zero', 'one', 'two', 'few', 'many']}
BRANDS = ['Claude Code', 'Codex', 'Skill Mini', 'ai798 Lab', 'SKILL.md', 'GitHub', 'AI', 'python3', 'settings.json', 'config.toml', '⌘']
CJK = re.compile(r'[\u4e00-\u9fff]')

def ph(s):
    """占位符签名：数量 + 是否都是 %@；%1$@ 这类换序写法按编号算"""
    pos = re.findall(r'%(\d+)\$@', s)
    plain = len(re.findall(r'%(?!\d+\$)(?!%)@', s.replace('%%', '')))
    return (len(pos) + plain, sorted(pos))

def check(lang):
    path = f'loc/{lang}.json'
    t = json.load(open(path))
    errs, warns = [], []
    allowed_var = PLURAL.get(lang, [])
    for k in src:
        if k not in t: errs.append(f'缺键：{k}'); continue
        v = t[k]
        if not v.strip() and k.strip(): errs.append(f'空译文：{k}')
        n_src = ph(k)[0]; n_dst, pos = ph(v)
        if n_src != n_dst: errs.append(f'占位符数量不对（{n_src}→{n_dst}）：{k} ⇒ {v}')
        if pos and sorted(set(pos)) != [str(i) for i in range(1, n_src + 1)]: errs.append(f'换序占位符编号不完整：{v}')
        if pos and ph(v)[0] != len(pos): errs.append(f'换序与普通占位符混用：{v}')
        if k.count('⟦') != v.count('⟦') or k.count('⟧') != v.count('⟧'): errs.append(f'高亮标记 ⟦⟧ 不匹配：{v}')
        if lang not in ('zh-Hant', 'ja') and CJK.search(v): errs.append(f'残留中文：{k} ⇒ {v}')
        for b in BRANDS:
            local_ai = {'es': 'IA', 'fr': 'IA', 'it': 'IA', 'pt-BR': 'IA', 'de': 'KI', 'ru': 'ИИ', 'tr': 'yapay zek', 'ar': 'الذكاء'}
            if b == 'AI' and lang in local_ai and local_ai[lang] in v: continue
            if b in k and b not in v: warns.append(f'品牌词 {b} 丢了：{k} ⇒ {v}')
        for num in re.findall(r'\d[\d,]*', k):
            digits = num.replace(',', '')
            if digits not in re.sub(r'[,.\s\u00a0\u202f\u066c]', '', v) and lang not in ('ar',):
                warns.append(f'数字 {num} 没出现：{k} ⇒ {v}')
        if re.search(r'(?<![A-Za-z/.])skills?(?![A-Za-z./_])', v): warns.append(f'skill 没大写：{v}')
    for k in t:
        if k in src: continue
        base, _, cat = k.rpartition('|')
        if not base or base not in src: errs.append(f'多余的键：{k}')
        elif cat not in allowed_var: errs.append(f'{lang} 不该有复数类别 {cat}：{k}')
        elif ph(t[k])[0] != ph(base)[0]: errs.append(f'复数变体占位符数量不对：{k} ⇒ {t[k]}')
    return errs, warns

langs = sys.argv[1:] or sorted(os.path.basename(p)[:-5] for p in glob.glob('loc/*.json') if not os.path.basename(p).startswith('_'))
bad = 0
for l in langs:
    e, w = check(l)
    bad += len(e)
    print(f'== {l}: {len(e)} 错误, {len(w)} 提醒')
    for x in e[:40]: print('  ✗', x)
    for x in w[:15]: print('  ·', x)
sys.exit(1 if bad else 0)
