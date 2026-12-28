// What only a real browser has: folders and zips of the disk, the storage
// behind a reload, two pages on one workspace, a workspace of 1200 files, a
// pairing link in the address and a server that answers over HTTP and a
// socket, or through the relay, and that imports a save.
//   node tool/checks/server.cjs [name of one check]
//   SHOTS_DIR=folder  keeps pictures of the large workspace and the import
const assert = require('assert');
const fs = require('fs');
const os = require('os');
const path = require('path');

const {open} = require('../page.cjs');
const {startAction, workspaceOpen, waitOnline, stored} = require('./support/shell.cjs');
const {TownServer, npc, openPaired} = require('./support/town_server.cjs');
const {openZip} = require('./support/zip.cjs');

const fixtures = path.resolve(__dirname, '../../../schema/fixtures');

const picture = (page, name) => process.env.SHOTS_DIR && page.screenshot({path: path.join(process.env.SHOTS_DIR, `${name}.png`)});

/** The lines of the console that no check caused itself. */
const faults = (problems, known) => problems.filter(line => !known.test(line));

const overflow = page => page.evaluate(() => document.documentElement.scrollWidth - innerWidth);
const place = page => page.getByRole('spinbutton', {name: 'Position X', exact: true});
const setPlace = async (page, x) => {
  await place(page).click();
  await page.keyboard.press('ControlOrMeta+a');
  await page.keyboard.type(x);
  await page.keyboard.press('Tab');
};
const waitForPlace = (page, x) => page.waitForFunction(([label, wanted]) => [...document.querySelectorAll('input')].some(each => each.value === wanted && (each.ariaLabel || each.labels?.[0]?.textContent || '').includes(label)), ['Position X', x]);
const show = (page, address) => page.evaluate(hash => { location.hash = hash; }, address);

async function pickFrom(page, name, files) {
  const chooser = page.waitForEvent('filechooser');
  await startAction(page, name);
  await (await chooser).setFiles(files);
  return workspaceOpen(page);
}

/** A folder comes in, a reload keeps it, and its zip holds the same files. */
async function filesOfTheDisk() {
  const scratch = fs.mkdtempSync(path.join(os.tmpdir(), 'animus-check-'));
  const {browser, page, problems} = await open({hosted: true, dark: false, storage: {'animus.mode': 'advanced'}});
  try {
    const address = await pickFrom(page, 'Open folder', path.join(fixtures, 'export'));
    await show(page, `${address}/npc/examples%2Fgreeter`);
    await setPlace(page, '12.5');
    await stored(page);
    await page.reload();
    await waitForPlace(page, '12.5');
    assert(page.url().includes(address), 'a reload left the workspace');

    const download = page.waitForEvent('download');
    await page.getByRole('button', {name: 'Export zip', exact: true}).click();
    const zip = path.join(scratch, 'out.zip');
    await (await download).saveAs(zip);
    await page.goto('https://editor.test/#/');
    const again = await pickFrom(page, 'Open zip', zip);
    assert.notStrictEqual(again, address, 'the zip opened no workspace of its own');
    await show(page, `${again}/npc/examples%2Fgreeter`);
    await waitForPlace(page, '12.5');
    await page.goto('https://editor.test/#/');
    const counts = await page.getByRole('group', {name: 'In this browser'}).getByText(/^\d+ files$/).allTextContents();
    assert.strictEqual(new Set(counts).size, 1, `the zip lost files: ${counts}`);
    assert.deepStrictEqual(problems, []);
    console.log(`files of the disk: ${counts[0]} in, out and in again`);
  } finally {
    await browser.close();
    fs.rmSync(scratch, {recursive: true, force: true});
  }
}

/** Two pages on one workspace follow each other. */
async function twoPages() {
  const {browser, context, page, problems} = await open({hosted: true});
  try {
    const address = await pickFrom(page, 'Open folder', path.join(fixtures, 'export'));
    await show(page, `${address}/npc/examples%2Fgreeter`);
    const other = await context.newPage();
    await other.goto(`https://editor.test/${address}/npc/examples%2Fgreeter`);
    await place(other).waitFor();
    await setPlace(page, '12.5');
    await waitForPlace(other, '12.5');
    await setPlace(other, '20.5');
    await waitForPlace(page, '20.5');
    assert.deepStrictEqual(problems, []);
    console.log('two pages: an edit shows in the other one, both ways');
  } finally {
    await browser.close();
  }
}

