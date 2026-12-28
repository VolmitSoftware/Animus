// Renames an NPC, compares it with the server and applies it with a change note (Advanced),
// then undoes the apply on the server.
// Fake server data: --data=test/fixtures/npc_browser (from animus-web/app/).
module.exports = async (L) => {
  const {film: f, page, h} = await L.pairedSession('09-apply-undo', {path: '/npc/town%2Fbaker', mode: 'advanced'});
  await L.opened(page, 'Baker');
  await page.waitForTimeout(1500);
  f.mark();
  await h.pause(300);
  await h.type(page.getByRole('main').getByRole('textbox', {name: 'Name', exact: true}), 'Master Baker', {clear: true, after: 300});
  const line = page.getByRole('contentinfo').getByRole('status');
  await h.hover(line, 900);
  await h.dock('Server');
  const server = page.getByRole('tabpanel', {name: 'Server'});
  await h.click(server.getByRole('button', {name: /^Master Baker/}).first(), {after: 900});
  await L.opened(page, 'Compare Master Baker');
  await h.hover(page.getByRole('list', {name: 'Changed fields'}).getByRole('listitem').first(), 1200);
  await h.type(server.getByRole('textbox', {name: 'Change note'}), 'Rename baker', {after: 300});
  await h.click(page.getByRole('button', {name: 'Apply 1 change'}), {after: 1200, noReveal: true});
  const applied = server.getByRole('group', {name: 'Applied', exact: true});
  await h.hover(applied.getByText('Master Baker'), 900);
  await h.result(1800);
  await L.clearToasts(page);
  await h.click(applied.getByRole('button', {name: /^More, Master Baker/}), {after: 500, noReveal: true});
  await h.click(page.getByRole('menuitem', {name: 'Undo on the server'}), {after: 900, noReveal: true});
  const confirm = page.getByRole('alertdialog', {name: 'Undo this apply on the server?'});
  await h.hover(confirm.getByText(/^1 file goes back/), 1200);
  await h.click(confirm.getByRole('button', {name: 'Undo on the server'}), {after: 1000, noReveal: true});
  await h.hover(line, 600);
  await h.result(2200);
  return L.finish(f, {closing: 'Applied as Master Baker, then undone on the server'});
};
