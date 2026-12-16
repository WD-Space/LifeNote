import asyncio
from playwright.async_api import async_playwright

BASE = "http://127.0.0.1:8765/?demo=1&skip=1"

async def shot(pg, path, btn):
    await pg.goto(BASE, wait_until="networkidle")
    await pg.wait_for_timeout(3500)
    await pg.mouse.click(*btn)
    await pg.wait_for_timeout(3000)
    await pg.screenshot(path=path)

async def main():
    async with async_playwright() as p:
        b = await p.chromium.launch()
        wide = await b.new_page(viewport={"width": 1440, "height": 900})
        await shot(wide, "e2e/publish_dual_wide.png", (1275, 27))
        await wide.close()
        mob = await b.new_page(viewport={"width": 390, "height": 844})
        await shot(mob, "e2e/publish_single_mobile.png", (195, 775))
        await mob.close()
        await b.close()

asyncio.run(main())
