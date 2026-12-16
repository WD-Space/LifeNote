import asyncio
from playwright.async_api import async_playwright

APPS = [
    ("weekend-decider", "https://weekend-decider.app.workbuddy.host/?sharecode=C34T6FKM2Q"),
    ("linktrack",       "https://link-track-95177.app.workbuddy.host/?sharecode=7U5VVC7AS6"),
    ("shortvideofetch", "https://short-video-fetch.app.workbuddy.host/?sharecode=MOWAPCVJGR"),
    ("ai-sha",          "https://aisha-game.app.workbuddy.host/?sharecode=EXX4RV5IB3"),
]

async def main():
    async with async_playwright() as p:
        b = await p.chromium.launch()
        for name, url in APPS:
            pg = await b.new_page(viewport={"width": 860, "height": 1147})
            try:
                await pg.goto(url, wait_until="networkidle", timeout=45000)
            except Exception:
                await pg.wait_for_timeout(6000)
            await pg.wait_for_timeout(3000)
            await pg.screenshot(path=f"e2e/recap_{name}.png", full_page=True)
            h = await pg.evaluate("document.body.scrollHeight")
            print(name, "height:", h)
            await pg.close()
        await b.close()

asyncio.run(main())
