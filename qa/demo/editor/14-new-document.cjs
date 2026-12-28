// A new file in a blank browser workspace: N, the Behavior kind and its
// greeter template, read in Simple's plain sentences, then Edit in Advanced
// and the behavior's steps and its code.
// Offline: no fake server needed. The blank workspace is made before filming.
module.exports = async (L) => {
  const f = await L.session({id: '14-new-document'});
  const ws = await L.blankWorkspace(f.setup, 'Harbor town');
  const page = await f.start(`${L.SITE}/${ws}`);
  const h = L.human(f);
  await page.getByText('No files yet').waitFor();
  await page.waitForTimeout(1500);
  await page.evaluate(() => document.activeElement && document.activeElement.blur());
  f.mark();
  await h.hover(page.getByText('No files yet'), 900);
  await h.key('n', 1000);
  await h.click(page.getByRole('dialog', {name: 'New file'}).getByRole('button', {name: /^Behavior/}), {after: 1000, noReveal: true});
  const dialog = page.getByRole('dialog', {name: 'New behavior'});
  await h.hover(dialog.getByRole('combobox', {name: 'Start from'}), 1000);
  await h.click(dialog.getByRole('button', {name: 'Create behavior', exact: true}), {after: 1500});
  await L.opened(page, 'Greeter');
  await L.clearToasts(page);
  await h.hover(page.getByRole('region', {name: 'What it does'}).getByRole('listitem').nth(3), 1200);
  await h.result(1600);
  await h.click(page.getByRole('button', {name: 'Edit in Advanced', exact: true}), {after: 1000});
  await h.result(1800);
  await h.click(page.getByRole('button', {name: 'Show code', exact: true}), {noReveal: true, after: 700});
  await h.result(1800);
  await h.click(page.getByRole('button', {name: 'Hide code', exact: true}), {noReveal: true, after: 700});
  await h.result(1800);
  return L.finish(f, {closing: 'A new greeter behavior: in plain words, as steps and as code'});
};
