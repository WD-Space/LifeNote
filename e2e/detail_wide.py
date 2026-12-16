import asyncio
from playwright.async_api import async_playwright

BASE = "http://127.0.0.1:8765"

async def main():
    async with async_playwright() as p:
        b = await p.chromium.launch()
        pg = await b.new_page(viewport={"width": 1440, "height": 900})
        await pg.goto(BASE + "/?skip=1", wait_until="networkidle")
        await pg.wait_for_timeout(4000)
        # 点击「AI杀」卡片（瀑布流第一列）
        await pg.mouse.click(278, 270)
        await pg.wait_for_timeout(5000)
        await pg.screenshot(path="e2e/detail_wide_app.png")
        await pg.mouse.wheel(0, 800)
        await pg.wait_for_timeout(2500)
        await pg.screenshot(path="e2e/detail_wide_app_scrolled.png")
        await b.close()

asyncio.run(main())
