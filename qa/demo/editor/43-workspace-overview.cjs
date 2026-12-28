// A data folder opened as a zip: the notice counts its files and its Show them
// leads to the Overview, the Library lists them by kind, and the Overview opens
// a file that needs a repair.
// No fake server: the zip is built from npc_browser and gui_editors in animus-web/app/test/fixtures as an Animus/ folder.
const fs = require('node:fs');
const os = require('node:os');
const path = require('node:path');
const {execFileSync} = require('node:child_process');

/** Animus.zip holding both fixtures under Animus/, in a fresh temp folder. */
function dataZip(L) {
  const dir = fs.mkdtempSync(path.join(os.tmpdir(), 'animus-43-'));
  const root = path.join(dir, 'Animus');
  for (const name of ['npc_browser', 'gui_editors']) fs.cpSync(path.join(L.REPO, 'animus-web', 'app', 'test', 'fixtures', name), root, {recursive: true});
  execFileSync('zip', ['-qr', 'Animus.zip', 'Animus'], {cwd: dir});
  return path.join(dir, 'Animus.zip');
}

module.exports = async (L) => {
  const zip = dataZip(L);
  const f = await L.session({id: '43-workspace-overview'});
  const page = await f.start(`${L.SITE}/#/`);
  const h = L.human(f);
  const main = page.getByRole('main');
  const open = main.getByRole('button', {name: 'Open zip'});
  await open.waitFor();
  await page.waitForTimeout(2000);
  f.mark();
  await h.pause(800);
  const chooser = page.waitForEvent('filechooser', {timeout: 20000});
  await h.click(open, {after: 300});
  await (await chooser).setFiles(zip);
  await L.workspaceHash(page);
  // Rests left of the notice, so its words stay readable.
  await h.moveTo(page.getByText(/^Opened \d+ files/), {ox: -0.3, noReveal: true});
  await h.pause(1200);
  // The notice goes after a few seconds.
  await h.click(page.getByRole('button', {name: 'Show them'}), {after: 1200, noReveal: true});
  await h.mode('advanced');
  await h.dock('Library');
  await h.hover(page.getByRole('tabpanel', {name: 'Library'}).getByRole('button', {name: /^Chest GUIs/}), 1200);
  const problems = main.getByRole('group', {name: 'Files with problems'});
  await h.hover(problems.getByRole('button', {name: /^Sparkle/}), 1200);
  await h.click(problems.getByRole('button', {name: /^Gloss only/}), {after: 1500});
  await L.opened(page, 'Gloss only');
  const side = page.getByRole('complementary', {name: 'Preview and problems'});
  await h.click(side.getByRole('tab', {name: /^Problems/}), {after: 1200, noReveal: true});
  await h.moveTo(side.getByText(/is not available in Animus/).first(), {ox: 0.5, oy: 1.9});
  await h.result(2200);
  fs.rmSync(path.dirname(zip), {recursive: true, force: true});
  return L.finish(f, {closing: 'The zip opened 22 files; two need a repair, each one click away'});
};
