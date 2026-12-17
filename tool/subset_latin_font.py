#!/usr/bin/env python3
"""裁剪 Roboto 为拉丁子集，本地托管，避免运行时去 fonts.gstatic.com 拉字体。

中文由 CJKFont 负责，Roboto 只需要覆盖 ASCII / 西文标点 / 常用符号，
三档字重（400/500/700）加起来约 90KB。
用法：
  .venv-font/bin/python tool/subset_latin_font.py
"""

import os
import shutil
import sys
from pathlib import Path

from fontTools import subset
from fontTools.ttLib import TTFont

ROOT = Path(__file__).resolve().parent.parent
# Flutter SDK 自带的 Roboto（随 SDK 分发，OFL 授权）。
# 优先使用 FLUTTER_ROOT，其次工作区内升级后的 SDK，最后回退到系统 PATH。
flutter_root = os.environ.get("FLUTTER_ROOT") or str(ROOT / ".tools/flutter")
if not Path(flutter_root, "bin/cache/artifacts/material_fonts").exists():
    flutter_root = str(ROOT / ".tools/flutter")
SDK_FONTS = Path(
    flutter_root, "bin/cache/artifacts/material_fonts"
)
OUT = ROOT / "assets/fonts"

WEIGHTS = {
    "Roboto-Regular.ttf": "Roboto-Regular.ttf",
    "Roboto-Medium.ttf": "Roboto-Medium.ttf",
    "Roboto-Bold.ttf": "Roboto-Bold.ttf",
}

RANGES = [
    (0x20, 0x7E),      # ASCII
    (0xA0, 0xFF),      # Latin-1
    (0x2000, 0x206F),  # 通用标点
    (0x20A0, 0x20BF),  # 货币符号
    (0x2100, 0x214F),  # 类字母符号
    (0x2190, 0x21FF),  # 箭头
    (0x2200, 0x22FF),  # 数学符号
    (0x25A0, 0x25FF),  # 几何图形
]


def main() -> int:
    if not SDK_FONTS.exists():
        print(f"找不到 SDK 字体目录：{SDK_FONTS}", file=sys.stderr)
        return 1
    if not (OUT / "CJKFont_LICENSE.txt").exists():
        # 记录 Roboto 的授权来源，便于后续合规检查
        lic = SDK_FONTS / "Roboto_LICENSE.txt"
        if lic.exists():
            shutil.copy(lic, OUT / "Roboto_LICENSE.txt")

    for src_name, dst_name in WEIGHTS.items():
        src = SDK_FONTS / src_name
        if not src.exists():
            print(f"缺少 {src_name}", file=sys.stderr)
            return 1
        keep = set()
        for lo, hi in RANGES:
            keep.update(range(lo, hi + 1))
        f0 = TTFont(src, lazy=True)
        cmap = set()
        for t in f0["cmap"].tables:
            cmap |= set(t.cmap.keys())
        f0.close()
        keep = sorted(cp for cp in keep if cp in cmap)

        opts = subset.Options()
        opts.layout_features = ["*"]
        opts.name_IDs = ["*"]
        opts.name_legacy = True
        opts.notdef_outline = True
        opts.hinting = False
        opts.drop_tables += ["DSIG", "hdmx", "LTSH", "VDMX"]
        f = subset.load_font(str(src), opts)
        s = subset.Subsetter(options=opts)
        s.populate(unicodes=keep)
        s.subset(f)
        dst = OUT / dst_name
        subset.save_font(f, str(dst), opts)
        f.close()
        print(f"{dst_name}: {src.stat().st_size//1024}KB → {dst.stat().st_size//1024}KB")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
