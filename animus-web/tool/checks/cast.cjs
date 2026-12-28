// The cast in a real browser: rows that are dragged into a folder, the keys
// of the list, a skin that comes from a file and is still there after a
// reload, items in the slots, and every tab of an NPC, a trait group and a
// skin at a desktop and at a phone.
//   node tool/checks/cast.cjs [name of one check]
const assert = require('assert');
const fs = require('fs');
const os = require('os');
const path = require('path');

const {open} = require('../page.cjs');
const {skinPicture} = require('./support/skin.cjs');
const {startAction, stored} = require('./support/shell.cjs');

// What a person has.

const uuid = name => `00000000-0000-4000-8000-${Buffer.from(name.padEnd(6, '0').slice(0, 6)).toString('hex')}`;
const npc = (group, id, name, more = {}) => ({
  schemaVersion: 2, revision: 1, uuid: uuid(id), id, group, name, type: 'minecraft:player', spawned: true,
  position: {world: 'world', x: id.length, y: 64, z: 0.5, yaw: 0, pitch: 0}, ...more,
});
const files = {
  'npcs/harbor/ferryman.json': npc('harbor', 'ferryman', 'Ferryman'),
  'npcs/harbor/porter.json': npc('harbor', 'porter', 'Porter', {groups: ['watch']}),
  'npcs/town/baker.json': npc('town', 'baker', 'Baker', {bossBar: {title: 'Bread', color: 'red'}, viewers: {mode: 'allow', players: [uuid('notch')]}}),
  'npcs/town/guard.json': npc('town', 'guard', 'Guard', {groups: ['watch'], equipment: {main_hand: {id: 'minecraft:iron_sword', count: 1}}}),
  'npcs/town/smith.json': npc('town', 'smith', 'Smith', {type: 'minecraft:villager'}),
  'groups/watch.json': {schemaVersion: 2, revision: 1, id: 'watch', values: {glowing: true}},
};

/** The folder that Open folder is given. */
function town() {
  const folder = path.join(fs.mkdtempSync(path.join(os.tmpdir(), 'cast-')), 'Town');
  for (const [name, json] of Object.entries(files)) {
    fs.mkdirSync(path.dirname(path.join(folder, name)), {recursive: true});
    fs.writeFileSync(path.join(folder, name), JSON.stringify(json, null, 2));
  }
  return folder;
}

// Steps.

