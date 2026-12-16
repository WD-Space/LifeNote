import asyncio
from playwright.async_api import async_playwright

URL = "https://2117573896260444160.app.workbuddy.host/?sharecode=GWQTTDIO2P&skip=1"

async def main():
    async with async_playwright() as p:
        b = await p.chromium.launch()
        pg = await b.new_page(viewport={"width": 1440, "height": 900})
        await pg.goto(URL, wait_until="networkidle")
        await pg.wait_for_timeout(6000)
        await pg.mouse.click(278, 270)  # 「AI杀」卡片
        await pg.wait_for_timeout(6000)
        await pg.screenshot(path="e2e/detail_live_app.png")
        await b.close()

asyncio.run(main())
