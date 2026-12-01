"""验证发布页：媒体区前置 + 话题紧贴正文（宽屏/窄屏）。"""
import asyncio
from playwright.async_api import async_playwright

BASE = "http://127.0.0.1:8765/?demo=1&skip=1"


async def shot(pg, path, publish_btn):
    await pg.goto(BASE, wait_until="networkidle")
    await pg.wait_for_timeout(3500)
    await pg.mouse.click(*publish_btn)
    await pg.wait_for_timeout(2500)
    # 标题 + 正文
    vp = pg.viewport_size
    title_y = 306 if vp["width"] >= 900 else 260
    body_y = title_y + 55
    await pg.mouse.click(int(vp["width"] * 0.34 if vp["width"] >= 900 else 30), title_y)
    await pg.keyboard.type("周末逛书店")
    await pg.mouse.click(int(vp["width"] * 0.34 if vp["width"] >= 900 else 30), body_y)
    await pg.keyboard.type("分享一家藏在巷子里的书店")
    await pg.wait_for_timeout(1200)
    await pg.screenshot(path=path)
    print("saved", path)


async def main():
    async with async_playwright() as p:
        b = await p.chromium.launch()
        wide = await b.new_page(viewport={"width": 1440, "height": 900})
        await shot(wide, "e2e/publish_topics_wide.png", (1275, 27))
        await wide.close()
        mob = await b.new_page(viewport={"width": 390, "height": 844})
        await shot(mob, "e2e/publish_topics_mobile.png", (195, 775))
        await mob.close()
        await b.close()


asyncio.run(main())
