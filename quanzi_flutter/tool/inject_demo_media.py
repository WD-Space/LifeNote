#!/usr/bin/env python3
"""给 seed 笔记注入本地演示媒体（桌面图片/视频），仅用于验证拼贴与时长角标。

用法：
  python3 tool/inject_demo_media.py
前置：先把真实媒体复制进 web/media/（见脚本内 SOURCES）。
不改线上云端数据，只改 lib/bridge/seed_data.dart 的 kSeed JSON。
"""
import json
import pathlib
import re

ROOT = pathlib.Path(__file__).resolve().parent.parent
SEED = ROOT / 'lib/bridge/seed_data.dart'

# 目标文件名 -> 桌面源（存在才复制，避免换机器时脚本失败）
SOURCES = {
    'desk-food.jpg': pathlib.Path.home() / 'Desktop/IMG_9975.JPG',
    'desk-city1.png': pathlib.Path.home() / 'Desktop/img_v3_0217d_d81cf107-7a64-41fa-be11-a1de979db7cg.png',
    'desk-city2.png': pathlib.Path.home() / 'Desktop/img_v3_02181_950a85c4-eb73-44aa-9ffa-2cb198362f6g.png',
    'desk-city3.png': pathlib.Path.home() / 'Desktop/img_v3_02181_efe7574c-f2fc-46c0-8c57-1ed2bc97bd6g.png',
    'desk-clip.mp4': pathlib.Path.home() / 'Desktop/lv_0_20230413102522.mp4',
}

INJECT = {
    'n1': ['desk-food.jpg', 'desk-city1.png', 'desk-city2.png', 'desk-city3.png'],
    'n2': ['desk-city2.png', 'desk-city3.png'],
    'n3': ['desk-clip.mp4'],
    'n4': ['desk-city3.png', 'desk-city1.png'],
    'n5': ['desk-food.jpg'],
    'n7': ['desk-clip.mp4'],
    'n8': ['desk-city3.png', 'desk-food.jpg'],
}


def main():
    media_dir = ROOT / 'web/media'
    media_dir.mkdir(parents=True, exist_ok=True)
    for name, src in SOURCES.items():
        dst = media_dir / name
        if src.exists() and not dst.exists():
            dst.write_bytes(src.read_bytes())

    text = SEED.read_text(encoding='utf-8')
    m = re.search(r"const String kSeed = r'''\n(.*?)\n''';", text, re.S)
    if not m:
        raise SystemExit('seed 包装未匹配')
    data = json.loads(m.group(1))
    hit = 0
    for note in data['notes']:
        files = INJECT.get(note['id'])
        if not files:
            continue
        urls = ['media/' + f for f in files]
        note['cover_url'] = urls[0]
        note['media_urls'] = urls
        hit += 1
    if hit != len(INJECT):
        raise SystemExit(f'只命中 {hit}/{len(INJECT)} 条笔记')
    out = json.dumps(data, ensure_ascii=False, separators=(',', ':'))
    SEED.write_text(
        '/// 自动生成的种子数据（由 rust_core 的 dump_seed 导出），禁止手改。\n'
        '/// 重新生成：cd rust_core && cargo run --bin dump_seed /tmp/seed.json 后用脚本包装。\n'
        '/// 本地演示媒体由 tool/inject_demo_media.py 注入（桌面图片/视频，仅 seed）。\n'
        "const String kSeed = r'''\n" + out + "\n''';\n",
        encoding='utf-8',
    )
    print(f'注入完成：{hit} 条笔记，媒体文件在 web/media/')


if __name__ == '__main__':
    main()
