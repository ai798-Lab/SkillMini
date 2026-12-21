#!/usr/bin/env python3
"""生成 App 图标的 SVG 源文件（E 方案「小机器脸」：米白机身、黑屏里一双橙色扫描线眼睛、出声孔和一颗橙色按钮）。
用法：python3 scripts/make_icon.py && swift scripts/render_icon.swift
SVG 是源文件，Resources/AppIcon.icns 是导出物，改图标改这里再重新导出。
"""
import math

def squircle(x=100, y=100, w=824, h=824, n=5.0, steps=240):
    """苹果式连续圆角（超椭圆近似）"""
    cx, cy, a, b = x + w / 2, y + h / 2, w / 2, h / 2
    pts = []
    for i in range(steps):
        t = 2 * math.pi * i / steps
        c, s = math.cos(t), math.sin(t)
        px = cx + a * math.copysign(abs(c) ** (2 / n), c)
        py = cy + b * math.copysign(abs(s) ** (2 / n), s)
        pts.append(f"{px:.1f},{py:.1f}")
    return "M" + " L".join(pts) + " Z"


SQ = squircle()


def doc(defs, body):
    return f"""<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 1024 1024" width="1024" height="1024">
<defs>
<clipPath id="sq"><path d="{SQ}"/></clipPath>
<filter id="drop" x="-10%" y="-10%" width="120%" height="130%"><feDropShadow dx="0" dy="12" stdDeviation="14" flood-color="#000" flood-opacity=".28"/></filter>
<filter id="soft" x="-30%" y="-30%" width="160%" height="180%"><feDropShadow dx="0" dy="10" stdDeviation="9" flood-color="#000" flood-opacity=".38"/></filter>
<linearGradient id="sheen" x1="0" y1="0" x2="0" y2="1"><stop offset="0" stop-color="#fff" stop-opacity=".22"/><stop offset=".45" stop-color="#fff" stop-opacity="0"/></linearGradient>
<linearGradient id="inshade" x1="0" y1="0" x2="0" y2="1"><stop offset="0" stop-color="#000" stop-opacity=".55"/><stop offset="1" stop-color="#000" stop-opacity="0"/></linearGradient>
{defs}
</defs>
{body}
</svg>"""


def shell(fill_id, edge="#fff", edge_op=0.35):
    """主体就是图标本身：一层，不再套底座"""
    return f"""<g filter="url(#drop)"><path d="{SQ}" fill="url(#{fill_id})"/></g>
<g clip-path="url(#sq)"><rect x="100" y="100" width="824" height="420" fill="url(#sheen)"/>
<path d="{SQ}" fill="none" stroke="{edge}" stroke-opacity="{edge_op}" stroke-width="6"/>
<path d="{SQ}" fill="none" stroke="#000" stroke-opacity=".18" stroke-width="2"/></g>"""


# ---------------- E 小机器脸 ----------------
def E():
    defs = """<linearGradient id="bodyE" x1="0" y1="0" x2="0" y2="1"><stop offset="0" stop-color="#F4F0E7"/><stop offset="1" stop-color="#D5CEBF"/></linearGradient>
<linearGradient id="scr" x1="0" y1="0" x2="0" y2="1"><stop offset="0" stop-color="#1A1B20"/><stop offset="1" stop-color="#08080A"/></linearGradient>
<linearGradient id="btn" x1="0" y1="0" x2="0" y2="1"><stop offset="0" stop-color="#FF9A4E"/><stop offset="1" stop-color="#EC5A16"/></linearGradient>
<filter id="glow" x="-50%" y="-50%" width="200%" height="200%"><feGaussianBlur stdDeviation="16"/></filter>"""
    b = shell("bodyE", edge_op=0.8)
    b += '<rect x="164" y="186" width="696" height="500" rx="120" fill="#B9B2A4"/>'
    b += '<rect x="176" y="198" width="672" height="476" rx="110" fill="url(#scr)"/>'
    b += '<rect x="176" y="198" width="672" height="60" rx="110" fill="#fff" opacity=".05"/>'
    for ex in (382, 642):
        w, h = 118, 196
        x0, y0 = ex - w / 2, 436 - h / 2
        b += f'<rect x="{x0-4}" y="{y0-4}" width="{w+8}" height="{h+8}" rx="60" fill="#FF7A1F" opacity=".6" filter="url(#glow)"/>'
        b += f'<rect x="{x0}" y="{y0}" width="{w}" height="{h}" rx="{w/2}" fill="#FF9440"/>'
        for k in range(1, 14):
            b += f'<rect x="{x0}" y="{y0+k*14}" width="{w}" height="4" fill="#0B0B0D" opacity=".35"/>'
        b += f'<rect x="{x0+22}" y="{y0+22}" width="26" height="44" rx="13" fill="#FFE2C4" opacity=".9"/>'
    # 出声孔 + 按钮
    for r in range(3):
        for c in range(5):
            x, y = 262 + c * 46, 738 + r * 44
            b += f'<circle cx="{x}" cy="{y}" r="13" fill="#F4F0E7"/><circle cx="{x}" cy="{y-1.5}" r="12" fill="#3A3733"/>'
    b += '<g filter="url(#soft)"><circle cx="730" cy="790" r="58" fill="#B0440F"/></g>'
    b += '<circle cx="730" cy="778" r="58" fill="url(#btn)"/>'
    b += '<circle cx="730" cy="778" r="56" fill="none" stroke="#fff" stroke-opacity=".55" stroke-width="3"/>'
    return doc(defs, b)



