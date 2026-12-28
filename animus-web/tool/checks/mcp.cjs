// The downloaded animus-mcp.mjs as a process with an MCP client, and the page
// in the browser. No port is opened: the check carries the sockets of the page
// to the process.
//   node tool/checks/mcp.cjs [working, pictures, paired, blocked or disk]
//   SHOTS_DIR=folder  keeps pictures of the panel and those that programs get
const assert = require('assert/strict');
const fs = require('fs');
const os = require('os');
const path = require('path');
const {pathToFileURL} = require('url');

const {open} = require('../page.cjs');
const {TownServer, npc, openPaired} = require('./support/town_server.cjs');
const {town: everything} = require('./support/town.cjs');
const {openZip} = require('./support/zip.cjs');

const port = 28463;
const folder = fs.mkdtempSync(path.join(os.tmpdir(), 'animus-mcp-'));
const running = new Set();
let Program;

const town = {
  'Town/npcs/town/guard.json': {...npc('guard', 'Guard'), revision: 1},
  'Town/npcs/town/baker.json': {...npc('baker', 'Baker', 6.5), revision: 1},
};

const panelOf = page => ({
  mark: page.getByRole('contentinfo').getByRole('button', {name: /^Agent access \(MCP\)/}),
  access: name => page.getByRole('radiogroup', {name: 'Access'}).getByRole('radio', {name}),
  says: text => page.getByRole('status').filter({hasText: text}).first().waitFor(),
});
const picture = (page, name) => process.env.SHOTS_DIR && page.screenshot({path: path.join(process.env.SHOTS_DIR, `mcp-${name}.png`)});

/** Runs [work] on an open page. The sockets of the page go to the program that was started last. */
async function visit({browser, context, page, problems}, origin, work) {
  const programs = {now: null, dialled: 0};
  context.setDefaultTimeout(10000);
  const start = file => {
    programs.now = new Program(file, port);
    running.add(programs.now);
    return programs.now;
  };
  const download = async () => {
    const [saved] = await Promise.all([
      page.waitForEvent('download'), page.getByRole('button', {name: 'Download animus-mcp.mjs'}).click(),
    ]);
    assert.equal(saved.suggestedFilename(), 'animus-mcp.mjs');
    const file = path.join(folder, `${fs.readdirSync(folder).length}.mjs`);
    await saved.saveAs(file);
    return file;
  };
  try {
    await context.routeWebSocket(`ws://127.0.0.1:${port}/mcp`, line => {
      programs.dialled += 1;
      return programs.now ? programs.now.carry(line, origin) : line.close();
    });
    // The route of a socket holds for pages that load after it.
    await page.reload();
    await work({context, page, panel: panelOf(page), programs, start, download});
    assert.deepEqual(problems.filter(line => !/Failed to load resource/.test(line)), []);
  } finally {
    await browser.close();
  }
}

const hello = {protocolVersion: '2025-11-25', capabilities: {}, clientInfo: {name: 'check', version: '1'}};
const data = result => {
  assert.notEqual(result.isError, true, JSON.stringify(result.content));
  return result.structuredContent;
};
const refused = (result, words) => {
  assert.equal(result.isError, true, JSON.stringify(result.structuredContent));
  assert.match(result.content[0].text, words);
};

/** The image of an answer, and how many colors it has. */
async function imageOf(page, name, result) {
  const {width, height} = data(result), image = result.content.find(each => each.type === 'image');
  assert.equal(image?.mimeType, 'image/png', `${name} has no image`);
  if (process.env.SHOTS_DIR) fs.writeFileSync(path.join(process.env.SHOTS_DIR, `mcp-${name}.png`), Buffer.from(image.data, 'base64'));
  const seen = await page.evaluate(async text => {
    const bitmap = await createImageBitmap(new Blob([Uint8Array.from(atob(text), letter => letter.charCodeAt(0))], {type: 'image/png'}));
    const context = new OffscreenCanvas(bitmap.width, bitmap.height).getContext('2d');
    context.drawImage(bitmap, 0, 0);
    const {data: pixels} = context.getImageData(0, 0, bitmap.width, bitmap.height), colors = new Set();
    for (let at = 0; at < pixels.length; at += 4) colors.add(pixels[at] << 16 | pixels[at + 1] << 8 | pixels[at + 2]);
    return {width: bitmap.width, height: bitmap.height, colors: colors.size, clear: pixels.some((value, at) => at % 4 === 3 && value < 255)};
  }, image.data);
  assert.deepEqual([seen.width, seen.height], [width, height], `${name}: the size`);
  assert.ok(!seen.clear, `${name} can be seen through`);
  assert.ok(seen.colors > 30, `${name} has ${seen.colors} colors`);
  return image.data;
}

