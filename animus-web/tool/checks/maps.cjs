// Everything that is done with the pointer on a map, on the scrub of a
// recording and in a list with an order, at a desktop and at a phone width.
// The page is served from the hosted build; no server takes part.
const assert = require('assert');

const {open} = require('../page.cjs');
const {openZip} = require('./support/zip.cjs');

const points = [[12, 64, 8], [34, 64, 2], [58, 66, 14], [61, 66, 40], [37, 65, 52], [8, 64, 36]];
const route = {schemaVersion: 1, revision: 1, id: 'market', order: 'sequence', loop: true, points: points.map(([x, y, z]) => ({x, y, z}))};
const frames = Array.from({length: 101}, (_, at) => {
  const turn = at / 100 * 2 * Math.PI;
  return [at * 4, +(12 * Math.cos(turn) - 12).toFixed(2), 0, +(9 * Math.sin(turn)).toFixed(2), 0, 0, 1];
});
const recording = {
  schemaVersion: 1, revision: 1, id: 'round', recordedBy: '8667ba71-b85a-4004-af54-457a9734eed7', world: 'world',
  origin: {x: 100.5, y: 64, z: -20.5, yaw: 90, pitch: 0}, sampleTicks: 4, durationTicks: 400, frames, events: [{tick: 200, type: 'swing'}],
};
const stage = (description, item) => ({description, objectives: [{type: 'collect', item: {id: item}, amount: 2}]});
const quest = {schemaVersion: 1, revision: 1, id: 'town:rats', title: 'Rats', stages: [stage('First', 'minecraft:wheat'), stage('Second', 'minecraft:bread'), stage('Third', 'minecraft:apple')]};
const files = {'Town/routes/market.json': route, 'Town/recordings/round.json': recording, 'Town/quests/town/rats.json': quest};

const middle = async box => {
  const {x, y, width, height} = await box.boundingBox();
  return [x + width / 2, y + height / 2];
};

async function drag(page, [fromX, fromY], [toX, toY]) {
  await page.mouse.move(fromX, fromY);
  await page.mouse.down();
  await page.mouse.move((fromX + toX) / 2, (fromY + toY) / 2, {steps: 6});
  await page.mouse.move(toX, toY, {steps: 6});
  await page.mouse.up();
}

const near = (actual, wanted, by, what) => assert(Math.abs(actual - wanted) <= by, `${what}: ${actual}, not ${wanted}`);

