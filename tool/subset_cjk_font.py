#!/usr/bin/env python3
"""把 22MB 的全量 CJK 字体裁剪成 Web 可用的子集。

保留范围：
  1. lib/ 下所有 Dart 源码里出现过的非 ASCII 字符（保证界面文案 100% 有字形）
  2. GB2312 全部汉字（6763 字，覆盖现代简体中文 99.9% 以上）
  3. ASCII + 常用中英文标点、全角符号、数学/货币符号

不保留：生僻字（GB18030 扩展区）、少数民族文字、日韩文字等。
用法：
  .venv-font/bin/python tool/subset_cjk_font.py
"""

import re
import sys
import unicodedata
from pathlib import Path

from fontTools import subset
from fontTools.ttLib import TTFont

ROOT = Path(__file__).resolve().parent.parent
SRC = ROOT / "tool/fonts/ArialUnicode.full.ttf"
DST = ROOT / "assets/fonts/ArialUnicode.ttf"

# —— 1. 源码里用到的字符 ——
def chars_from_source() -> set:
    out = set()
    for p in (ROOT / "lib").rglob("*.dart"):
        for ch in p.read_text(encoding="utf-8", errors="ignore"):
            if ord(ch) > 0x7F:
                out.add(ch)
    return out


# —— 2. GB2312 汉字 ——
def gb2312_chars() -> set:
    out = set()
    for hi in range(0xB0, 0xF8):
        for lo in range(0xA1, 0xFF):
            try:
                ch = bytes([hi, lo]).decode("gb2312")
            except UnicodeDecodeError:
                continue
            out.add(ch)
    return out


# —— 3. 基础符号区 ——
EXTRA_RANGES = [
    (0x20, 0x7E),    # ASCII 可见字符
    (0x00A0, 0x00FF),  # Latin-1 补充（°±×÷ 等）
    (0x2000, 0x206F),  # 常用标点：—…“”‘’
    (0x2190, 0x21FF),  # 箭头
    (0x2200, 0x22FF),  # 数学运算符
    (0x2460, 0x24FF),  # ①②③
    (0x2500, 0x257F),  # 制表符
    (0x25A0, 0x25FF),  # 几何图形（●■▲）
    (0x2600, 0x26FF),  # 杂项符号（★☆☀☁）
    (0x2700, 0x27BF),  # 勾与星（✓✗）
    (0x3000, 0x303F),  # CJK 符号和标点（、。《》「」）
    (0xFF00, 0xFFEF),  # 全角字符
]


def verify(path) -> list:
    """生成后自检：每个保留码位都要落到真实且非空的字形上。

    两类问题会让中文在浏览器里渲染成豆腐块（.notdef 方框）：
    1. GSUB 把码位重映射到已被裁剪掉的字形（异体/竖排特性最常见）；
    2. 字形本身被裁成空轮廓。
    """
    problems: list = []
    f = TTFont(str(path), lazy=False)
    order = set(f.getGlyphOrder())
    cmap = f.getBestCmap()
    glyf = f["glyf"] if "glyf" in f else None

    single = {}
    if "GSUB" in f:
        for lookup in f["GSUB"].table.LookupList.Lookup:
            if lookup.LookupType != 1:
                continue
            for st in lookup.SubTable:
                mapping = getattr(st, "mapping", None)
                if mapping:
                    single.update(mapping)

    for cp, gname in cmap.items():
        # 空白与控制类字符本来就没有轮廓，不算问题
        cat = unicodedata.category(chr(cp))
        nm = unicodedata.name(chr(cp), "")
        if cat in ("Zs", "Zl", "Zp", "Cf", "Cc", "Mn", "Me"):
            continue
        if "FILLER" in nm or "SPACE" in nm or nm.startswith("BLANK"):
            continue
        final = single.get(gname, gname)
        if final not in order:
            problems.append(f"U+{cp:04X} ({gname}) → {final}：重映射目标字形缺失")
        elif glyf is not None and glyf[final].numberOfContours == 0:
            problems.append(f"U+{cp:04X} ({gname}) → {final}：字形为空轮廓")
    f.close()
    return problems


def main() -> int:
    if not SRC.exists():
        print(f"源字体不存在：{SRC}", file=sys.stderr)
        return 1

    text = set()
    text |= chars_from_source()
    text |= gb2312_chars()
    for lo, hi in EXTRA_RANGES:
        for cp in range(lo, hi + 1):
            text.add(chr(cp))

    # 只保留字体里真实存在的字符，避免空映射
    font = TTFont(SRC, lazy=True)
    cmap = set()
    for table in font["cmap"].tables:
        cmap |= set(table.cmap.keys())
    keep = sorted(cp for cp in (ord(c) for c in text) if cp in cmap)
    missing = [c for c in chars_from_source() if ord(c) not in cmap]
    font.close()

    print(f"源码用字 {len(chars_from_source())} 个，字体缺失 {len(missing)} 个")
    if missing:
        print("  缺失示例：" + "".join(sorted(missing)[:30]))

    opts = subset.Options()
    # 只保留不会把字形指向「异体/竖排」字形的特性。
    # Arial Unicode 的 salt/smpl/trad/vert 会把常用汉字（如「圈」）重映射到
    # 没有 Unicode 映射的异体字形；子集化裁掉这些目标字形后，CanvasKit 查表
    # 命中空字形 → 渲染成豆腐块（.notdef）。中文场景保留 kern/liga 等即可。
    opts.layout_features = [
        "kern", "liga", "clig", "calt", "ccmp", "rlig", "mark", "mkmk",
    ]
    opts.name_IDs = ["*"]
    opts.name_legacy = True
    opts.notdef_outline = True
    opts.recalc_bounds = True
    opts.desubroutinize = True        # 去掉 CFF 子程序，提高浏览器解析兼容性
    # 去掉 TrueType 点阵微调指令：Skia(CanvasKit) 渲染走抗锯齿，
    # 保留 hinting 只会让字体从 2.6MB 涨到 6.1MB，对观感几乎没有影响。
    opts.hinting = False
    opts.drop_tables += ["DSIG", "hdmx", "LTSH", "VDMX"]

    f = subset.load_font(str(SRC), opts)
    subsetter = subset.Subsetter(options=opts)
    subsetter.populate(unicodes=keep)
    subsetter.subset(f)
    subset.save_font(f, str(DST), opts)
    f.close()

    problems = verify(DST)
    if problems:
        print("字体自检未通过：", file=sys.stderr)
        for p in problems[:20]:
            print("  " + p, file=sys.stderr)
        return 2

    before = SRC.stat().st_size
    after = DST.stat().st_size
    print(f"保留码位 {len(keep)} 个")
    print(f"字体体积：{before/1048576:.1f} MB → {after/1048576:.1f} MB "
          f"（{(1 - after/before) * 100:.0f}% 缩减）")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
