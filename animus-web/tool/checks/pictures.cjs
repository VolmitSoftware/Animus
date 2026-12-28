// The pictures of items when the network fails for a moment: an item whose
// texture did not arrive shows letters beside the others, and gets its picture
// by itself once the network is back. The same for the whole pack.
//   node tool/checks/pictures.cjs
const assert = require('assert');

const {open} = require('../page.cjs');
const {startAction, workspaceOpen} = require('./support/shell.cjs');
const {zipOf} = require('./support/zip.cjs');

const guard = {
  schemaVersion: 2, revision: 1, uuid: '00000000-0000-4000-8000-000000000001', id: 'guard', group: 'town', name: 'Guard', type: 'minecraft:player', spawned: true,
  position: {world: 'world', x: 0, y: 64, z: 0, yaw: 0, pitch: 0},
  equipment: {main_hand: {id: 'minecraft:iron_sword', count: 1}, off_hand: {id: 'minecraft:shield', count: 1}},
};

const icon = (page, item) => page.getByRole('main').locator(`img[data-item="minecraft:${item}"]`).first();

/** Opens the guard while what [lost] matches does not arrive, runs [steps], and lets it arrive. */
async function check(name, lost, steps) {
  const {browser, context, page, problems} = await open({hosted: true, storage: {'animus.mode': 'advanced'}});
  try {
    let down = true;
    const failed = [];
    await context.route(lost, route => {
      if (!down) return route.fallback();
      failed.push(route.request().url());
      return route.abort();
    });
    const chooser = page.waitForEvent('filechooser');
    await startAction(page, 'Open zip');
    await (await chooser).setFiles({name: 'Town.zip', mimeType: 'application/zip', buffer: zipOf({'Town/npcs/town/guard.json': guard})});
    const address = await workspaceOpen(page);
    await page.evaluate(hash => { location.hash = hash; }, `${address}/npc/town%2Fguard?tab=look`);
    await steps(page);
    assert(failed.length > 0, `${name}: nothing was asked for`);
    down = false;
    for (const item of ['iron_sword', 'shield']) await icon(page, item).waitFor({timeout: 30000});
    assert.notStrictEqual(await icon(page, 'shield').getAttribute('src'), await icon(page, 'iron_sword').getAttribute('src'), `${name}: both items look the same`);
    assert.deepStrictEqual(problems.filter(each => !/ERR_FAILED/.test(each)), [], name);
    console.log(`pictures: ${name}`);
  } finally {
    await browser.close();
  }
}

(async () => {
  await check('one texture comes late', /\/assets\/mc\/.*\/entity\/shield\//, async page => {
    await icon(page, 'iron_sword').waitFor();
    await page.getByRole('main').getByText('Sh', {exact: true}).first().waitFor();
    assert.strictEqual(await icon(page, 'shield').count(), 0, 'a shield without its texture has a picture');
  });
  await check('the pack comes late', /\/assets\/mc\/[^/]+\/items\.png/, async page => {
    await page.getByRole('main').getByText('Ir', {exact: true}).first().waitFor();
  });
})().catch(error => {
  console.error(error);
  process.exitCode = 1;
});