const guard = 'npcs/town/guard.json', baker = 'npcs/town/baker.json';

const working = async () => visit(await open({hosted: true, width: 1600, height: 1000, locale: 'en-US'}), 'https://editor.test', async ({context, page, panel, programs, start, download}) => {
  // A granted permission would deny all others, the one for this computer too.
  await page.evaluate(() => {
    navigator.clipboard.writeText = async text => { window.copied = text; };
  });
  assert.equal(await panel.mark.count(), 0, 'the access is offered without a workspace');
  await openZip(page, town);
  await panel.mark.click();
  assert.equal(await panel.access('Off').getAttribute('aria-checked'), 'true');
  assert.equal(programs.dialled, 0, 'a page without access connects to nothing');
  const file = await download();
  await page.getByRole('button', {name: 'Copy command'}).click();
  assert.match(await page.evaluate(() => window.copied), /^node .*animus-mcp\.mjs/);

  await panel.access('Read only').click();
  await panel.says('Waiting for animus-mcp.mjs');
  const program = start(file);
  assert.equal((await program.ask('initialize', hello)).result.serverInfo.name, 'animus-mcp');
  await page.getByRole('button', {name: 'Try now'}).click();
  await panel.says('Connected');
  await picture(page, 'panel-1600');
  // The program takes the file away from the other users of the computer.
  if (process.platform !== 'win32') assert.equal(fs.statSync(file).mode & 0o077, 0);

  // Every tool that reads.
  const names = (await program.ask('tools/list')).result.tools.map(tool => tool.name);
  const project = data(await program.call('animus_project'));
  assert.equal(project.files.npc, 2);
  assert.equal(data(await program.call('animus_list')).items.length, 2);
  const asked = new Set(['animus_project', 'animus_list']);
  for (const [name, args] of [
    ['animus_search', {query: 'guard'}], ['animus_read', {path: guard, at: '/position'}], ['animus_schema', {kind: 'npc'}],
    ['animus_catalog', {kind: 'items', query: 'lantern'}], ['animus_references', {path: guard}], ['animus_validate'], ['animus_views'], ['animus_viewport'], ['animus_render', {path: guard}],
  ]) {
    data(await program.call(name, args));
    asked.add(name);
  }
  const resource = await program.ask('resources/read', {uri: `animus://files/${guard}`});
  assert.equal(JSON.parse(resource.result.contents[0].text).value.name, 'Guard');

  // Read only tries an edit and makes none.
  const change = (value, more = {}) => ({changes: [{path: guard, op: 'replace', at: '/name', value}], ...more});
  let {revision} = data(await program.call('animus_project'));
  data(await program.call('animus_edit', {revision, ...change('Captain', {dryRun: true})}));
  refused(await program.call('animus_edit', {revision, ...change('Captain')}), /Edit draft/);

  await panel.access('Edit draft').click();
  await panel.says('Connected');
  await page.keyboard.press('Escape');
  data(await program.call('animus_open', {path: guard, tab: 'basics'}));
  const field = page.getByRole('main').getByRole('textbox', {name: 'Name', exact: true});
  await field.waitFor();
  ({revision} = data(await program.call('animus_edit', {revision, ...change('Captain')})));
  await page.getByText('A program changed Captain').waitFor();
  assert.equal(await field.inputValue(), 'Captain');
  refused(await program.call('animus_edit', {revision: '0-0', ...change('Watchman')}), /Stale revision/);
  refused(await program.call('animus_edit', {revision, changes: [{path: guard, op: 'replace', at: '/position/x', value: 'far'}]}), /^Not changed\./);

  // While the person types, a program waits.
  await field.click();
  await field.fill('Night watch');
  refused(await program.call('animus_edit', {revision, ...change('Watchman')}), /Finish the current editor action/);
  assert.equal(await field.inputValue(), 'Night watch');
  await field.blur();
  ({revision} = data(await program.call('animus_project')));
  refused(await program.call('animus_undo', {revision}), /No matching edit/);
  ({revision} = data(await program.call('animus_edit', {revision, ...change('Watchman')})));
  ({revision} = data(await program.call('animus_undo', {revision})));
  assert.equal(await field.inputValue(), 'Night watch', 'an undo of the program takes back what the person typed');
  ({revision} = data(await program.call('animus_redo', {revision})));
  assert.equal(await field.inputValue(), 'Watchman');

  // A behavior is made, tried, renamed and deleted.
  ({revision} = data(await program.call('animus_create', {revision, path: 'behaviors/town/greet.json'})));
  ({revision} = data(await program.call('animus_rename', {revision, path: baker, to: 'npcs/town/miller.json'})));
  const run = data(await program.call('animus_test', {path: 'behaviors/town/greet.json'}));
  assert.ok(run.runs[0].steps.length > 0);
  ({revision} = data(await program.call('animus_delete', {revision, path: 'behaviors/town/greet.json'})));
  assert.deepEqual(data(await program.call('animus_list')).items.map(each => each.path).sort(), [guard, 'npcs/town/miller.json']);
  for (const name of ['edit', 'open', 'undo', 'redo', 'create', 'rename', 'test', 'delete']) asked.add(`animus_${name}`);
  assert.deepEqual([...asked].sort(), [...names].sort(), 'a tool was not asked');

  // A second page takes the access, and the first one says so.
  const other = await context.newPage();
  await other.goto(page.url());
  const second = panelOf(other);
  await second.mark.click();
  await second.access('Read only').click();
  await second.says('Connected');
  await panel.mark.click();
  await panel.says('Another page has the access');
  assert.equal(await panel.access('Off').getAttribute('aria-checked'), 'true');
  assert.equal(data(await program.call('animus_project')).access, 'read');
  await other.close();
  await panel.access('Read only').click();
  await panel.says('Connected');

  // The client ends, and another one starts.
  assert.equal(await program.end(), 0);
  await panel.says('Waiting for animus-mcp.mjs');
  start(file);
  await page.getByRole('button', {name: 'Try now'}).click();
  await panel.says('Connected');

  // A new key: the file of before is refused, a new one is not.
  await page.getByRole('button', {name: 'New key'}).click();
  await panel.says('Wrong key');
  start(await download());
  await page.getByRole('button', {name: 'Try now'}).click();
  await panel.says('Connected');

  await page.reload();
  await panel.mark.click();
  assert.equal(await panel.access('Off').getAttribute('aria-checked'), 'true', 'access is on after a reload');
});

