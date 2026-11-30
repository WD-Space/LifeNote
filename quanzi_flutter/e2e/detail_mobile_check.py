import asyncio
from playwright.async_api import async_playwright

BASE = "http://127.0.0.1:8765"

async def main():
    async with async_playwright() as p:
        b = await p.chromium.launch()
        # 手机端复核：详情页预览窗在窄屏下是否正常
        pg = await b.new_page(viewport={"width": 390, "height": 844})
        await pg.goto(BASE + "/?skip=1", wait_until="networkidle")
        await pg.wait_for_timeout(4000)
        await pg.mouse.click(120, 250)  # 第一列卡片
        await pg.wait_for_timeout(5000)
        await pg.screenshot(path="e2e/detail_mobile_check.png")
        await b.close()

asyncio.run(main())
