// What only real keys, a mouse and fingers show of the town: walking and
// looking around, a click, a hit and a double press on somebody, the window he
// opens, and the thumb of a phone.
//   node tool/checks/walk.cjs
const assert = require('assert');

const {open} = require('../page.cjs');
const {openZip} = require('./support/zip.cjs');

const say = text => ({type: 'action', capability: 'animus:say', arguments: {text}});
const npc = (id, name, x, z, more = {}) => ({
  schemaVersion: 2, revision: 1, uuid: `00000000-0000-4000-8000-${String(1000 + id.length * 7 + id.charCodeAt(0)).padStart(12, '0')}`, id, group: '', name, type: 'minecraft:player',
  spawned: true, position: {world: 'world', x, y: 64, z, yaw: 0, pitch: 0}, ...more,
});
const files = {
  'Town/npcs/guard.json': npc('guard', 'Guard', 0.5, 0.5, {behaviors: ['town:talk']}),
  'Town/npcs/seller.json': npc('seller', 'Seller', 4.5, 0.5, {modules: {'animus:gui': {open: {kind: 'inventory', id: 'town:board'}}}}),
  'Town/behaviors/town/talk.json': {
    schemaVersion: 1, revision: 1, id: 'town:talk', entry: 'main',
    triggers: [{id: 'click', event: 'interaction'}, {id: 'hit', event: 'interaction', action: 'attack', routine: 'hit'}],
    routines: {main: {type: 'sequence', steps: [say('Good day')]}, hit: {type: 'sequence', steps: [say('Stop that')]}},
  },
  'Town/gui/inventories/town/board.json': {schemaVersion: 1, revision: 1, title: 'Board', resolution: '9x1', mask: ['#########'], keys: {'#': {type: 'decoration', icon: {type: 'item', item: 'minecraft:paper'}}}},
};

async function check({dark, width}) {
  const phone = width < 760, name = `${dark ? 'dark' : 'light'}, ${width} px`;
  const {browser, page, problems} = await open({dark, width, height: phone ? 844 : 900, coarse: phone});
  const stage = page.locator('[data-stage]');
  /** Where the name over [who] stands in the picture: its middle and its width. */
  const over = who => stage.evaluate((box, who) => {
    const found = JSON.parse(box.getAttribute('data-texts') || '[]').find(each => each.text === who && each.at);
    if (!found) return null;
    const area = box.getBoundingClientRect(), [left, top, right, bottom] = found.at;
    return {x: area.left + (left + right) / 2, y: area.top + (top + bottom) / 2, width: Math.abs(right - left)};
  }, who);
  const until = async (holds, what) => {
    for (let tries = 0; tries < 100; tries++) {
      if (await holds()) return;
      await page.waitForTimeout(100);
    }
    assert.fail(`${name}: ${what}`);
  };
  const settled = async who => {
    let last = null;
    await until(async () => {
      const now = await over(who), same = now && last && Math.abs(now.x - last.x) < 1 && Math.abs(now.width - last.width) < 1;
      last = now;
      return same;
    }, `${who} does not come to rest`);
    return last;
  };
  // A slow machine draws few pictures, so a key is down until its walk shows in one.
  const walks = (who, holds, what) => until(async () => {
    const now = await over(who);
    return now && holds(now.width);
  }, what);
  /** Below his name is his head. */
  const chest = spot => [spot.x, spot.y + spot.width * 1.6];
  try {
    const {'Town/npcs/seller.json': seller, ...alone} = files;
    await openZip(page, phone ? alone : files);
    if (phone) await page.getByRole('button', {name: /list/i}).first().click();
    await page.getByRole('link', {name: /^Town/}).click();
    await stage.waitFor();
    // The town begins before the last of two.
    const start = phone ? 'Guard' : 'Seller';
    const first = await settled(start);

    if (!phone) {
      await page.keyboard.down('KeyW');
      await walks(start, width => width > first.width * 1.2, 'W does not walk');
      await page.keyboard.up('KeyW');
      const near = await settled(start);

      await page.mouse.move(near.x, near.y + 200);
      await page.mouse.down();
      await page.mouse.move(near.x + 40, near.y + 200, {steps: 6});
      await page.mouse.up();
      const turned = await settled(start);
      assert(turned.x < near.x - 60, `${name}: a drag to the right does not look to the right: ${near.x}, ${turned.x}`);

      await page.getByRole('button', {name: 'Guard'}).click();
      await page.mouse.click(...chest(await settled('Guard')));
      await page.getByText('Good day').first().waitFor();
      const spot = await settled('Guard');
      await page.mouse.click(...chest(spot), {button: 'right'});
      await page.getByText('Stop that').first().waitFor();

      // A field has its letters for itself.
      const field = page.getByRole('textbox', {name: /^Name/});
      const before = await settled('Guard');
      await field.click();
      await page.keyboard.press('End');
      await page.keyboard.type('wwwd', {delay: 60});
      const after = await settled('Guardwwwd');
      assert(Math.abs(after.x - before.x) < 3, `${name}: typing walks`);
      await field.fill('Guard');
      await field.press('Enter');

      await page.getByRole('button', {name: 'All NPCs'}).click();
      await page.getByRole('button', {name: 'Seller'}).click();
      await page.mouse.click(...chest(await settled('Seller')));
      await page.locator('#town-window').waitFor();
      await page.keyboard.press('Escape');
      await page.locator('#town-window').waitFor({state: 'detached'});
      const again = await settled('Seller');
      await page.keyboard.down('KeyS');
      await walks('Seller', width => width < again.width * 0.95, 'the keys do not walk after a window has closed');
      await page.keyboard.up('KeyS');

      await page.getByRole('button', {name: 'All NPCs'}).click();
      await page.getByRole('button', {name: 'Guard'}).click();
      await page.mouse.dblclick(...chest(await settled('Guard')));
      await page.waitForFunction(() => /\/npc\/guard/.test(location.hash));
    } else {
      const area = await stage.boundingBox();
      const touch = await page.context().newCDPSession(page);
      const send = (type, points) => touch.send('Input.dispatchTouchEvent', {type, touchPoints: points.map(([x, y], id) => ({x, y, id}))});
      const thumb = [area.x + 80, area.y + area.height - 160];
      await send('touchStart', [thumb]);
      for (let step = 1; step <= 5; step++) await send('touchMove', [[thumb[0], thumb[1] - step * 10]]);
      await walks('Guard', width => width > first.width * 1.2, 'the thumb does not walk');
      await send('touchEnd', []);
      const near = await settled('Guard');
      const right = [area.x + area.width - 120, area.y + area.height - 200];
      await send('touchStart', [right]);
      for (let step = 1; step <= 5; step++) await send('touchMove', [[right[0] + step * 8, right[1]]]);
      await send('touchEnd', []);
      const turned = await settled('Guard');
      assert(turned.x < near.x - 20, `${name}: the right thumb does not look around`);
      await page.touchscreen.tap(...chest(turned));
      await page.getByText('Good day').first().waitFor();
      await touch.detach();
    }
    assert(await page.evaluate(() => document.documentElement.scrollWidth <= innerWidth), `${name}: the page is wider than the window`);
    assert.deepStrictEqual(problems, [], name);
    console.log(`walk: ${name}`);
  } catch (error) {
    if (process.env.SHOT) await page.screenshot({path: process.env.SHOT});
    throw error;
  } finally {
    await browser.close();
  }
}

(async () => {
  for (const look of [{dark: true, width: 1440}, {dark: false, width: 390}]) await check(look);
})().catch(error => {
  console.error(error);
  process.exitCode = 1;
});
