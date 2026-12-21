"""Swift 字符串字面量扫描：找出顶层的 "..." （含插值嵌套），供抽取多语言文案用。"""
import re
CJK = re.compile(r'[\u4e00-\u9fff]')

def scan(src):
    """返回 [(start, end, text, has_interp)]，start/end 含引号。跳过注释和三引号字符串。"""
    out = []; i = 0; n = len(src)
    while i < n:
        c = src[i]
        if src.startswith('//', i):
            j = src.find('\n', i); i = n if j < 0 else j; continue
        if src.startswith('/*', i):
            j = src.find('*/', i); i = n if j < 0 else j + 2; continue
        if src.startswith('"""', i):
            j = src.find('"""', i + 3); i = n if j < 0 else j + 3; continue
        if c == '"':
            end, interp = parse_str(src, i)
            out.append((i, end, src[i:end], interp)); i = end; continue
        i += 1
    return out

def parse_str(src, i):
    """i 指向开引号，返回 (结束位置, 是否有插值)"""
    j = i + 1; interp = False
    while j < len(src):
        c = src[j]
        if c == '\\':
            if src[j+1] == '(':
                interp = True; j = skip_interp(src, j + 2); continue
            j += 2; continue
        if c == '"': return j + 1, interp
        if c == '\n': return j, interp
        j += 1
    return j, interp

def skip_interp(src, j):
    depth = 1
    while j < len(src) and depth:
        c = src[j]
        if c == '"':
            j, _ = parse_str(src, j); continue
        if c == '(': depth += 1
        elif c == ')': depth -= 1
        j += 1
    return j
