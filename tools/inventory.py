#!/usr/bin/env python3
"""盘点本机全部 skill，输出 data/inventory.json（供简介撰写与核对数量用）。"""
import os, json, hashlib, re, sys
H = os.path.expanduser('~')
out = []

def fm(path):
    try: t = open(path, encoding='utf-8', errors='ignore').read()
    except Exception: return {}, 0
    m = re.match(r'---\s*\n(.*?)\n---', t, re.S)
    d = {'_size': len(t.encode())}
    if m:
        body = m.group(1)
        n = re.search(r'^name:\s*(.+)$', body, re.M)
        if n: d['name'] = n.group(1).strip().strip('"\'')
        ds = re.search(r'^description:\s*(.*?)(?=^[A-Za-z_][\w-]*:|\Z)', body, re.S | re.M)
        if ds: d['description'] = re.sub(r'\s+', ' ', ds.group(1).strip().lstrip('|>-').strip()).strip('"\'')
    return d, d['_size']

def add(tool, source, d, enabled=True, plugin=None, managed=None, project=None):
    sk = os.path.join(d, 'SKILL.md')
    if not os.path.isfile(sk): return
    meta, size = fm(sk)
    real = os.path.realpath(d)
    out.append(dict(
        tool=tool, source=source, plugin=plugin, project=project,
        dirName=os.path.basename(d), name=meta.get('name') or os.path.basename(d),
        path=d, realPath=real, isSymlink=os.path.islink(d),
        enabled=enabled, managedBy=managed,
        descBytes=len((meta.get('description') or '').encode()), skillMdBytes=size,
        hash=hashlib.sha256(open(sk, 'rb').read()).hexdigest()[:16]))

def children(root):
    try: return sorted(c for c in os.listdir(root) if not c.startswith('.'))
    except Exception: return []

# arkcli 托管清单
managed = {}
for root in [H+'/.claude/skills', H+'/.agents/skills']:
    p = root + '/.arkcli-managed-skills.json'
    if os.path.isfile(p):
        j = json.load(open(p)); 
        for k in j.get('skills', {}): managed[k] = j.get('owner', 'arkcli')

for c in children(H+'/.claude/skills'):
    add('claude', 'personal', H+'/.claude/skills/'+c, managed=managed.get(c))
# Claude 插件
st = json.load(open(H+'/.claude/settings.json')).get('enabledPlugins', {})
ip = json.load(open(H+'/.claude/plugins/installed_plugins.json')).get('plugins', {})
for key, arr in ip.items():
    for inst in arr:
        sd = inst['installPath'] + '/skills'
        for c in children(sd):
            add('claude', 'plugin', sd+'/'+c, enabled=bool(st.get(key, False)), plugin=key)
# Codex
for c in children(H+'/.codex/skills'):
    add('codex', 'personal', H+'/.codex/skills/'+c)
for c in children(H+'/.codex/skills/.system'):
    add('codex', 'system', H+'/.codex/skills/.system/'+c)
for c in children(H+'/.agents/skills'):
    add('codex', 'agents', H+'/.agents/skills/'+c, managed=managed.get(c))
# Codex 插件：只收 config.toml 里登记过的
cfg = open(H+'/.codex/config.toml').read()
for m in re.finditer(r'^\[plugins\."([^"]+)"\]\s*\n(?:[^\[]*?)enabled\s*=\s*(true|false)', cfg, re.M):
    key, en = m.group(1), m.group(2) == 'true'
    name, market = key.split('@')
    base = f'{H}/.codex/plugins/cache/{market}/{name}'
    vers = sorted(children(base), key=lambda v: os.path.getmtime(base+'/'+v))
    if not vers: continue
    sd = base + '/' + vers[-1] + '/skills'
    for c in children(sd):
        add('codex', 'plugin', sd+'/'+c, enabled=en, plugin=key)

json.dump(out, open(os.path.join(os.path.dirname(__file__), '../data/inventory.json'), 'w'), ensure_ascii=False, indent=1)
from collections import Counter
print(len(out), '条;', Counter((o['tool'], o['source']) for o in out))
print('去重后名字数', len({o['name'] for o in out}))
