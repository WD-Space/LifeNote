"""验证发布页小红书细节：空状态大卡片 + 智能标题 + 预览双 tab。"""
import asyncio
from playwright.async_api import async_playwright

BASE = "http://127.0.0.1:8765/?skip=1&demo=1"


async def main():
    async with async_playwright() as p:
        b = await p.chromium.launch()
        pg = await b.new_page(viewport={"width": 1440, "height": 900})
        await pg.goto(BASE, wait_until="networkidle")
        await pg.wait_for_timeout(3500)
        await pg.mouse.click(1275, 27)  # 顶栏发布笔记
        await pg.wait_for_timeout(2500)
        await pg.screenshot(path="e2e/publish_xhs_empty.png")
        # 切到封面预览 tab（右侧预览区顶部第二个 tab）
        await pg.mouse.click(1010, 118)
        await pg.wait_for_timeout(600)
        await pg.screenshot(path="e2e/publish_xhs_cover_tab.png")
        await b.close()


asyncio.run(main())
