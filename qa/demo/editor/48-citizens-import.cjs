// Converting a Citizens save in the browser with Import: Citizens as the
// source, choose the file, convert, read the review and its one warning, and
// open the result as a workspace. Nothing is uploaded.
// The save is the converter fixture schema/fixtures/citizens/looks.yml (20 NPCs, one warning).
// Uses no server; the record.cjs --pair link is not needed.
const path = require('node:path');

module.exports = async (L) => {
  const save = path.join(L.REPO, 'schema', 'fixtures', 'citizens', 'looks.yml');
  const f = await L.session({id: '48-citizens-import'});
  const page = await f.start(`${L.SITE}/#/`);
  page.setDefaultTimeout(20000);
  const main = page.getByRole('main');
  await main.getByRole('button', {name: 'Import', exact: true}).waitFor();
  await page.waitForTimeout(1200);
  const h = L.human(f);
  f.mark();
  await h.pause(300);
  await h.click(main.getByRole('button', {name: 'Import', exact: true}), {after: 900});
  await h.click(main.getByRole('group', {name: 'Import from'}).getByRole('button', {name: 'Citizens', exact: true}), {after: 800});
  const chooser = page.waitForEvent('filechooser');
  await h.click(main.getByRole('button', {name: 'Choose: saves.yml'}), {after: 100});
  await (await chooser).setFiles(save);
  await h.hover(main.getByText('looks.yml', {exact: false}).first(), 700);
  await h.click(main.getByRole('button', {name: 'Convert'}), {after: 300});
  await main.getByRole('heading', {name: 'Review'}).waitFor();
  await h.moveTo(main.getByText(/^\d+ NPCs and \d+ behaviors/), {ox: 0.4, oy: 1.1});
  await h.result(1600);
  // Rests under the warning so the cursor does not cover it.
  await h.moveTo(main.getByText(/^NPC #8 \(Big Slime\)/), {ox: 0.5, oy: 1.3});
  await h.result(1800);
  await h.click(main.getByRole('button', {name: 'Next'}), {after: 900});
  await h.hover(main.getByRole('group', {name: 'Citizens'}), 1000);
  await h.click(main.getByRole('button', {name: 'Open workspace'}), {after: 300});
  await L.workspaceHash(page);
  await page.getByText(/^Opened \d+ files/).waitFor();
  await L.clearToasts(page);
  await h.click(L.file(page, 'King'), {after: 1200});
  await h.result(2500);
  return L.finish(f, {closing: 'Converted in the browser: 20 Citizens NPCs, one warning'});
};
