import { chromium } from '@playwright/test';

const browser = await chromium.launch();
const page = await browser.newPage({ viewport: { width: 1280, height: 1000 } });
page.on('console', m => { if (m.type()==='error') console.log('CONSOLE ERROR:', m.text()); });
await page.goto('http://100.78.238.89/admin/images', { waitUntil: 'domcontentloaded', timeout: 60000 });
await page.waitForTimeout(4000);
const info = await page.evaluate(() => {
  const cards = [...document.querySelectorAll('[data-testid^="photo-card-"]')];
  const imgs = [...document.querySelectorAll('[data-testid="photo-thumb"]')];
  const sample = imgs.slice(0, 200).map(i => ({
    src: i.getAttribute('src'),
    natural: [i.naturalWidth, i.naturalHeight],
    box: [Math.round(i.getBoundingClientRect().width), Math.round(i.getBoundingClientRect().height)],
    complete: i.complete,
  }));
  const grid = document.querySelector('.grid');
  return {
    title: document.title,
    h1: document.querySelector('h1')?.textContent,
    countText: [...document.querySelectorAll('h2')].map(h=>h.textContent),
    cardCount: cards.length,
    imgCount: imgs.length,
    gridClass: grid?.className,
    gridCols: grid ? getComputedStyle(grid).gridTemplateColumns : null,
    sample: sample.slice(0, 24),
  };
});
console.log(JSON.stringify(info, null, 2));
await page.screenshot({ path: '/tmp/admin-images.png', fullPage: false });
await browser.close();