/** Opens 1200 NPCs, goes to the last one and finds one by its name. */
async function largeWorkspace({width, dark}) {
  const name = `${width} px, ${dark ? 'dark' : 'light'}`, phone = width < 760;
  const files = Object.fromEntries(Array.from({length: 1200}, (_, at) => {
    const id = `n${String(at).padStart(4, '0')}`, group = `quarter${String(at % 24).padStart(2, '0')}`;
    const uuid = `00000000-0000-4000-8000-${String(at).padStart(12, '0')}`;
    return [`City/npcs/${group}/${id}.json`, {...npc(id, `Citizen ${at}`, at), uuid, group, revision: 1}];
  }));
  const {browser, page, problems} = await open({hosted: true, width, height: phone ? 844 : 1000, dark, coarse: phone});
  try {
    await openZip(page, files);
    const address = await workspaceAddress(page);
    if (phone) await page.getByRole('button', {name: 'Show list', exact: true}).click();
    const list = page.getByRole('navigation', {name: 'Files'});
    await list.locator('a[href*="/npc/"]').first().waitFor();
    const drawn = await list.locator('a[href*="/npc/"]').count();
    assert(drawn < 200, `${name}: ${drawn} of 1200 rows stand in the page at once`);
    await list.locator('a[href*="/npc/"]').first().focus();
    await page.keyboard.press('End');
    await list.getByRole('link', {name: /^Citizen 1199/}).waitFor();
    // The list of a phone slides in from the side.
    await page.waitForFunction(() => document.activeElement.getBoundingClientRect().left >= 0);
    await picture(page, `large-${width}-end`);

    await list.getByRole('searchbox').fill('Citizen 777');
    await list.getByRole('link', {name: /^Citizen 777/}).click();
    await page.waitForFunction(() => location.hash.endsWith('/npc/quarter09%2Fn0777'));
    if (!phone) {
      await setPlace(page, '12.5');
      await stored(page);
      await page.reload();
      await waitForPlace(page, '12.5');
      assert(page.url().includes(address), `${name}: a reload left the workspace`);
    }
    await picture(page, `large-${width}-found`);
    assert.deepStrictEqual(problems, [], name);
    console.log(`1200 files: ${name}, ${drawn} rows drawn`);
  } finally {
    await browser.close();
  }
}

/** Pairs through a link, applies, meets a change of the server and goes on after a restart. */
async function pairedServer({width, dark, relay}) {
  const name = `${width} px, ${dark ? 'dark' : 'light'}${relay ? ', through the relay' : ''}`, phone = width < 760;
  const server = new TownServer(relay ? {at: null, relay: 'wss://relay.test'} : {});
  server.put('npc', 'town/guard', npc('guard', 'Guard'));
  server.put('npc', 'town/baker', npc('baker', 'Baker', 6.5));
  const {browser, page, problems} = await openPaired(server, {width, height: phone ? 844 : 900, dark, coarse: phone});
  try {
    const visited = await page.evaluate(() => location.href + JSON.stringify(history.state));
    assert(!visited.includes('ANM1'), `${name}: the code stands in the address`);
    const kept = await page.evaluate(() => JSON.stringify({...localStorage}));
    assert(!kept.includes(server.link().slice(5, 60)), `${name}: the code was stored`);

    const address = await workspaceAddress(page);
    await show(page, `${address}/npc/town%2Fguard`);
    if (phone) await page.getByRole('tab', {name: 'Basics', exact: true}).click();
    await setPlace(page, '12.5');
    await page.getByRole('button', {name: /^Apply/}).first().click();
    await page.getByText(/^Applied 1 file/).first().waitFor();
    assert.strictEqual(server.files.get('npc:town/guard').source.position.x, 12.5, name);

    // Both sides change the same field.
    await setPlace(page, '20.5');
    await page.getByRole('contentinfo').getByText('1 file not applied').waitFor();
    server.edit('npc:town/guard', {position: {...server.files.get('npc:town/guard').source.position, x: 30.5}});
    await show(page, `${address}/sync`);
    const changed = page.getByRole('group', {name: 'Changed on the server'}).getByRole('button', {name: /^Guard/}).first();
    await changed.click();
    await page.getByRole('heading', {name: /^Compare/}).waitFor();
    assert(await overflow(page) <= 0, `${name}: Compare is wider than the window`);
    await page.getByRole('button', {name: 'Take server', exact: true}).click();
    await page.getByText('Everything applied').first().waitFor();

    await server.leave();
    await page.getByRole('contentinfo').getByText('Not reachable', {exact: true}).first().waitFor();
    server.comeBack();
    await waitOnline(page, 40000);
    // The browser writes a line for every request that a server refuses.
    assert.deepStrictEqual(faults(problems, /404|ERR_FAILED|WebSocket/), [], name);
    console.log(`paired server: ${name}`);
  } finally {
    await browser.close();
  }
}

