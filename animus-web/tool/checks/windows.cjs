// What only a pointer and a real layout show of the windows of the game:
// painting the mask of a chest window, the size of its slots, the offers of a
// shop and the items of an NPC that change places, and the second button on a
// hologram, at the width of a desktop, a tablet and a phone. The hosted build is opened without a server.
const assert = require('assert');

const {open} = require('../page.cjs');
const {openZip} = require('./support/zip.cjs');

const icon = item => ({type: 'item', item: `minecraft:${item}`});
const board = {
  schemaVersion: 1, revision: 1, title: '&8Town board', resolution: '9x4',
  mask: ['#########', '#LLLLLLL#', '#LLLLLLL#', '#########'],
  keys: {'#': {type: 'decoration', icon: icon('gray_stained_glass_pane')}},
  slots: {'0': {type: 'button', icon: icon('emerald'), actions: [{type: 'message', message: 'Hello'}]}},
  list: {area: 'L', var: 'entry', source: "['bread', 'cake']", template: {type: 'decoration', icon: icon('paper')}},
  variants: [{id: 'night', priority: 10, when: 'time.hour >= 20', presentation: {title: '&1At night'}}],
};
const sells = (id, item, price) => ({id, type: 'buy', item: {id: `minecraft:${item}`}, price});
const market = {
  schemaVersion: 1, revision: 1, id: 'town:market', title: 'Market', defaultMode: 'buy',
  pages: [{name: 'Food', rows: 3, buy: {'10': sells('bread', 'bread', 4), '12': sells('apple', 'apple', 6), '14': sells('cake', 'cake', 20)}}],
};
const sign = {
  schemaVersion: 3, revision: 1, anchor: {world: 'world', position: [0, 66, 0]}, lines: ['&bPress here'], hitbox: {width: 1.5, height: 0.6},
  actions: ['left_click', 'right_click'].map(trigger => ({type: 'message', trigger, message: `Heard ${trigger}`})),
};
const guard = {
  schemaVersion: 2, revision: 1, uuid: '3b5d1f0e-8c2a-4e7b-9a61-0c4d2e8f1a35', id: 'guard', name: 'Guard', type: 'minecraft:player',
  position: {world: 'world', x: 0.5, y: 64, z: 4.5, yaw: 0, pitch: 0}, spawned: true, group: '', tags: [],
  equipment: {main_hand: {id: 'minecraft:iron_sword', count: 1}, head: {id: 'minecraft:iron_helmet', count: 1}},
};
const hub = {
  schemaVersion: 3, revision: 1, offset: [0, 1.6, 2.5], maxDistance: 3,
  components: [{id: 'hello', offset: [0, 0, 0], data: {type: 'button', icon: {type: 'text', text: 'Hello'}, actions: [{type: 'close'}]}}],
};
const files = {'Town/gui/menus/town/hub.json': hub, 'Town/gui/inventories/town/board.json': board, 'Town/shops/town/market.json': market, 'Town/shops/town/long.json': {...market, id: 'town:long', title: '&6Harbour master of the northern quarter who greets every traveller'}, 'Town/npcs/guard.json': guard, 'Town/gui/holograms/town/sign.json': sign};

const boxOf = async spot => {
  await spot.scrollIntoViewIfNeeded();
  return spot.boundingBox();
};
const middle = ({x, y, width, height}) => [x + width / 2, y + height / 2];

/** Goes through [places] with the mouse held, or with a finger. */
async function stroke(page, places, {finger = false} = {}) {
  if (!finger) {
    await page.mouse.move(...places[0]);
    await page.mouse.down();
    for (const place of places.slice(1)) await page.mouse.move(...place, {steps: 6});
    return page.mouse.up();
  }
  const touch = await page.context().newCDPSession(page);
  const send = (type, points) => touch.send('Input.dispatchTouchEvent', {type, touchPoints: points.map(([x, y]) => ({x, y}))});
  await send('touchStart', [places[0]]);
  for (let at = 1; at < places.length; at++) {
    const [fromX, fromY] = places[at - 1], [toX, toY] = places[at];
    for (let part = 1; part <= 4; part++) await send('touchMove', [[fromX + (toX - fromX) * part / 4, fromY + (toY - fromY) * part / 4]]);
  }
  await send('touchEnd', []);
  await touch.detach();
}