const show = (page, at) => page.evaluate(below => { location.hash = /^#\/workspace\/[^/?]+/.exec(location.hash)[0] + below; }, at);
const row = (page, id) => page.getByRole('navigation', {name: 'Files'}).locator(`a[href$="/npc/${encodeURIComponent(id)}"]`);
const folder = (page, name) => page.getByRole('navigation', {name: 'Files'}).getByRole('button', {name: new RegExp(`^${name} \\d+ NPC`)});
const toastUndo = page => page.getByRole('button', {name: 'Undo', exact: true}).last();
const middle = async place => {
  const {x, y, width, height} = await place.boundingBox();
  return [x + width / 2, y + height / 2];
};

/** What is seen beyond the window or the middle, without the strips that scroll by themselves. */
const sticksOut = page => page.evaluate(() => {
  const main = document.querySelector('main'), edge = main.getBoundingClientRect().right + 1;
  const scrolls = box => box !== main && (/auto|scroll/.test(getComputedStyle(box).overflowX) && box.scrollWidth > box.clientWidth || scrolls(box.parentElement));
  const boxes = [...main.querySelectorAll('[role="tabpanel"] *')].filter(each => each.checkVisibility({visibilityProperty: true}) && each.getBoundingClientRect().right > edge && !scrolls(each));
  return [...(document.documentElement.scrollWidth > innerWidth ? ['the page'] : []), ...boxes.map(each => each.outerHTML.slice(0, 120))];
});

/** Runs [steps] on the town in a page of its own. */
async function inTown({name, ...options}, steps) {
  const from = town();
  const {browser, page, problems} = await open({hosted: true, storage: {'animus.mode': 'advanced'}, ...options});
  try {
    const chooser = page.waitForEvent('filechooser');
    await startAction(page, 'Open folder');
    await (await chooser).setFiles(from);
    await page.waitForFunction(() => /^#\/workspace\//.test(location.hash));
    await steps(page);
    assert.deepStrictEqual(problems, [], name);
    console.log(name);
  } finally {
    await browser.close();
    fs.rmSync(path.dirname(from), {recursive: true, force: true});
  }
}

// Checks.

const checks = {
  /** A row goes into another folder, Escape leaves it, and Undo brings it back. */
  drag: () => inTown({name: 'drag: a row goes into a folder and comes back'}, async page => {
    await row(page, 'town/guard').waitFor();
    const drag = async () => {
      const [left, top] = await middle(row(page, 'town/guard'));
      await page.mouse.move(left, top);
      await page.mouse.down();
      const [x, y] = await middle(folder(page, 'harbor'));
      await page.mouse.move(x, y + 40, {steps: 6});
      await page.mouse.move(x, y, {steps: 6});
    };
    await drag();
    await page.keyboard.press('Escape');
    await page.mouse.up();
    assert.strictEqual(await row(page, 'town/guard').count(), 1, 'Escape did not leave the row where it was');

    await drag();
    await page.mouse.up();
    await row(page, 'harbor/guard').waitFor();
    assert.strictEqual(await row(page, 'town/guard').count(), 0, 'the row stands in both folders');
    await toastUndo(page).click();
    await row(page, 'town/guard').waitFor();
  }),

  /** The list by its keys: up and down, some rows, all of them, away and back. */
  keys: () => inTown({name: 'keys: rows are walked, picked, taken away and brought back'}, async page => {
    const picked = () => page.getByRole('main').getByRole('heading', {level: 1}).textContent();
    await show(page, '/npc/harbor%2Fferryman');
    await page.waitForFunction(() => /ferryman/.test(location.hash));
    await row(page, 'harbor/ferryman').focus();
    await page.keyboard.press('Shift+ArrowDown');
    await page.getByRole('heading', {name: '2 NPCs'}).waitFor();
    await page.keyboard.press('ControlOrMeta+a');
    await page.getByRole('heading', {name: '5 NPCs'}).waitFor();
    await page.keyboard.press('Escape');
    await page.getByRole('heading', {name: '5 NPCs'}).waitFor({state: 'detached'});
    assert.match(await picked(), /Ferryman/, 'Escape did not go back to the open file');

    await row(page, 'town/guard').focus();
    await page.keyboard.press('Delete');
    await row(page, 'town/guard').waitFor({state: 'detached'});
    assert.notStrictEqual(await page.evaluate(() => document.activeElement?.tagName), 'BODY', 'the focus is lost with the row');
    await toastUndo(page).click();
    await row(page, 'town/guard').waitFor();
  }),
};

/** A PNG from the disk is worn, and a reload keeps the skin and its picture. */
const skinFromFile = ({width, dark}) => inTown({name: `skin: a PNG is worn after a reload too, ${width} px`, width, height: width < 760 ? 844 : 900, coarse: width < 760, dark}, async page => {
  const color = [200, 40, 120];
  await show(page, '/npc/town%2Fguard?tab=basics');
  await page.getByRole('button', {name: 'Change the skin'}).click();
  const dialog = page.getByRole('dialog', {name: 'Choose a skin'});
  const chooser = page.waitForEvent('filechooser');
  await dialog.getByRole('button', {name: 'Upload PNG'}).click();
  await (await chooser).setFiles({name: 'Night watch.png', mimeType: 'image/png', buffer: skinPicture(color)});
  const wear = dialog.getByRole('button', {name: 'Wear', exact: true});
  if (await wear.isVisible()) await wear.click();
  await dialog.waitFor({state: 'detached'});
  const worn = page.getByRole('main').getByRole('group', {name: 'Skin', exact: true});
  const seen = wanted => page.waitForFunction(rgb => {
    const group = [...document.querySelectorAll('main [role="group"]')].find(each => each.getAttribute('aria-label') === 'Skin' || document.getElementById(each.getAttribute('aria-labelledby') || '')?.textContent === 'Skin');
    const picture = group?.querySelector('canvas');
    if (!picture?.width) return false;
    const found = picture.getContext('2d').getImageData(picture.width >> 1, picture.height >> 1, 1, 1).data;
    return rgb.every((each, at) => Math.abs(found[at] - each) < 4);
  }, wanted);
  await worn.getByText('Night watch').waitFor();
  await seen(color);
  await stored(page);
  await page.reload();
  await worn.getByText('Night watch').waitFor();
  await seen(color);

  await worn.getByRole('button', {name: 'Open Night watch'}).click();
  await page.getByRole('main').getByRole('heading', {name: /Night watch/, level: 1}).waitFor();
  assert.deepStrictEqual(await sticksOut(page), [], 'the page of the skin');
});
checks.skin = async () => {
  await skinFromFile({width: 1440, dark: true});
  await skinFromFile({width: 390, dark: false});
};

/** Items have their pictures, and a new one goes into an empty slot. */
checks.slots = () => inTown({name: 'slots: an item goes into a slot and shows its picture', dark: false}, async page => {
  await show(page, '/npc/town%2Fguard?tab=look');
  const slots = page.getByRole('main').getByRole('group', {name: 'Equipment'}).last();
  const drawn = button => button.locator('img').evaluateAll(all => all.some(each => each.complete && each.naturalWidth > 0));
  const until = async (what, holds) => {
    for (let left = 100; !await holds(); left--) {
      assert(left > 0, what);
      await page.evaluate(() => new Promise(done => requestAnimationFrame(() => setTimeout(done, 50))));
    }
  };
  const hand = page.getByRole('button', {name: /^Main hand, .*sword/i});
  await until('the sword has no picture', () => drawn(hand));
  await page.getByRole('button', {name: /^Head(, |$).*empty/}).click();
  await page.getByRole('button', {name: /^Change Head/}).or(page.getByRole('combobox', {name: /^Change Head/})).first().click();
  await page.keyboard.type('diamond helmet');
  await page.getByRole('dialog').getByRole('option', {name: /diamond helmet/i}).first().click();
  const helmet = page.getByRole('button', {name: /^Head, .*diamond/i});
  await helmet.waitFor();
  await until('the helmet has no picture', () => drawn(helmet));
  assert(await slots.count() <= 1);
});

/** Every tab with every group open holds in its window. */
const tabs = ({width, dark}) => inTown({name: `tabs: ${width} px, ${dark ? 'dark' : 'light'}`, width, height: width < 760 ? 844 : 900, coarse: width < 760, dark}, async page => {
  for (const at of ['/npc/town%2Fbaker', '/npc/town%2Fsmith', '/npc/town%2Fguard', '/group/watch']) {
    await show(page, at);
    const list = page.getByRole('main').getByRole('tablist').first().getByRole('tab');
    await list.first().waitFor();
    const names = await list.allTextContents();
    assert(names.length >= 2, `${at} has the tabs ${names}`);
    for (const [tab, name] of names.entries()) {
      await list.nth(tab).click();
      const panel = page.getByRole('main').getByRole('tabpanel').first();
      for (let left = 40; left > 0; left--) {
        const closed = panel.locator('button[aria-expanded="false"]:not([aria-haspopup])').first();
        if (!await closed.count()) break;
        await closed.click();
      }
      assert.deepStrictEqual(await sticksOut(page), [], `${at}, ${name}`);
    }
  }
});
checks.tabs = async () => {
  await tabs({width: 1440, dark: true});
  await tabs({width: 390, dark: false});
};

if (require.main === module) {
  (async () => {
    const only = process.argv[2];
    for (const [name, check] of Object.entries(checks)) if (!only || only === name) await check();
  })().catch(error => {
    console.error(error);
    process.exitCode = 1;
  });
}
