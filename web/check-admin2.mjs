import { chromium } from '@playwright/test';
const browser = await chromium.launch();
const page = await browser.newPage({ viewport: { width: 1280, height: 1000 } });
await page.goto('http://100.78.238.89/admin/images', {
	waitUntil: 'domcontentloaded',
	timeout: 60000
});
await page.waitForTimeout(6000);
const info = await page.evaluate(() => {
	const imgs = [...document.querySelectorAll('[data-testid="photo-thumb"]')];
	let portrait = 0,
		landscape = 0,
		square = 0,
		unknown = 0;
	for (const i of imgs) {
		if (!i.naturalWidth) {
			unknown++;
			continue;
		}
		const r = i.naturalWidth / i.naturalHeight;
		if (r < 1) portrait++;
		else if (r > 1) landscape++;
		else square++;
	}
	const grid = document.querySelector('.grid');
	return {
		h1: document.querySelector('h1')?.textContent,
		headings: [...document.querySelectorAll('h2')].map((h) => h.textContent?.trim()),
		cardCount: document.querySelectorAll('[data-testid^="photo-card-"]').length,
		imgCount: imgs.length,
		portrait,
		landscape,
		square,
		unknown,
		gridClass: grid?.className,
		gridCols: grid ? getComputedStyle(grid).gridTemplateColumns : null,
		firstBox: imgs[0]
			? [
					Math.round(imgs[0].getBoundingClientRect().width),
					Math.round(imgs[0].getBoundingClientRect().height)
				]
			: null
	};
});
console.log(JSON.stringify(info, null, 2));
await page.screenshot({ path: '/tmp/admin-images.png' });
await browser.close();
