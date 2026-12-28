// Opens a data folder (the town stage's plugins/Animus) as a new workspace,
// then compares it with a paired server on its Server tab (Advanced).
// Fake server data: --data=test/fixtures/npc_browser (from animus-web/app/); the
// browser is paired before filming. The folder pick goes through Playwright's
// file chooser, so no native dialog shows.
const path = require('node:path');

module.exports = async (L) => {
  const folder = path.join(L.REPO, 'qa', 'demo', 'stage', 'town', 'Animus');
  await L.resetFake();
  const f = await L.session({id: '15-data-folder-sync'});
  await L.pair(f.setup);
  const page = await f.start(`${L.SITE}/#/`);
  const h = L.human(f);
  const open = page.getByRole('button', {name: 'Open folder', exact: true});
  await open.waitFor();
  await page.waitForTimeout(1500);
  f.mark();
  await h.hover(open, 900);
  const chooser = page.waitForEvent('filechooser', {timeout: 20000});
  await h.click(open, {after: 100});
  await (await chooser).setFiles(folder);
  await L.shell.workspaceOpen(page);
  const notice = page.getByText(/^Opened \d+ files/).last();
  // Rest just left of the notice, so its words stay readable.
  await h.moveTo(notice, {ox: -0.2, noReveal: true});
  await h.result(2000);
  await L.clearToasts(page);
  await h.mode('advanced');
  await h.dock('Server');
  const server = page.getByRole('tabpanel', {name: 'Server'});
  await h.result(1800);
  return L.finish(f, {closing: 'The town folder is a workspace; its Server tab lists what is new'});
};
