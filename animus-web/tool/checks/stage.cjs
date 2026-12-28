// What the 3D stage does with a real WebGL: it draws every body, skin, rig
// and piece of ground, on one canvas, and moves by pointer, wheel and keys.
//   node tool/checks/stage.cjs [name of one check]
const assert = require('assert');
const fs = require('fs');
const path = require('path');

const {open} = require('../page.cjs');
const {skinPicture} = require('./support/skin.cjs');
const {TownServer, npc, openPaired} = require('./support/town_server.cjs');

const fixtures = path.resolve(__dirname, '../../app/test/fixtures');
const advanced = {'animus.mode': 'advanced'};

/** The lines of the console that no check caused itself. */
const faults = (problems, known) => problems.filter(line => !known.test(line));

// Steps.

/** The page with a folder of fixtures, and every skin in plain green. */
async function openTown(name, options = {}) {
  const skin = {body: skinPicture([20, 220, 60]), headers: {'content-type': 'image/png'}};
  const run = await open({hosted: true, storage: advanced, api: url => url.hostname === 'textures.minecraft.net' ? skin : null, ...options});
  await openFolder(run.page, path.join(fixtures, name));
  return run;
}

async function openFolder(page, folder) {
  const chooser = page.waitForEvent('filechooser');
  await page.getByRole('button', {name: 'Open folder', exact: true}).click();
  await (await chooser).setFiles(folder);
  await page.waitForFunction(() => /^#\/workspace\//.test(location.hash));
}

const show = (page, at) => page.evaluate(below => { location.hash = /^#\/workspace\/[^/?]+/.exec(location.hash)[0] + below; }, at);

/** Shows the stage: in a narrow window it is behind a tab or a button. */
async function preview(page) {
  if (await page.locator('[data-stage]').count()) return;
  const tab = page.getByRole('tab', {name: 'Preview', exact: true});
  await (await tab.count() ? tab : page.getByRole('button', {name: 'Show preview', exact: true})).click();
}

const facts = page => page.evaluate(() => {
  const stage = document.querySelector('[data-stage]'), at = stage.getBoundingClientRect();
  const box = area => ({left: area.left, top: area.top, right: area.right, bottom: area.bottom});
  return {
    frames: Number(stage.dataset.frames), drawn: Number(stage.dataset.drawn), canvases: Number(stage.dataset.canvases),
    subject: (stage.dataset.subject || '').split(' ').map(Number), width: at.width, height: at.height, area: box(at),
    texts: JSON.parse(stage.dataset.texts || '[]').map(({key, text, at: place}) => ({
      key, text, name: key.endsWith('/name'),
      ...place && {left: at.left + Math.min(place[0], place[2]), top: at.top + Math.min(place[1], place[3]), right: at.left + Math.max(place[0], place[2]), bottom: at.top + Math.max(place[1], place[3])},
    })),
  };
});

/** Waits until the stage has drawn the figure called [label] with all its parts. */
async function drawn(page, label) {
  await page.waitForFunction(wanted => {
    const stage = document.querySelector('[data-stage]'), name = stage?.closest('[role=img]')?.getAttribute('aria-label') || '';
    return stage && stage.dataset.unbuilt === '0' && Number(stage.dataset.drawn) > 0 && (!wanted || name.includes(wanted));
  }, label).catch(async () => assert.fail(`${label} is not drawn: ${await page.evaluate(() => {
    const stage = document.querySelector('[data-stage]');
    return `${stage?.closest('[role=img]')?.getAttribute('aria-label')} ${JSON.stringify({...stage?.dataset})}`;
  })}`));
  // The canvas draws with the next frame after the page is built.
  await page.evaluate(() => new Promise(done => requestAnimationFrame(() => requestAnimationFrame(done))));
  return facts(page);
}

/** The colors of a stage as `r,g,b`, with how many pixels have each. */
async function colors(page) {
  const picture = (await page.locator('[data-stage]').first().screenshot()).toString('base64');
  return new Map(await page.evaluate(async text => {
    const bytes = Uint8Array.from(atob(text), letter => letter.charCodeAt(0));
    const image = await createImageBitmap(new Blob([bytes], {type: 'image/png'}));
    const context = new OffscreenCanvas(image.width, image.height).getContext('2d');
    context.drawImage(image, 0, 0);
    const {data} = context.getImageData(0, 0, image.width, image.height), counts = {};
    for (let at = 0; at < data.length; at += 4) {
      const color = `${data[at]},${data[at + 1]},${data[at + 2]}`;
      counts[color] = (counts[color] || 0) + 1;
    }
    return Object.entries(counts);
  }, picture));
}

/** How many pixels of a stage have a color that [fits]. */
const pixels = async (page, fits) => [...await colors(page)].reduce((sum, [color, count]) => sum + (fits(...color.split(',').map(Number)) ? count : 0), 0);

const inside = (box, area, slack = 1) => box.left >= area.left - slack && box.top >= area.top - slack && box.right <= area.right + slack && box.bottom <= area.bottom + slack;
const overlaps = (a, b, slack = 1) => a.left < b.right - slack && b.left < a.right - slack && a.top < b.bottom - slack && b.top < a.bottom - slack;
const centre = box => [(box.left + box.right) / 2, (box.top + box.bottom) / 2];

/** The files of a fixture folder with their content. */
function filesIn(folder) {
  return fs.readdirSync(folder, {recursive: true}).filter(name => name.endsWith('.json')).map(name => ({name, json: JSON.parse(fs.readFileSync(path.join(folder, name), 'utf8'))}));
}

const bare = name => (name || '').replace(/&#[0-9a-fA-F]{6}|&[0-9a-fk-or]|<[^>]+>/g, '');

// Checks.

/** Every body and setting is drawn whole, and all of them on one canvas. */
async function bodies({width, dark}) {
  const {browser, page, problems} = await openTown('npc_bodies', {width, dark, coarse: width < 760});
  try {
    const files = filesIn(path.join(fixtures, 'npc_bodies/npcs')).filter((_, at) => width > 760 || at % 6 === 0);
    for (const {json} of files) {
      const name = json.id;
      await show(page, `/npc/${encodeURIComponent(json.group ? `${json.group}/${json.id}` : json.id)}`);
      await page.getByRole('main').getByRole('heading', {name: bare(json.name) || json.id}).first().waitFor();
      await preview(page);
      const now = await drawn(page, bare(json.name));
      assert.strictEqual(now.canvases, 1, `${name}: canvases`);
      assert(now.height >= 180, `${name}: the stage is ${now.height} px high`);
      assert((await colors(page)).size > 12, `${name}: one flat color`);
      assert.strictEqual(await page.getByText(/parts? not drawn/).count(), 0, `${name}: ${await page.getByRole('note').allInnerTexts()}`);
      if (json.type === 'minecraft:text_display') assert(now.texts.some(each => !each.name && each.text.trim()), `${name}: no text`);
    }
    assert.strictEqual(await page.locator('[data-stage] canvas').count(), 1, 'canvases stay behind');
    assert.deepStrictEqual(problems, []);
    console.log(`bodies: ${files.length} figures on one canvas at ${width} px`);
  } finally {
    await browser.close();
  }
}

/** The pointer, the wheel and the keys turn, move and zoom the view. */
async function camera() {
  const {browser, page, problems} = await openTown('npc_preview');
  try {
    await show(page, '/npc/players%2Fmerchant');
    const home = await drawn(page, 'Merchant');
    const middle = centre(home.area), stage = page.getByRole('img', {name: /^Preview of/});
    const changed = async (what, act) => {
      const before = await facts(page);
      await act();
      await page.waitForFunction(old => document.querySelector('[data-stage]').dataset.subject !== old, before.subject.join(' ')).catch(() => assert.fail(`${what}: the view stayed`));
      return facts(page);
    };
    const drag = async (dx, dy, key) => {
      await page.mouse.move(...middle);
      if (key) await page.keyboard.down(key);
      await page.mouse.down();
      await page.mouse.move(middle[0] + dx, middle[1] + dy, {steps: 6});
      await page.mouse.up();
      if (key) await page.keyboard.up(key);
    };
    await changed('a drag', () => drag(90, 20));
    const moved = await changed('a drag with Shift', () => drag(60, 0, 'Shift'));
    await page.mouse.move(...middle);
    await page.keyboard.down('Control');
    const near = await changed('the wheel', () => page.mouse.wheel(0, -400));
    await page.keyboard.up('Control');
    const tall = each => each.subject[3] - each.subject[1];
    assert(tall(near) > tall(moved), 'the wheel did not come nearer');
    await stage.focus();
    for (const key of ['ArrowLeft', 'ArrowUp', 'Shift+ArrowRight', '-']) await changed(key, () => page.keyboard.press(key));
    await page.keyboard.press('0');
    await page.waitForFunction(old => document.querySelector('[data-stage]').dataset.subject === old, home.subject.join(' '));
    assert.deepStrictEqual(problems, []);
    console.log('camera: drag, Shift, wheel, keys and 0');
  } finally {
    await browser.close();
  }
}

/** A trait group's glow in its color, and a name that stays in the picture.
    The narrow page is opened from disk. */
async function looks({width, dark}) {
  const {browser, page, problems} = await openTown('preview_look', {width, dark, coarse: width < 760, hosted: width > 760});
  try {
    const pink = (r, g, b) => r > 200 && g < 130 && b > 200;
    const glow = {};
    for (const id of ['ferryman', 'dockhand']) {
      await show(page, `/npc/harbor%2F${id}`);
      await page.getByRole('main').getByRole('heading', {name: new RegExp(id, 'i')}).first().waitFor();
      await preview(page);
      await drawn(page, id === 'ferryman' ? 'Ferryman' : 'Dockhand');
      glow[id] = await pixels(page, pink);
    }
    assert(glow.ferryman > 100 && glow.dockhand === 0, `the glow of the group: ${JSON.stringify(glow)}`);
    await show(page, '/npc/harbor%2Fgiant');
    await preview(page);
    const giant = await drawn(page, 'Baker'), name = giant.texts.find(each => each.name);
    assert(name && inside(name, giant.area), `the name of the giant leaves the picture: ${JSON.stringify([name, giant.area])}`);
    assert.deepStrictEqual(problems, []);
    console.log(`looks: the letters of the game, and a glow in the color of its group at ${width} px`);
  } finally {
    await browser.close();
  }
}

/** A signed skin comes from Mojang; one that did not load is asked for again. */
async function skins() {
  const green = skinPicture([20, 220, 60]);
  let answers = false;
  const api = url => url.hostname !== 'textures.minecraft.net' ? null : answers ? {body: green, headers: {'content-type': 'image/png'}} : {status: 503, body: ''};
  const {browser, page, problems} = await openTown('npc_preview', {api, dark: false});
  try {
    await show(page, '/npc/players%2Fhero');
    await page.getByText('Skin did not load').waitFor();
    const worn = () => pixels(page, (r, g, b) => g > 90 && g > r * 1.6 && g > b * 1.4);
    await drawn(page, 'Hero');
    const before = await worn();
    answers = true;
    await page.getByRole('button', {name: 'Skin did not load, retry'}).click();
    await page.getByText('Skin did not load').waitFor({state: 'detached'});
    await drawn(page, 'Hero');
    await page.waitForTimeout(300);
    const after = await worn();
    assert(after > before + 200, `the skin is not worn: ${before}, then ${after} green pixels`);
    assert.deepStrictEqual(faults(problems, /503/), []);
    console.log('skins: a signed skin, and Retry after a fault');
  } finally {
    await browser.close();
  }
}

/** No 3D, a lost picture and models that did not come. */
async function states() {
  const {browser, context, page, problems} = await openTown('npc_preview');
  try {
    await show(page, '/npc/players%2Fmerchant');
    await drawn(page, 'Merchant');
    await page.evaluate(() => document.querySelector('[data-stage] canvas').getContext('webgl2').getExtension('WEBGL_lose_context').loseContext());
    await page.getByText('The 3D view stopped').waitFor();
    await page.getByRole('button', {name: 'Show again', exact: true}).click();
    await page.getByText('The 3D view stopped').waitFor({state: 'detached'});
    assert.strictEqual((await drawn(page, 'Merchant')).canvases, 2, 'a new canvas after the loss');

    const models = /\/assets\/mc\/.*\/pack\.json$/;
    await context.route(models, route => route.abort());
    await page.reload();
    await page.getByText('The 3D models did not download').waitFor();
    await context.unroute(models);
    await page.getByRole('button', {name: 'Retry', exact: true}).click();
    await drawn(page, 'Merchant');

    await page.addInitScript(() => {
      const real = HTMLCanvasElement.prototype.getContext;
      HTMLCanvasElement.prototype.getContext = function (type, ...more) { return /webgl/.test(type) ? null : real.call(this, type, ...more); };
    });
    await page.reload();
    await page.getByText('This browser cannot draw 3D').waitFor();
    assert.deepStrictEqual(faults(problems, /ERR_FAILED|CONTEXT_LOST|3D view did not start/), []);
    console.log('states: a lost picture, missing models and a browser without 3D');
  } finally {
    await browser.close();
  }
}

/** A town whose server shares its ground: grass at 64 with a stone wall. */
class LandServer extends TownServer {
  constructor(options = {}) {
    super({scopes: ['read', 'terrain'], ...options});
    this.blocks = [];
    this.position = {active: false};
  }

  answer(url, request) {
    if (url.origin !== this.at || request.headers().authorization === undefined) return super.answer(url, request);
    const ask = name => url.searchParams.get(name);
    if (url.pathname.endsWith('/v1/capabilities')) return {json: {features: {terrain: {available: true}}}};
    if (url.pathname.endsWith('/v1/terrain/position')) return {json: this.position};
    if (url.pathname.endsWith('/v1/terrain/surface')) return {json: {}};
    if (!url.pathname.endsWith('/v1/terrain/blocks')) return super.answer(url, request);
    const [cx, cz, y, height] = ['cx', 'cz', 'y', 'height'].map(name => Number(ask(name))), cells = [];
    this.blocks.push(`${cx} ${cz} from ${y}`);
    for (let level = y; level < y + height; level++) {
      for (let z = 0; z < 16; z++) for (let x = 0; x < 16; x++) cells.push(level < 64 ? 1 : level < 66 && cz * 16 + z === -6 ? 2 : 0);
    }
    const data = Buffer.alloc(cells.length / 4);
    cells.forEach((cell, at) => { data[at >> 2] |= cell << (at % 4 * 2); });
    return {json: {world: ask('world'), cx, cz, y, height, status: 'ok', hash: `${cx},${cz},${y}`, palette: ['minecraft:air', 'minecraft:grass_block[snowy=false]', 'minecraft:stone'], bits: 2, data: data.toString('base64')}};
  }
}

/** The ground of the server stands under the figure, and is asked for once. */
async function terrain({width, dark}) {
  const server = new LandServer();
  server.put('npc', 'town/guard', npc('guard', 'Guard'));
  server.put('npc', 'town/baker', npc('baker', 'Baker', 3.5));
  const {browser, page, problems} = await openPaired(server, {width, dark, coarse: width < 760, storage: advanced});
  try {
    await show(page, '/npc/town%2Fguard');
    await page.getByRole('main').getByRole('heading', {name: 'Guard'}).first().waitFor();
    await preview(page);
    await drawn(page, 'Guard');
    const wall = () => pixels(page, (r, g, b) => Math.abs(r - g) < 12 && Math.abs(g - b) < 12 && r > 60 && r < 190);
    await page.waitForFunction(() => Number(document.querySelector('[data-stage]').dataset.land) > 0);
    await page.getByText('Loading terrain').waitFor({state: 'detached'});
    await drawn(page, 'Guard');
    const grounded = await wall();
    const asked = server.blocks.length;
    assert.strictEqual(new Set(server.blocks).size, asked, `a chunk was asked for twice: ${server.blocks.join(', ')}`);
    await page.getByRole('button', {name: 'More for the view', exact: true}).click();
    await page.getByRole('menuitemcheckbox', {name: 'Terrain'}).click();
    await page.keyboard.press('Escape');
    await drawn(page, 'Guard');
    const bareGround = await wall();
    assert(bareGround + 2000 < grounded, `the ground stays: ${grounded} gray pixels, then ${bareGround}`);
    await page.getByRole('button', {name: 'More for the view', exact: true}).click();
    await page.getByRole('menuitemcheckbox', {name: 'Terrain'}).click();
    await page.keyboard.press('Escape');
    await show(page, '/npc/town%2Fbaker');
    await page.getByRole('main').getByRole('heading', {name: 'Baker'}).first().waitFor();
    await preview(page);
    await drawn(page, 'Baker');
    await show(page, '/npc/town%2Fguard');
    await page.getByRole('main').getByRole('heading', {name: 'Guard'}).first().waitFor();
    await preview(page);
    await drawn(page, 'Guard');
    assert.strictEqual(new Set(server.blocks).size, server.blocks.length, 'ground that is here was asked for again');
    server.position = {active: true, world: 'world', x: 2.5, y: 64, z: 1.5};
    await page.waitForFunction(() => document.body.innerHTML.includes('Now at 2, 64, 1 in world'), null, {timeout: 20000});
    assert(await page.evaluate(() => document.documentElement.scrollWidth <= innerWidth), 'the page is wider than the window');
    assert.deepStrictEqual(faults(problems, /404/), []);
    console.log(`terrain: ${server.blocks.length} chunks once at ${width} px`);
  } finally {
    await browser.close();
  }
}

/** The 60 nearest of 70 are drawn, none before the name of the subject, and one opens. */
async function neighbours({width, dark}) {
  const server = new LandServer();
  const at = (id, name, x, z, more = {}) => {
    const file = npc(id, name, x);
    server.put('npc', `town/${id}`, {...file, uuid: `00000000-0000-4000-8000-${Buffer.from(id).toString('hex').padStart(12, '0').slice(-12)}`, position: {...file.position, z}, ...more});
  };
  at('subject', 'Subject', 0, 0);
  for (let each = 0; each < 40; each++) at(`n${each}`, `Near ${each}`, Math.cos(each * 2.4) * (1.5 + each * .1), Math.sin(each * 2.4) * (1.5 + each * .1));
  for (let each = 0; each < 30; each++) at(`f${each}`, `Far ${each}`, Math.cos(each * 2.4) * (10 + each * .15), Math.sin(each * 2.4) * (10 + each * .15));
  at('gone', 'Gone', 1, 1, {spawned: false});
  at('away', 'Away', 100, 0);
  const {browser, page, problems} = await openPaired(server, {width, dark, coarse: width < 760, storage: advanced});
  try {
    await show(page, '/npc/town%2Fsubject');
    await page.getByRole('main').getByRole('heading', {name: 'Subject'}).first().waitFor();
    await preview(page);
    await page.getByRole('button', {name: '60 of 70 nearby', exact: true}).waitFor();
    const now = await drawn(page, 'Subject');
    const [own, others] = [true, false].map(is => now.texts.filter(each => (each.key === 'npc/name') === is));
    assert(own.length === 1 && inside(own[0], now.area), `the name of the subject leaves the picture: ${JSON.stringify(own)}`);
    assert(others.length > 5, `only ${others.length} names of others`);
    for (const other of others) assert(!overlaps(own[0], other), `${other.text} covers the name of the subject`);
    await page.getByRole('button', {name: 'More for the view', exact: true}).click();
    await page.getByRole('menuitem', {name: 'Radius', exact: true}).click();
    await page.getByRole('menuitemradio', {name: '8 blocks'}).click();
    while (await page.getByRole('menu').count()) {
      await page.keyboard.press('Escape');
      await page.waitForTimeout(200);
    }
    await page.getByRole('button', {name: '40 nearby', exact: true}).waitFor();

    const area = (await facts(page)).area, card = page.getByRole('button', {name: 'Open', exact: true});
    for (let x = area.left + 12; x < area.right - 12 && !await card.count(); x += 14) await page.mouse.click(x, (area.top + area.bottom) / 2 + 20);
    await card.click();
    await page.waitForFunction(() => /\/npc\/town%2Fn\d+/.test(location.hash));
    await preview(page);
    await page.getByRole('button', {name: 'More for the view', exact: true}).click();
    await page.getByRole('menuitemcheckbox', {name: 'Nearby'}).click();
    await page.keyboard.press('Escape');
    await page.getByRole('button', {name: /nearby$/}).waitFor({state: 'detached'});
    assert.deepStrictEqual(faults(problems, /429|404/), []);
    console.log(`neighbours: 60 of 70, ${others.length} names in the picture at ${width} px`);
  } finally {
    await browser.close();
  }
}

/** The rig on its stage: handles, keyframes by the mouse, playback, files. */
async function rig() {
  const {browser, page, problems} = await openTown('rig_editor', {width: 1600});
  try {
    await show(page, '/rig/town%3Agolem');
    let now = await drawn(page, 'Golem');
    await page.locator('#rig-bone-head').click();
    await page.getByRole('radio', {name: 'Move', exact: true}).click();
    const handles = page.locator('[id^=rig-handle-]');
    assert.strictEqual(await handles.count(), 3, 'three handles');
    const boxes = await Promise.all((await handles.all()).map(async each => { const {x, y, width, height} = await each.boundingBox(); return {left: x, top: y, right: x + width, bottom: y + height}; }));
    boxes.forEach((box, index) => {
      assert(inside(box, now.area), `handle ${index} leaves the picture`);
      boxes.slice(index + 1).forEach(other => assert(!overlaps(box, other, 4), 'handles lie on each other'));
    });
    await page.getByRole('tab', {name: 'Bone', exact: true}).click();
    const pivot = page.getByRole('spinbutton', {name: /Pivot X/}), rest = await pivot.inputValue();
    await page.mouse.move(...centre(boxes[0]));
    await page.mouse.down();
    await page.mouse.move(centre(boxes[0])[0] + 40, centre(boxes[0])[1] + 6, {steps: 5});
    await page.mouse.up();
    await page.waitForFunction(([id, old]) => document.getElementById(id).value !== old, [await pivot.getAttribute('id'), rest]);

    await show(page, '/animation/town%3Agolem%2Fwalk');
    await page.locator('#rig-ruler').waitFor();
    const tick = () => page.locator('#rig-ruler').getAttribute('aria-valuenow').then(Number);
    const ruler = await page.locator('#rig-ruler').boundingBox();
    await page.mouse.click(ruler.x + ruler.width / 2, ruler.y + ruler.height / 2);
    assert(Math.abs(await tick() - 10) <= .5, `a press in the middle of the ruler is tick ${await tick()}`);
    const line = await page.locator('#rig-line-1').boundingBox(), mark = await page.locator('#rig-key-1-1').boundingBox();
    await page.mouse.move(mark.x + mark.width / 2, mark.y + mark.height / 2);
    await page.mouse.down();
    await page.mouse.move(mark.x + mark.width / 2 + line.width / 20 * 2, mark.y + mark.height / 2, {steps: 6});
    await page.mouse.up();
    await page.getByRole('button', {name: /head.* keyframe at tick 7$/}).waitFor();
    await page.keyboard.press('Space');
    const frames = (await facts(page)).frames;
    await page.waitForFunction(old => Number(document.querySelector('[data-stage]').dataset.frames) > old + 5, frames);
    await page.keyboard.press('Space');

    const download = page.waitForEvent('download');
    await page.getByRole('button', {name: 'More for this file', exact: true}).click();
    await page.getByRole('menuitem', {name: 'Download server files'}).click();
    assert(/\.zip$/.test((await download).suggestedFilename()), 'the server files are no zip');
    const chooser = page.waitForEvent('filechooser');
    await page.getByRole('button', {name: 'More for this file', exact: true}).click();
    await page.getByRole('menuitem', {name: 'Import .bbmodel'}).click();
    await (await chooser).setFiles(path.join(fixtures, 'bbmodel/robot.bbmodel'));
    await page.waitForFunction(() => /\/rig\/.*robot/.test(location.hash));
    now = await drawn(page, 'Robot');
    assert((await colors(page)).size > 12, 'the model from Blockbench is not drawn');
    assert.strictEqual(now.canvases, 1, 'canvases');
    assert.deepStrictEqual(problems, []);
    console.log('rig: handles, keyframes, playback, zip and Blockbench');
  } finally {
    await browser.close();
  }
}

/** Items have the picture that the game draws in a slot. */
async function items() {
  const {browser, page, problems} = await openTown('rig_editor');
  try {
    await show(page, '/rig/town%3Agolem');
    await page.locator('#rig-bone-arm').click();
    await page.getByRole('tab', {name: 'Bone', exact: true}).click();
    await page.locator('img[data-item="minecraft:stick"]').first().waitFor();
    await page.getByRole('button', {name: 'Item, Stick', exact: true}).click();
    // A shulker box and a shield have no texture of their own: the game builds them.
    for (const [word, id] of [['shulker', 'shulker_box'], ['shield', 'shield'], ['sword', 'diamond_sword']]) {
      await page.keyboard.press('ControlOrMeta+a');
      await page.keyboard.type(word);
      await page.locator(`img[data-item="minecraft:${id}"]`).first().waitFor();
    }
    const pictures = await page.locator('img[data-item]').evaluateAll(all => all.map(each => [each.dataset.item, each.complete && each.naturalWidth > 0]));
    assert(pictures.length > 5, `only ${pictures.length} pictures`);
    assert.deepStrictEqual(pictures.filter(([, there]) => !there), [], 'pictures that did not come');
    assert.deepStrictEqual(problems, []);
    console.log(`items: ${pictures.length} pictures`);
  } finally {
    await browser.close();
  }
}

/** One finger scrolls the page over a stage, and the picture has room. */
async function phone() {
  const {browser, context, page, problems} = await openTown('npc_preview', {width: 390, height: 480, coarse: true, dark: false});
  try {
    await show(page, '/npc/players%2Fmerchant');
    await preview(page);
    const now = await drawn(page, 'Merchant');
    assert(now.height >= 240, `the picture is ${now.height} px high`);
    const scroller = () => page.evaluate(() => {
      for (let box = document.querySelector('[data-stage]'); box; box = box.parentElement) if (box.scrollHeight > box.clientHeight + 1 && /auto|scroll/.test(getComputedStyle(box).overflowY)) return box.scrollTop;
      return null;
    });
    assert.strictEqual(await scroller(), 0, 'nothing to scroll');
    await page.evaluate(() => document.addEventListener('scroll', event => { window.scrolled = event.target.scrollTop; }, {capture: true, passive: true}));
    const touch = await context.newCDPSession(page), [x, y] = centre(now.area);
    const send = (type, ...points) => touch.send('Input.dispatchTouchEvent', {type, touchPoints: points.map(([left, top]) => ({x: left, y: top}))});
    await send('touchStart', [x, y]);
    for (let up = 8; up <= 80; up += 8) await send('touchMove', [x, y - up]);
    await send('touchEnd');
    await page.waitForFunction(() => window.scrolled > 20, null, {timeout: 3000}).catch(() => assert.fail('a swipe over the stage did not scroll the page'));
    assert.deepStrictEqual(problems, []);
    console.log('phone: a swipe over the stage scrolls the page');
  } finally {
    await browser.close();
  }
}

const checks = {
  bodies: async () => { await bodies({width: 1440, dark: true}); await bodies({width: 390, dark: false}); },
  camera,
  looks: async () => { await looks({width: 1440, dark: true}); await looks({width: 390, dark: false}); },
  skins,
  states,
  terrain: async () => { await terrain({width: 1440, dark: true}); await terrain({width: 390, dark: false}); },
  neighbours: async () => { await neighbours({width: 1440, dark: true}); await neighbours({width: 390, dark: false}); },
  rig,
  items,
  phone,
};

(async () => {
  const wanted = process.argv.slice(2);
  for (const [name, check] of Object.entries(checks)) if (!wanted.length || wanted.includes(name)) await check();
})().catch(error => {
  console.error(error);
  process.exitCode = 1;
});
