// Goes through the whole editor with a town of every kind of file: each
// screen, each tab, each menu and each dialog, at the width of a desktop, a
// laptop, a tablet and a phone, light and dark, hosted and from disk. Nothing
// may stick out of the window, every control has a name, controls of one kind
// have one height, a layer closes with Escape and gives the focus back, and
// the console stays empty.
//   node tool/walk.cjs         eight runs: each width light and dark
//   node tool/walk.cjs hosted  four runs: each width once, in one theme
//   node tool/walk.cjs [part of a run such as "390 px"] [part of a screen]
//   SHOTS_DIR=folder  keeps a picture of every screen and every layer
const assert = require('assert');
const path = require('path');

const {open} = require('./page.cjs');
const {skinPicture} = require('./checks/support/skin.cjs');
const {town, files} = require('./checks/support/town.cjs');
const {openZip} = require('./checks/support/zip.cjs');

const shots = process.env.SHOTS_DIR;
const [onlyRun = '', onlyScreen = ''] = process.argv.slice(2);

// The screens by their address below the workspace. Tabs and closed groups
// are found on the screen.

const kinds = ['npc', 'route', 'recording', 'skin', 'group', 'behavior', 'pack', 'shop', 'quest', 'inventory', 'menu', 'hologram', 'text-animation', 'presets', 'rig', 'animation', 'server-behaviors'];
const screens = [
  '', '/npcs', '/sync', '/import', '/gone/nowhere',
  ...files,
  ...kinds.map(kind => `/list/${kind}`), '/list/behavior?show=conversations',
];
const dialogs = ['/new', ...kinds.filter(kind => !['pack', 'server-behaviors', 'recording'].includes(kind)).map(kind => `/new/${kind}`), '/new/conversation'];

/** What the page shows that nobody should see. */
const wrongs = page => page.evaluate(() => {
  const seen = each => each.checkVisibility({visibilityProperty: true, opacityProperty: true}) && each.getClientRects().length > 0 && !each.closest('[inert]');
  const short = each => `${each.getAttribute('role') || each.tagName.toLowerCase()} "${(each.ariaLabel || each.textContent || each.id).trim().slice(0, 60)}"`;
  const found = [];
  if (document.documentElement.scrollWidth > innerWidth) found.push(`the page is ${document.documentElement.scrollWidth - innerWidth} px too wide`);
  const styles = new Map();
  const style = each => styles.get(each) ?? (styles.set(each, getComputedStyle(each)), styles.get(each));
  const pushed = [...document.querySelectorAll('div, main, nav, section')].filter(each => each.scrollLeft > 0 && style(each).overflowX === 'hidden');
  for (const each of pushed) found.push(`pushed aside by ${each.scrollLeft} px: ${short(each)}`);
  // Whether a person can bring [each] into sight by scrolling a strip.
  const scrolls = each => each && each !== document.body && (/auto|scroll/.test(style(each).overflowX) && each.scrollWidth > each.clientWidth || scrolls(each.parentElement));
  for (const each of document.querySelectorAll('button, a, input, textarea, [role=button], [role=tab], [role=option], [role^=menuitem], [tabindex="0"]')) {
    if (!seen(each)) continue;
    const {left, right, width} = each.getBoundingClientRect();
    if (width > 1 && (left < -1 || right > innerWidth + 1) && !scrolls(each.parentElement)) found.push(`outside the window: ${short(each)}`);
    if (each.tagName === 'BUTTON' && each.scrollWidth > each.clientWidth + 1 && style(each).overflowX === 'visible' && each.textContent && !scrolls(each)) found.push(`words stick out by ${each.scrollWidth - each.clientWidth} px: ${short(each)}`);
  }
  for (const each of [...document.querySelectorAll('main div')].filter(each => style(each).containerName === 'work-columns' && seen(each))) {
    const columns = [...each.firstElementChild.children].map(column => column.getBoundingClientRect());
    if (columns.length > 1 && columns[0].top === columns[1].top && columns.some(column => column.height === 0)) found.push(`an empty column: ${short(each)}`);
  }
  const ids = [...document.querySelectorAll('[id]')].map(each => each.id);
  for (const id of new Set(ids.filter((id, at) => ids.indexOf(id) !== at))) found.push(`two elements have the id ${id}`);
  if (document.querySelector('select')) found.push('a select of the browser');
  return found;
});