async function check({dark, width}) {
  const phone = width < 760, name = `${dark ? 'dark' : 'light'}, ${width} px`;
  const {browser, page, problems} = await open({hosted: true, dark, width, height: phone ? 844 : 900, coarse: phone, storage: {'animus.mode': 'advanced'}});
  const go = at => page.evaluate(to => { location.hash = /^#\/workspace\/[^/?]+/.exec(location.hash)[0] + to; }, at);
  const fits = async () => assert(await page.evaluate(() => document.documentElement.scrollWidth <= innerWidth), `${name}: the page is wider than the window`);
  const row = text => page.getByRole('button', {name: text}).last();
  // A step can be undone once it is written, a moment after it shows.
  const undo = async (back, state = 'visible') => {
    for (let left = 20; left > 0; left--) {
      await page.keyboard.press('ControlOrMeta+z');
      if (await back.waitFor({state, timeout: 500}).then(() => true, () => false)) return;
    }
    await back.waitFor({state, timeout: 1});
  };
  try {
    await openZip(page, files);

    await go('/route/market');
    const marker = at => page.locator(`#route-map-route-points-${at}`);
    await marker(5).waitFor();
    const [ax, ay] = await middle(marker(0)), [bx, by] = await middle(marker(2));
    const block = (bx - ax) / (points[2][0] - points[0][0]);
    near((by - ay) / block, points[2][2] - points[0][2], 1, `${name}: the points are not true to scale`);

    await drag(page, [bx, by], [bx - 6 * block, by + 5 * block]);
    await row(/^Point 3.*52, 66, 19/).waitFor();
    await undo(row(/^Point 3.*58, 66, 14/));

    await marker(2).focus();
    await page.keyboard.press('Shift+ArrowRight');
    await row(/^Point 3.*59, 66, 14/).waitFor();
    await undo(row(/^Point 3.*58, 66, 14/));

    const map = await page.locator('#route-map-route').boundingBox();
    const empty = [map.x + 24, map.y + map.height - 48];
    const before = await middle(marker(0));
    await drag(page, empty, [empty[0] + 40, empty[1] - 30]);
    const after = await middle(marker(0));
    near(after[0] - before[0], 40, 2, `${name}: the ground does not follow the pointer`);
    near(after[1] - before[1], -30, 2, `${name}: the ground does not follow the pointer`);
    await page.getByRole('button', {name: 'Zoom in', exact: true}).click();
    const [cx] = await middle(marker(0)), [dx] = await middle(marker(2));
    near((dx - cx) / (bx - ax), 1.5, .05, `${name}: Zoom in`);
    await page.getByRole('button', {name: 'Fit', exact: true}).click();
    near((await middle(marker(0)))[0], ax, 2, `${name}: Fit`);

    await page.getByRole('button', {name: 'Add points', exact: true}).click();
    await page.mouse.click(ax + 20 * block, ay + 20 * block);
    await marker(6).waitFor();
    await row(/^Point 7.*32, .*, 28/).waitFor();
    await undo(marker(6), 'detached');
    await page.getByRole('button', {name: 'Select', exact: true}).click();

    if (!phone) {
      const first = await row(/^Point 1/).boundingBox(), last = await row(/^Point 6/).boundingBox();
      await drag(page, [last.x + 60, last.y + last.height / 2], [first.x + 60, first.y + 3]);
      await row(/^Point 1.*8, 64, 36/).waitFor();
      await undo(row(/^Point 1.*12, 64, 8/));
    }
    await fits();

    await go('/recording/round');
    await page.getByRole('radio', {name: 'Map', exact: true}).click();
    const scrub = page.getByRole('slider', {name: 'Scrub', exact: true});
    await scrub.waitFor();
    const at = async () => Number(await scrub.getAttribute('aria-valuenow'));
    const line = await scrub.boundingBox();
    await drag(page, [line.x + 4, line.y + line.height / 2], [line.x + line.width / 2, line.y + line.height / 2]);
    const half = await at(), end = Number(await scrub.getAttribute('aria-valuemax'));
    near(half / end, .5, .04, `${name}: the scrub is not under the pointer`);
    await page.getByRole('button', {name: 'Set start', exact: true}).click();
    await page.getByRole('button', {name: 'Play', exact: true}).click();
    await page.waitForFunction(from => Number(document.querySelector('[role=slider][aria-label=Scrub]').getAttribute('aria-valuenow')) > from, half);
    await page.getByRole('button', {name: 'Pause', exact: true}).click();
    const still = await at();
    await page.waitForTimeout(150);
    assert.strictEqual(await at(), still, `${name}: Pause does not stop it`);
    await page.getByRole('button', {name: 'Trim', exact: true}).click();
    await page.waitForFunction(before => Number(document.querySelector('[role=slider][aria-label=Scrub]').getAttribute('aria-valuemax')) < before, end);
    await fits();

    await go('/quest/town%3Arats?tab=stages');
    const stages = ['First', 'Second', 'Third'];
    const order = async () => {
      const tops = await Promise.all(stages.map(async word => [(await page.getByRole('button', {name: new RegExp(`^Stage \\d, ${word}`)}).boundingBox()).y, word]));
      return tops.sort((a, b) => a[0] - b[0]).map(each => each[1]).join(' ');
    };
    await page.getByRole('button', {name: /^Stage 1, First/}).click();
    assert.strictEqual(await order(), 'First Second Third', name);
    if (!phone) {
      const from = await page.getByRole('button', {name: /^Stage 3, Third/}).boundingBox(), to = await page.getByRole('button', {name: /^Stage 1, First/}).boundingBox();
      await drag(page, [from.x + 80, from.y + from.height / 2], [to.x + 80, to.y + 3]);
    } else {
      await page.getByRole('button', {name: /^Stage 3, Third/}).focus();
      await page.keyboard.press('Alt+ArrowUp');
      await page.getByRole('button', {name: /^Stage 2, Third/}).waitFor();
      await page.keyboard.press('Alt+ArrowUp');
    }
    await page.getByRole('button', {name: /^Stage 1, Third/}).waitFor();
    assert.strictEqual(await order(), 'Third First Second', name);
    await fits();

    assert.deepStrictEqual(problems, [], name);
    console.log(`maps: ${name}`);
  } catch (error) {
    if (process.env.SHOTS_DIR) await page.screenshot({path: `${process.env.SHOTS_DIR}/maps-${width}.png`});
    throw error;
  } finally {
    await browser.close();
  }
}

(async () => {
  await check({dark: true, width: 1440});
  await check({dark: false, width: 390});
})().catch(error => {
  console.error(error);
  process.exitCode = 1;
});