async function check({dark, width}) {
  const phone = width < 760, tablet = !phone && width < 1080, name = `${dark ? 'dark' : 'light'}, ${width} px`;
  const {browser, page, problems} = await open({hosted: true, dark, width, height: phone ? 844 : 900, coarse: phone, storage: {'animus.mode': 'advanced'}});
  const go = at => page.evaluate(to => { location.hash = /^#\/workspace\/[^/?]+/.exec(location.hash)[0] + to; }, at);
  const until = async (read, wanted, what) => {
    let now;
    for (let left = 40; left > 0; left--) {
      now = await read();
      if (JSON.stringify(now) === JSON.stringify(wanted)) return;
      await page.waitForTimeout(50);
    }
    assert.deepStrictEqual(now, wanted, `${name}: ${what}`);
  };
  // A step can be undone once it is written, a moment after it shows.
  const undo = async (read, wanted, what) => {
    const before = JSON.stringify(await read());
    for (let left = 20; left > 0; left--) {
      await page.keyboard.press('ControlOrMeta+z');
      for (let wait = 10; wait > 0 && JSON.stringify(await read()) === before; wait--) await page.waitForTimeout(50);
      if (JSON.stringify(await read()) !== before) break;
    }
    assert.deepStrictEqual(await read(), wanted, `${name}: ${what}`);
  };
  // A drawer that slides in moves the page for a moment, a closed one must not.
  const fits = () => until(() => page.evaluate(() => [
    Math.max(0, document.documentElement.scrollWidth - innerWidth),
    ...[...document.querySelectorAll('div')].filter(each => each.scrollLeft > 0 && getComputedStyle(each).overflowX === 'hidden').map(each => each.scrollLeft),
  ]), [0], 'the page is wider than the window, or pushed aside');

  try {
    await openZip(page, files);

    // ---- a chest window ------------------------------------------------------
    await go('/inventory/town%3Aboard');
    const slot = at => page.locator(`#chest-window-${at}`);
    await slot(35).waitFor();
    await fits();
    for (const at of [0, 17, 35]) {
      const {width: wide, height: high} = await boxOf(slot(at));
      assert(wide >= 32 && high >= 32, `${name}: slot ${at} is ${wide} by ${high} px`);
    }
    const row = async (from, to) => (await Promise.all(Array.from({length: to - from + 1}, (_, at) => slot(from + at).locator('span', {hasText: /^.$/}).last().textContent().catch(() => '')))).join('');
    const second = () => row(10, 16);
    assert.strictEqual(await second(), 'LLLLLLL', name);
    const brush = page.getByRole('button', {name: /^Paint #/});
    await brush.click();
    const scrolled = () => page.evaluate(() => [...document.querySelectorAll('div')].map(each => each.scrollTop).filter(top => top > 0));
    const before = await scrolled();
    await stroke(page, [middle(await boxOf(slot(10))), middle(await boxOf(slot(13))), middle(await boxOf(slot(22)))], {finger: phone});
    await until(second, '####LLL', 'a stroke does not paint the slots it passes');
    const third = () => row(19, 25);
    await until(third, 'LLL#LLL', 'a stroke does not turn a corner');
    assert.deepStrictEqual(await scrolled(), before, `${name}: painting scrolls the page`);
    await undo(second, 'LLLLLLL', 'one stroke is not one step');
    await until(third, 'LLLLLLL', 'one stroke is not one step');
    await slot(11).focus();
    await page.keyboard.press('ArrowRight');
    await page.keyboard.press('Space');
    await until(second, 'LL#LLLL', 'the keyboard does not paint');
    await undo(second, 'LLLLLLL', 'the keyboard paints more than a step');
    await brush.click();

    await slot(0).click();
    if (phone) await page.getByRole('tab', {name: 'Slot', exact: true}).click();
    await page.getByRole('button', {name: 'Use the mask', exact: true}).waitFor();
    await fits();

    // ---- the offers of a shop ------------------------------------------------
    await go('/shop/town%3Amarket?tab=offers');
    const offers = page.getByRole('button', {name: /^1 (bread|apple|cake)/});
    const order = async () => (await offers.allTextContents()).map(words => /bread|apple|cake/.exec(words)?.[0]).filter(Boolean);
    await until(async () => (await order()).slice(0, 3), ['bread', 'apple', 'cake'], 'the offers of the shop');
    const last = offers.filter({hasText: 'cake'}).first();
    if (!phone) {
      const from = await boxOf(last), to = await boxOf(offers.filter({hasText: 'bread'}).first());
      await stroke(page, [[from.x + 60, from.y + from.height / 2], [to.x + 60, to.y + 3]]);
    } else {
      for (let up = 0; up < 2; up++) {
        await last.focus();
        await page.keyboard.press('Alt+ArrowUp');
        await until(async () => (await order()).indexOf('cake'), 1 - up, 'Alt and an arrow key do not move an offer');
      }
    }
    await until(async () => (await order()).slice(0, 3), ['cake', 'bread', 'apple'], 'an offer does not go where it is dropped');
    await fits();
    if (!phone) {
      if (tablet) await page.getByRole('button', {name: /^(Show )?preview/i}).click();
      const drawn = page.getByRole('group', {name: /window/i}).getByRole('button', {name: /cake/i}).first();
      await drawn.click();
      await page.getByLabel('Price', {exact: true}).first().waitFor();
      if (tablet) await page.keyboard.press('Escape');
      await fits();
    }

    // ---- a title that is longer than its window ------------------------------
    await go('/shop/town%3Along');
    if (tablet) await page.getByRole('button', {name: /^(Show )?preview/i}).click();
    if (phone) await page.getByRole('tab', {name: 'Preview', exact: true}).click();
    const room = page.locator('#shop-window'), drawnWindow = room.getByRole('group').first();
    await drawnWindow.waitFor();
    const [around, inner] = [await boxOf(room), await boxOf(drawnWindow)];
    assert(inner.x >= around.x - 1 && inner.x + inner.width <= around.x + around.width + 1, `${name}: a long title makes the window ${inner.width} px wide in ${around.width} px`);
    if (tablet) await page.keyboard.press('Escape');

    // ---- both buttons on a hologram ------------------------------------------
    await go('/hologram/town%3Asign');
    if (tablet) await page.getByRole('button', {name: /^(Show )?preview/i}).click();
    if (phone) await page.getByRole('tab', {name: 'Preview', exact: true}).click();
    const stage = page.locator('[data-stage]');
    const words = () => stage.evaluate(each => JSON.parse(each.dataset.texts || '[]').find(({text}) => text.includes('Press here'))?.at).catch(() => null);
    // The drawer slides in, and the view turns towards the hologram.
    let seen = '';
    await until(async () => {
      const now = JSON.stringify([await words(), await stage.boundingBox()]), rests = now === seen && Boolean(await words());
      seen = now;
      return rests;
    }, true, 'the hologram does not come to rest');
    const area = await stage.boundingBox(), [left, top, right, bottom] = await words(), spot = [area.x + (left + right) / 2, area.y + (top + bottom) / 2];
    const heard = async trigger => until(async () => await page.getByText(`Heard ${trigger}`).count() > 0, true, `the hologram does not hear ${trigger}`);
    await (phone ? page.touchscreen.tap(...spot) : page.mouse.click(...spot));
    await heard('left_click');
    assert.strictEqual(await page.getByText('Heard right_click').count(), 0, name);
    if (!phone) {
      await page.mouse.click(...spot, {button: 'right'});
    } else {
      const touch = await page.context().newCDPSession(page);
      await touch.send('Input.dispatchTouchEvent', {type: 'touchStart', touchPoints: [{x: spot[0], y: spot[1]}]});
      await page.waitForTimeout(700);
      await touch.send('Input.dispatchTouchEvent', {type: 'touchEnd', touchPoints: []});
      await touch.detach();
    }
    await heard('right_click');
    if (tablet) await page.keyboard.press('Escape');

    // ---- a menu that is left -------------------------------------------------
    await go('/menu/town%3Ahub');
    if (tablet) await page.getByRole('button', {name: /^(Show )?preview/i}).click();
    if (phone) await page.getByRole('tab', {name: 'Preview', exact: true}).click();
    const leave = page.getByRole('button', {name: 'Walk away'}), again = page.getByRole('button', {name: 'Open again', exact: true});
    await leave.waitFor();
    for (let steps = 0; steps < 12 && !await again.isVisible(); steps++) {
      await leave.click({timeout: 1000}).catch(() => {});
      await page.waitForTimeout(400);
    }
    await again.click();
    await leave.waitFor();
    await fits();
    if (tablet) await page.keyboard.press('Escape');

    // ---- the slots of an NPC -------------------------------------------------
    await go('/npc/guard?tab=look');
    const hand = side => page.getByRole('button', {name: new RegExp(`^${side} hand`)}).first();
    const hands = () => Promise.all(['Main', 'Off'].map(async side => /sword/i.test(await hand(side).getAttribute('aria-label'))));
    await hand('Main').waitFor();
    if (!phone) {
      await stroke(page, [middle(await boxOf(hand('Main'))), middle(await boxOf(hand('Off')))]);
    } else {
      await hand('Main').focus();
      await page.keyboard.press('Alt+ArrowRight');
    }
    await until(hands, [false, true], 'an item does not go to the other hand');
    await undo(hands, [true, false], 'the item does not come back');
    await fits();

    assert.deepStrictEqual(problems, [], name);
    console.log(`windows: ${name}`);
  } catch (error) {
    if (process.env.SHOTS_DIR) await page.screenshot({path: `${process.env.SHOTS_DIR}/windows-${width}.png`});
    throw error;
  } finally {
    await browser.close();
  }
}

(async () => {
  await check({dark: true, width: 1440});
  await check({dark: true, width: 768});
  await check({dark: false, width: 390});
})().catch(error => {
  console.error(error);
  process.exitCode = 1;
});