/** The controls that a screen reader has no name for. */
const nameless = async page => (await page.locator('body').ariaSnapshot()).split('\n')
  .filter(line => /^\s*- (button|link|tab|textbox|searchbox|combobox|spinbutton|switch|slider|checkbox|radio|menuitem\w*|option|treeitem|dialog)(?! ")\b/.test(line));

/** How high the controls of each kind are, as [kind, height, name]. The words
 * of a list wrap on a phone, and an entry with a second line is of its own. */
const heights = page => page.evaluate(() => Object.entries({
  ...innerWidth < 760 ? {} : {list: 'button[role=combobox]'}, number: '[role=spinbutton]', segment: '[role=radio]', entry: '[role=option]:has(+ [role=option]):not(:has(> div > :nth-child(2))), [role=menuitemradio]',
}).flatMap(([kind, selector]) => [...document.querySelectorAll(selector)]
  .filter(each => each.checkVisibility({visibilityProperty: true}) && !each.closest('[inert]'))
  .map(each => [kind, Math.round(each.getBoundingClientRect().height), (each.ariaLabel || each.textContent).trim().slice(0, 40)])));

const layerRoles = '[role=menu], [role=dialog], [role=listbox], [role=alertdialog], dialog[open]';

/** Waits until nothing moves. */
const settled = page => page.evaluate(async () => {
  const frame = () => new Promise(done => requestAnimationFrame(done));
  await frame();
  for (let left = 60; left > 0 && document.getAnimations().some(each => each.playState === 'running' && each.effect.getTiming().iterations !== Infinity); left--) await frame();
  await frame();
});

async function walk({hosted, dark, width, height, coarse}) {
  const run = `${width} px, ${dark ? 'dark' : 'light'}, ${hosted ? 'hosted' : 'from disk'}`;
  if (!run.includes(onlyRun)) return;
  const face = {body: skinPicture([20, 160, 90]), headers: {'content-type': 'image/png'}};
  const {browser, page, problems} = await open({
    hosted, dark, width, height, coarse,
    api: url => url.hostname === 'textures.minecraft.net' ? face : null,
  });
  const faults = [], told = new Set(), opened = new Set(), high = new Map();
  let pictures = 0, last = '';
  const look = async name => {
    last = name;
    await settled(page);
    const found = [...await wrongs(page), ...(await nameless(page)).map(line => `no name for ${line.trim()}`), ...problems.splice(0).map(line => `the console says ${line}`)];
    for (const wrong of found) {
      // A fault of a screen shows again under each layer over it.
      if (!told.has(wrong)) faults.push(`${name}: ${wrong}`);
      told.add(wrong);
    }
    for (const [kind, height, word] of await heights(page)) {
      if (!high.has(kind)) high.set(kind, new Map());
      if (!high.get(kind).has(height)) high.get(kind).set(height, `${name} "${word}"`);
    }
    if (shots) await page.screenshot({path: path.join(shots, `${width}-${dark ? 'dark' : 'light'}-${String(++pictures).padStart(3, '0')}-${name.replace(/[^\w]+/g, '-').slice(0, 80)}.png`), animations: 'disabled'});
  };
  const layer = page.locator(layerRoles).filter({visible: true});

  /** Opens every menu, list and window that a control of this screen names. */
  const layers = async (name, within = page) => {
    for (const opener of await within.locator('[aria-haspopup]:visible:not([disabled]):not([aria-disabled=true])').elementHandles()) {
      // A layer that was open before may have changed the rows.
      if (!await opener.isVisible()) continue;
      const word = await opener.evaluate(each => `${each.getAttribute('aria-haspopup')} ${(each.ariaLabel || each.textContent).split(',')[0].trim()}`);
      const key = `${name.split('?')[0].split('/').slice(0, 2).join('/')} ${word}`;
      if (opened.has(key) || opened.has(word) && /workspaces|Theme|Filter/.test(word)) continue;
      opened.add(key).add(word);
      const before = await layer.count();
      await opener.scrollIntoViewIfNeeded();
      await opener.click();
      if (!await layer.nth(before).waitFor({timeout: 10000}).then(() => true, () => false)) {
        // A field with a list of words has none for the one it holds.
        if (!await opener.evaluate(each => each.tagName === 'INPUT' && each.value !== '')) faults.push(`${name}: ${word} opens nothing`);
        continue;
      }
      await look(`${name} ${word}`);
      await page.keyboard.press('Escape');
      if (!await page.waitForFunction(([wanted, roles]) => [...document.querySelectorAll(roles)].filter(each => each.checkVisibility({visibilityProperty: true})).length === wanted,
        [before, layerRoles], {timeout: 10000}).then(() => true, () => false)) {
        faults.push(`${name}: Escape does not close ${word}`);
        return;
      }
      if (!await opener.evaluate(each => each === document.activeElement || each.contains(document.activeElement))) faults.push(`${name}: the focus is not back on ${word}`);
    }
  };

  /** Opens every closed group in the middle, and those inside them. */
  const unfold = async () => {
    for (let round = 0; round < 3; round++) {
      const closed = page.getByRole('main').locator('button[aria-expanded=false]:not([aria-haspopup]):visible');
      const count = Math.min(await closed.count(), 40);
      if (!count) return;
      for (let at = count - 1; at >= 0; at--) await closed.nth(at).click({timeout: 2000}).catch(() => {});
    }
  };

  try {
    await page.locator('#loading').waitFor({state: 'detached'});
    if (!onlyScreen) {
      await look('start');
      await layers('start');
    }
    await openZip(page, town);
    const base = await page.evaluate(() => /^#\/workspace\/[^/?]+/.exec(location.hash)[0]);
    const go = async at => {
      await page.evaluate(to => { location.hash = to; }, base + at);
      await settled(page);
    };
    await page.getByRole('button', {name: 'Dismiss alert'}).first().click({timeout: 5000}).catch(() => {});

    for (const at of screens) {
      if (!at.includes(onlyScreen)) continue;
      const name = at || '/overview';
      await go(at);
      // The file that was open last stays beside a list.
      const file = /^\/[\w-]+\/[^?]+$/.test(at) && !/^\/(list|gone)\//.test(at);
      const tabs = page.getByRole('main').getByRole('tab').filter({visible: true});
      const names = file ? await tabs.allTextContents() : [];
      await look(name);
      await layers(name);
      for (const [index, tab] of names.entries()) {
        // Some wait for a pick, and say so in their tip.
        if (await tabs.nth(index).isDisabled()) continue;
        await tabs.nth(index).click();
        await unfold();
        await look(`${name} ${tab}`);
        await layers(`${name} ${tab}`);
      }
      if (file && !names.length || at === '/import') {
        await unfold();
        await look(`${name} open`);
        await layers(`${name} open`);
      }
      if (file) {
        await go(`${at}?view=code`);
        await look(`${name} code`);
        await go(at);
      }
    }

    for (const at of dialogs) {
      if (!at.includes(onlyScreen)) continue;
      await go('');
      await go(at);
      await page.getByRole('dialog').waitFor();
      await look(at);
      await layers(at, page.getByRole('dialog'));
      await page.keyboard.press('Escape');
      await page.getByRole('dialog').waitFor({state: 'detached'});
    }
    for (const [kind, seen] of high) if (seen.size > 1) faults.push(`${kind}: ${[...seen].map(([height, where]) => `${height} px in ${where}`).join(', ')}`);
    assert.deepStrictEqual(faults, []);
    console.log(`walked: ${run}, ${opened.size} layers`);
  } catch (error) {
    if (!(error instanceof assert.AssertionError)) console.error(`${run}, after ${last}`, faults);
    if (shots) await page.screenshot({path: path.join(shots, `fault-${width}-${dark ? 'dark' : 'light'}.png`)});
    throw error;
  } finally {
    await browser.close();
  }
}

(async () => {
  for (const hosted of [true, false]) {
    for (const [at, width] of [1600, 1024, 768, 390].entries()) {
      // Each width is seen light and dark, one of them from disk. The hosted
      // runs alone still have both themes and all widths.
      const dark = (at % 2 === 0) === hosted;
      await walk({hosted, dark, width, height: width < 760 ? 844 : 1000, coarse: width < 760});
    }
  }
})().catch(error => {
  console.error(error);
  process.exitCode = 1;
});