/** Every kind of picture, and the page that keeps its own meanwhile. */
const pictures = async () => visit(await open({hosted: true, width: 1600, height: 1000, locale: 'en-US', reducedMotion: 'reduce'}), 'https://editor.test', async ({page, panel, start, download}) => {
  await openZip(page, everything);
  await panel.mark.click();
  const program = start(await download());
  await panel.access('Edit draft').click();
  await panel.says('Connected');
  await page.keyboard.press('Escape');
  const render = async (name, args) => {
    const result = await program.call('animus_render', args);
    const answer = data(result);
    if (process.env.SHOTS_DIR) console.log(name, JSON.stringify({...answer, png: undefined}));
    return imageOf(page, name, result);
  };

  // No stage has been on the page yet, so each picture gets a canvas for itself.
  for (const name of ['npc', 'npc']) await render(name, {path: 'npcs/town/baker.json'});

  data(await program.call('animus_open', {path: 'npcs/town/baker.json', dock: 'preview'}));
  const stage = page.locator('[data-stage]').first();
  await page.waitForFunction(() => document.querySelector('[data-stage]')?.dataset.unbuilt === '0');
  await page.waitForTimeout(500);
  const before = await stage.screenshot(), size = await stage.boundingBox();
  await imageOf(page, 'viewport', await program.call('animus_viewport'));
  const drawn = new Map();
  for (const [name, args] of Object.entries({
    front: {path: 'npcs/town/baker.json'}, player: {path: 'npcs/town/baker.json', player: true, turn: 60, tilt: 25},
    night: {path: 'npcs/town/baker.json', time: 18000, width: 640, height: 640}, near: {path: 'npcs/town/baker.json', zoom: 2.5},
    stand: {path: 'npcs/armour/diamond-stand.json'}, group: {path: 'groups/watch.json'}, rig: {path: 'rigs/town/golem.json'},
    walk: {path: 'animations/town/golem/walk.json', tick: 8}, hologram: {path: 'gui/holograms/town/welcome.json'},
    menu: {path: 'gui/menus/town/hub.json', tick: 20}, 'menu-beside': {path: 'gui/menus/town/hub.json', tick: 20, turn: 30}, route: {path: 'routes/town-patrol.json'},
    recording: {path: 'recordings/market-loop.json'}, chest: {path: 'gui/inventories/town/board.json'}, words: {path: 'gui/inventories/town/board.json', slot: 13},
    shop: {path: 'shops/town/market.json'}, sell: {path: 'shops/town/market.json', mode: 'sell', width: 480, height: 400},
    largest: {path: 'npcs/town/baker.json', width: 1920, height: 1080},
  })) drawn.set(name, await render(name, args));
  assert.equal(drawn.get('front'), await render('front', {path: 'npcs/town/baker.json'}), 'the same picture is another one');
  assert.equal(new Set(drawn.values()).size, drawn.size, 'two pictures are the same');
  assert.deepEqual(await stage.boundingBox(), size);
  assert.equal(await stage.getAttribute('data-canvases'), '1');
  await page.evaluate(() => new Promise(done => requestAnimationFrame(() => requestAnimationFrame(done))));
  assert.ok(before.equals(await stage.screenshot()), 'the stage on the page has changed');

  // A window of the game shows, and then a map.
  data(await program.call('animus_open', {path: 'gui/inventories/town/board.json'}));
  await page.locator('canvas').first().waitFor();
  await page.waitForTimeout(500);
  await imageOf(page, 'viewport-window', await program.call('animus_viewport'));
  data(await program.call('animus_open', {path: 'routes/town-patrol.json'}));
  await page.getByRole('main').locator('canvas').first().waitFor();
  await page.waitForTimeout(500);
  await imageOf(page, 'viewport-map', await program.call('animus_viewport'));
});

