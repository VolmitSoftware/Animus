// The page before the program is there and right after: a way out when the
// program does not load, one ground from the first frame on, nothing wider
// than the window, no console line. Hosted and from disk.
const assert = require('assert');

const {open} = require('../page.cjs');

const program = /\/main\.client\.dart\.js$/;

/** The color that fills the window under everything else. */
const ground = page => page.evaluate(() => {
  let color = null;
  for (let box = document.elementFromPoint(innerWidth / 2, innerHeight / 4); box; box = box.parentElement) {
    const {width, height} = box.getBoundingClientRect(), own = getComputedStyle(box).backgroundColor;
    if (own !== 'rgba(0, 0, 0, 0)' && width >= innerWidth && height >= innerHeight) color ??= own;
  }
  return color;
});

async function check({hosted, dark, width}) {
  const name = `${hosted ? 'hosted' : 'from disk'}, ${dark ? 'dark' : 'light'}, ${width} px`;
  const coarse = width < 760;
  const {browser, context, page, problems} = await open({hosted, dark, width, coarse});
  try {
    await context.route(program, route => route.abort());
    await page.reload();
    await page.getByText('The editor did not load.').waitFor();
    const before = await ground(page);
    const reload = page.getByRole('button', {name: 'Reload', exact: true});
    const {height} = await reload.boundingBox();
    assert(height >= (coarse ? 44 : 28), `${name}: Reload is ${height} px high`);

    await context.unroute(program);
    problems.length = 0;
    await reload.click();
    await page.locator('#loading').waitFor({state: 'detached'});
    assert.strictEqual(await ground(page), before, `${name}: the ground changed`);
    assert(await page.evaluate(() => document.documentElement.scrollWidth <= innerWidth), `${name}: the page is wider than the window`);
    assert.deepStrictEqual(problems, [], name);
    console.log(`starts: ${name}`);
  } finally {
    await browser.close();
  }
}

(async () => {
  for (const hosted of [true, false]) {
    for (const dark of [true, false]) {
      for (const width of [1440, 390]) await check({hosted, dark, width});
    }
  }
})().catch(error => {
  console.error(error);
  process.exitCode = 1;
});
