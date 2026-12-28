// Types into every field of every file of a town and of the forms for new
// ones, letter by letter. What was typed stands there at once and in its
// order, with the caret behind it, also while the file is still being stored.
//   node tool/checks/typing.cjs [part of an address]
const assert = require('assert');

const {open} = require('../page.cjs');
const {skinPicture} = require('./support/skin.cjs');
const {files, town} = require('./support/town.cjs');
const {openZip} = require('./support/zip.cjs');

const only = process.argv[2] || '';
// The id of a new file leaves out spaces.
const keysFor = ({number, word}) => number ? '12' : word === 'Id' ? 'abc' : 'a b c';

const skins = url => url.hostname === 'textures.minecraft.net' ? {body: skinPicture([20, 160, 90]), headers: {'content-type': 'image/png'}} : null;

(async () => {
  const {browser, page, problems} = await open({api: skins, hosted: true, height: 1000, width: 1600, storage: {'animus.mode': 'advanced'}});
  const main = page.getByRole('main');
  const faults = [];
  let count = 0;

  /** Opens every closed group, and those inside them. */
  const unfold = async () => {
    for (let round = 0; round < 3; round++) {
      const closed = main.locator('button[aria-expanded=false]:not([aria-haspopup]):visible');
      const count = Math.min(await closed.count(), 40);
      if (!count) return;
      for (let at = count - 1; at >= 0; at--) await closed.nth(at).click({timeout: 2000}).catch(() => {});
    }
  };

  const typeInAll = async (name, within = main) => {
    for (const field of await within.locator('input:not([type=checkbox], [type=radio], [type=range], [type=file]), textarea').elementHandles()) {
      const before = await field.evaluate(each => {
        if (!each.isConnected || !each.checkVisibility() || each.disabled || each.readOnly) return null;
        each.focus();
        each.setSelectionRange(each.value.length, each.value.length);
        return {number: each.getAttribute('role') === 'spinbutton', value: each.value, word: each.ariaLabel || each.labels?.[0]?.textContent || each.id};
      });
      if (!before) continue;
      const keys = keysFor(before);
      await page.keyboard.type(keys, {delay: 25});
      const after = await field.evaluate(each => ({caret: each.selectionStart, value: each.value}));
      const wanted = {caret: before.value.length + keys.length, value: before.value + keys};
      if (after.value !== wanted.value || after.caret !== wanted.caret) faults.push(`${name}, ${before.word}: ${JSON.stringify(after)} and not ${JSON.stringify(wanted)}`);
      count++;
      // Takes back a name, or closes a list of suggestions. A form would close.
      if (within === main) await page.keyboard.press('Escape');
    }
  };

  try {
    await openZip(page, town);
    const base = await page.evaluate(() => /^#\/workspace\/[^/?]+/.exec(location.hash)[0]);
    for (const at of files.filter(each => each.includes(only))) {
      await page.evaluate(to => { location.hash = to; }, base + at);
      await main.getByRole('heading', {level: 1}).waitFor();
      await page.waitForTimeout(300);
      const tabs = main.getByRole('tab').filter({visible: true});
      const names = await tabs.allTextContents();
      if (!names.length) {
        await unfold();
        await typeInAll(at);
      }
      for (const [index, tab] of names.entries()) {
        if (await tabs.nth(index).isDisabled()) continue;
        await tabs.nth(index).click();
        await unfold();
        await typeInAll(`${at} ${tab}`);
      }
    }
    for (const at of ['/new/npc', '/new/shop', '/new/behavior', '/new/conversation', '/new/text-animation', '/new/hologram', '/new/rig'].filter(each => each.includes(only))) {
      await page.evaluate(to => { location.hash = to; }, base + at);
      const dialog = page.getByRole('dialog');
      await dialog.waitFor();
      await typeInAll(at, dialog);
      await page.evaluate(to => { location.hash = to; }, base);
      await dialog.waitFor({state: 'detached'});
    }
    assert.deepStrictEqual(faults, []);
    assert.deepStrictEqual(problems, []);
    console.log(`typed into ${count} fields`);
  } finally {
    await browser.close();
  }
})().catch(error => {
  console.error(error);
  process.exitCode = 1;
});