/** With a server: a program changes files, and only Apply sends them. */
const paired = async () => {
  const server = new TownServer();
  server.put('npc', 'town/guard', npc('guard', 'Guard'));
  await visit(await openPaired(server, {width: 1600, height: 1000, locale: 'en-US'}), 'https://editor.test', async ({page, panel, start, download}) => {
    await panel.mark.click();
    const program = start(await download());
    await panel.access('Edit draft').click();
    await panel.says('Connected');
    const project = data(await program.call('animus_project'));
    assert.ok(!JSON.stringify(project).includes('play.test'), 'an address of the server is told');
    data(await program.call('animus_edit', {revision: project.revision, changes: [{path: guard, op: 'replace', at: '/name', value: 'Captain'}]}));
    assert.equal(data(await program.call('animus_list', {kind: 'npc'})).items[0].waits, 'modified');
    assert.deepEqual(server.sent.filter(line => line.startsWith('POST /v1/changes')), [], 'a program sent something to the server');
    assert.equal(server.files.get('npc:town/guard').source.name, 'Guard');
    await picture(page, 'paired');
  });
};

const blocked = async () => visit(await open({hosted: true, locale: 'en-US'}), 'https://editor.test', async ({context, page, panel, programs}) => {
  await context.addInitScript(() => {
    const ask = navigator.permissions.query.bind(navigator.permissions);
    navigator.permissions.query = wanted => {
      if (wanted.name !== 'loopback-network') return ask(wanted);
      window.reach ??= Object.assign(new EventTarget(), {state: 'denied'});
      return Promise.resolve(window.reach);
    };
  });
  await page.reload();
  await openZip(page, town);
  await panel.mark.click();
  await panel.access('Read only').click();
  await panel.says('Blocked by the browser');
  await page.getByText('Allow access to apps on this device').waitFor();
  assert.equal(programs.dialled, 0, 'a page that is blocked tries nothing');
  await page.evaluate(() => {
    window.reach.state = 'granted';
    window.reach.dispatchEvent(new Event('change'));
  });
  await panel.says('Waiting for animus-mcp.mjs');
  assert.equal(programs.dialled, 1);
});

const disk = async () => visit(await open({width: 390, height: 844, coarse: true, locale: 'en-US'}), 'null', async ({page, panel, start, download}) => {
  await openZip(page, town);
  await panel.mark.click();
  await page.getByRole('dialog', {name: 'Agent access (MCP)'}).waitFor();
  const program = start(await download());
  await panel.access('Read only').click();
  await panel.says('Connected');
  assert.equal(data(await program.call('animus_project')).files.npc, 2);
  assert.equal(await page.evaluate(() => document.documentElement.scrollWidth), 390);
  await picture(page, 'panel-390');
});

const parts = {working, pictures, paired, blocked, disk};

(async () => {
  ({Program} = await import(pathToFileURL(path.join(__dirname, '../../mcp_link/program/test/process.mjs')).href));
  const only = process.argv[2];
  assert.ok(!only || parts[only], `no part ${only}`);
  for (const [name, part] of Object.entries(parts)) {
    if (only && only !== name) continue;
    await part();
    console.log(`MCP, ${name}: ok`);
  }
})().catch(error => {
  console.error(error);
  process.exitCode = 1;
}).finally(async () => {
  await Promise.all([...running].map(program => program.end()));
  fs.rmSync(folder, {recursive: true, force: true});
});
