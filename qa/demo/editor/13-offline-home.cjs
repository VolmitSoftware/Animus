// The start page with no server: its ways in, then an example opened in
// its workspace, and back on the start page a workspace is renamed,
// duplicated, deleted and brought back.
// Offline: no fake server needed.
module.exports = async (L) => {
  const f = await L.session({id: '13-offline-home'});
  const page = await f.start(`${L.SITE}/#/`);
  const h = L.human(f);
  await page.getByRole('button', {name: 'Open folder', exact: true}).waitFor();
  await page.waitForTimeout(1200);
  f.mark();
  await h.hover(page.getByRole('button', {name: 'Open folder', exact: true}), 900);
  await h.hover(page.getByRole('heading', {name: 'Pair a server'}), 900);
  await h.click(page.getByRole('button', {name: 'Shopkeeper', exact: true}), {after: 900});
  await h.click(page.getByRole('button', {name: 'Open Shopkeeper', exact: true}), {after: 1200});
  await L.shell.workspaceOpen(page);
  await L.clearToasts(page);
  await h.result(1800);
  await h.click(page.getByRole('link', {name: 'Animus, all workspaces'}), {after: 1000, noReveal: true});
  const list = page.getByRole('group', {name: 'In this browser'});
  const row = (name) => list.getByRole('button', {name: new RegExp(`^${name} \\d+ files`)});
  const act = async (name, item) => {
    await h.hover(row(name), 500);
    await h.click(list.getByRole('button', {name: `More, ${name}`, exact: true}), {after: 500, noReveal: true});
    await h.click(page.getByRole('menuitem', {name: item}), {after: 800, noReveal: true});
  };
  await act('Examples', 'Rename');
  await h.key('ControlOrMeta+a', 200);
  await page.keyboard.type('Harbor examples', {delay: L.slow(50)});
  await h.pause(L.TYPED_HOLD_MS);
  await h.key('Enter', 900);
  await act('Harbor examples', 'Duplicate');
  await row('Harbor examples copy').waitFor();
  await h.result(1600);
  await act('Harbor examples copy', 'Delete workspace');
  const confirm = page.getByRole('alertdialog');
  await h.moveTo(confirm.getByText('25 files go with it.'), {ox: 1.1, noReveal: true});
  await h.pause(1200);
  await h.click(confirm.getByRole('button', {name: 'Delete workspace'}), {after: 900, noReveal: true});
  await h.click(page.getByRole('button', {name: 'Undo', exact: true}), {after: 900, noReveal: true});
  await row('Harbor examples copy').waitFor();
  await h.moveTo(row('Harbor examples copy'), {ox: 1.1, noReveal: true});
  await h.result(1800);
  return L.finish(f, {closing: 'An example opens as a workspace; workspaces rename, copy and come back'});
};