/** A save goes to the server, which converts it, installs it and takes it back. Every wait says what it waits for. */
async function importOnServer({width, dark}) {
  const name = `${width} px, ${dark ? 'dark' : 'light'}`, phone = width < 760;
  const server = new TownServer();
  const {browser, page, problems} = await openPaired(server, {width, height: phone ? 844 : 900, dark, coarse: phone});
  const step = async (place, word, press) => {
    const release = server.hold(place);
    await press();
    await page.getByText(word).or(page.getByRole('button', {name: word})).first().waitFor();
    assert(await overflow(page) <= 0, `${name}: "${word}" makes the page wider than the window`);
    await picture(page, `import-${width}-${String(word).replace(/\W+/g, '-').toLowerCase()}`);
    release();
  };
  const press = label => () => page.getByRole('button', {name: label, exact: true}).click();
  const confirm = label => async () => {
    await press(label)();
    await page.getByRole('dialog').or(page.getByRole('alertdialog')).getByRole('button', {name: label, exact: true}).click();
  };
  try {
    await show(page, `${await workspaceAddress(page)}/import`);
    await page.getByRole('button', {name: /^Saves on my server/}).first().click();
    await page.getByRole('button', {name: /^Upload instead/}).click();
    const chooser = page.waitForEvent('filechooser');
    await page.getByRole('button', {name: /^Choose: Citizens save/}).click();
    await (await chooser).setFiles({name: 'saves.yml', mimeType: 'text/yaml', buffer: fs.readFileSync(path.join(fixtures, 'citizens/traits.yml'))});
    await step('/v1/imports', 'Sending file 1 of 1', press('Convert'));
    await page.getByRole('button', {name: 'Install', exact: true}).waitFor();
    await picture(page, `import-${width}-review`);
    await step(`/v1/imports/${'c'.repeat(64)}/apply`, 'Installing', confirm('Install'));
    await page.getByRole('button', {name: 'Undo on the server', exact: true}).waitFor();
    await step(`/v1/imports/${'c'.repeat(64)}/rollback`, 'Undoing', confirm('Undo on the server'));
    await page.getByText('Rolled back').first().waitFor();
    assert.deepStrictEqual(faults(problems, /404/), [], name);
    console.log(`import on a server: ${name}`);
  } finally {
    await browser.close();
  }
}

const workspaceAddress = page => page.evaluate(() => /^#\/workspace\/[^/?]+/.exec(location.hash)[0]);

/** Converts a Citizens save. Nothing of it leaves the browser. The converters come with the first conversion, which says so when they do not. */
async function conversion({hosted}) {
  const asked = [], parts = /\.part\.js/;
  const {browser, context, page, problems} = await open({hosted, api: url => { if (url.origin !== 'https://editor.test') asked.push(url.href); return null; }});
  let loaded = 0;
  page.on('request', request => { if (parts.test(request.url())) loaded++; });
  try {
    await context.route(parts, route => route.abort());
    await startAction(page, 'Import');
    await page.getByRole('button', {name: /^Citizens/}).first().click();
    const chooser = page.waitForEvent('filechooser');
    await page.getByRole('button', {name: 'Choose: saves.yml'}).click();
    await (await chooser).setFiles({name: 'saves.yml', mimeType: 'text/yaml', buffer: fs.readFileSync(path.join(fixtures, 'citizens/traits.yml'))});
    assert.strictEqual(loaded, 0, 'the converters came before anybody asked for them');
    await page.getByRole('button', {name: 'Convert', exact: true}).click();
    await page.getByText('The converter could not be loaded.').waitFor();
    await context.unroute(parts);
    problems.length = 0;
    await page.getByRole('button', {name: 'Convert', exact: true}).click();
    await page.getByRole('button', {name: 'Next', exact: true}).click();
    const make = page.locator('#import-open');
    await make.waitFor();
    await make.click();
    await workspaceOpen(page);
    assert.deepStrictEqual(asked, [], 'a conversion asked the network');
    assert.deepStrictEqual(problems, []);
    console.log(`import ${hosted ? 'hosted' : 'from disk'}: a Citizens save became a workspace without a request`);
  } finally {
    await browser.close();
  }
}

const checks = {
  files: filesOfTheDisk,
  pages: twoPages,
  large: async () => { await largeWorkspace({width: 1600, dark: true}); await largeWorkspace({width: 390, dark: false}); },
  paired: async () => { await pairedServer({width: 1440, dark: true}); await pairedServer({width: 390, dark: false}); },
  relay: () => pairedServer({width: 1440, dark: false, relay: true}),
  install: async () => { await importOnServer({width: 1600, dark: true}); await importOnServer({width: 390, dark: false}); },
  convert: async () => { await conversion({hosted: true}); await conversion({hosted: false}); },
};

(async () => {
  const only = process.argv[2];
  for (const [name, check] of Object.entries(checks)) if (!only || only === name) await check();
})().catch(error => {
  console.error(error);
  process.exitCode = 1;
});
