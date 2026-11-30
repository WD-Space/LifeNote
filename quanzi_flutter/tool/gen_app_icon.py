#!/usr/bin/env python3
"""生成 Quanzi macOS 壳 AppIcon.icns 的 1024 主图。
设计：Big Sur 风格圆角矩形 + 品牌橙渐变(#FF7A45→#F2541B) + 白色「圈」环 + 中心圆点。
"""
from PIL import Image, ImageDraw

S = 1024
img = Image.new("RGBA", (S, S), (0, 0, 0, 0))

# ---- 圆角矩形底板（Big Sur：约 824×824 居中，圆角 ~185）----
M = 100          # 边距
R = 185          # 圆角半径
box = (M, M, S - M, S - M)

# 垂直渐变：品牌橙 上浅下深
top = (0xFF, 0x7A, 0x45)
bot = (0xF2, 0x54, 0x1B)
grad = Image.new("RGBA", (S, S))
gp = grad.load()
h0, h1 = box[1], box[3]
for y in range(S):
    t = min(max((y - h0) / (h1 - h0), 0.0), 1.0)
    c = tuple(round(a + (b - a) * t) for a, b in zip(top, bot))
    for_row = (c[0], c[1], c[2], 255)
    d = ImageDraw.Draw(grad)
    d.line([(0, y), (S, y)], fill=for_row)

mask = Image.new("L", (S, 0), 0)
mask = Image.new("L", (S, S), 0)
ImageDraw.Draw(mask).rounded_rectangle(box, radius=R, fill=255)
img.paste(grad, (0, 0), mask)

# ---- 白色「圈」环 + 中心圆点 ----
d = ImageDraw.Draw(img)
cx, cy = S // 2, S // 2
ring_r = 238      # 环半径（中径）
stroke = 58
d.ellipse((cx - ring_r, cy - ring_r, cx + ring_r, cy + ring_r),
          outline=(255, 255, 255, 255), width=stroke)
dot_r = 86
d.ellipse((cx - dot_r, cy - dot_r, cx + dot_r, cy + dot_r),
          fill=(255, 255, 255, 255))

img.save(__file__.replace("gen_app_icon.py", "app_icon_1024.png"))
print("OK -> app_icon_1024.png")
