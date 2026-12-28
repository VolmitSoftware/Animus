// Importing a Citizens save on a paired server with the Import wizard (Advanced): Saves on my
// server as the source, a save uploaded instead of the server's own, the server's report, then
// Install, which asks first and installs the import with its NPCs spawned.
// Needs a real server (ANIMUS_PAIR_LINK) whose pairing may import (a console pairing has every scope).
// The save is the converter fixture schema/fixtures/citizens/looks.yml (20 NPCs in world "world").
// Roll the import back after a take before recording again: /animus import citizens rollback.
const path = require('node:path');

module.exports = async (L) => {
  const save = path.join(L.REPO, 'schema', 'fixtures', 'citizens', 'looks.yml');
  const {film: f, page, h, ws} = await L.pairedSession('49-server-import', {real: true, mode: 'advanced'});
  await page.goto(`${L.SITE}/${ws}/import`);
  const main = page.getByRole('main');
  await L.opened(page, 'Import');
  await page.mouse.move(f.pos.x, f.pos.y);
  await page.waitForTimeout(1200);
  f.mark();
  await h.pause(300);
  await h.click(main.getByRole('group', {name: 'On a paired server'}).getByRole('button', {name: /^Saves on my server/}), {after: 900});
  await h.click(main.getByRole('button', {name: 'Upload instead'}), {after: 700});
  const chooser = page.waitForEvent('filechooser', {timeout: 20000});
  await h.click(main.getByRole('button', {name: 'Choose: Citizens save'}), {after: 100});
  await (await chooser).setFiles(save);
  await h.hover(main.getByText(/^looks\.yml/), 700);
  await h.click(main.getByRole('button', {name: 'Convert', exact: true}), {after: 300, noReveal: true});
  await main.getByText('Ready to install').waitFor();
  await h.moveTo(main.getByText('20 NPCs', {exact: true}), {ox: 1.4});
  await h.result(1600);
  await h.click(main.getByRole('button', {name: 'Server report'}), {after: 500});
  await h.moveTo(main.getByRole('list', {name: 'Server report'}).getByRole('listitem').first(), {ox: 0.5, oy: 4});
  await h.result(2000);
  await h.click(main.getByRole('button', {name: 'Install', exact: true}), {after: 300, noReveal: true});
  const confirm = page.getByRole('alertdialog', {name: /^Install this import on/});
  await confirm.waitFor();
  // Under the question, so the cursor does not cover what the install changes.
  await h.moveTo(confirm.getByText(/NPCs spawn as they were/), {ox: 0.3, oy: 2.2, noReveal: true});
  await h.result(2500);
  await h.click(confirm.getByRole('button', {name: 'Install', exact: true}), {after: 300, noReveal: true});
  const installed = main.getByText('Installed', {exact: true});
  await installed.waitFor();
  await h.moveTo(installed, {ox: 0.5, oy: 2.6});
  await h.result(2500);
  return L.finish(f, {closing: 'Uploaded, reviewed and installed on the server: 20 NPCs'});
};
