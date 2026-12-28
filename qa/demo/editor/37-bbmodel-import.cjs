// Imports qa/demo/stage/assets/knight.bbmodel into a blank workspace from the
// form of a new rig: the rig opens with its bones and six animations, and
// Problems says that the import left the Model Engine hitbox out. Offline:
// the blank workspace is made unfilmed; no fake server needed. The file
// chooser is answered by Playwright, so no system dialog shows.
const R = require('./rig.cjs');

module.exports = async (L) => {
  const f = await L.session({id: '37-bbmodel-import'});
  const ws = await L.blankWorkspace(f.setup, 'Town');
  const page = await f.start(`${L.SITE}/${ws}`);
  await page.getByRole('main').waitFor();
  await L.clearToasts(page);
  await page.waitForTimeout(1000);
  const h = L.human(f);
  f.mark();
  await h.pause(500);
  // Rigs are a kind of the Library in Advanced.
  await h.mode('advanced');
  await h.kind('Rigs');
  await h.click(page.getByRole('button', {name: 'New rig'}).first(), {after: 900});
  const chooser = page.waitForEvent('filechooser');
  await h.click(page.getByRole('dialog', {name: 'New rig'}).getByRole('button', {name: 'Import .bbmodel'}), {after: 300, noReveal: true});
  await h.pause(700);
  await (await chooser).setFiles(R.KNIGHT);
  await R.drawn(L, page);
  // Pointed at from its left, so the cursor does not cover its text.
  await h.moveTo(page.getByText(/^Imported 9 bones and 6 animations/), {ox: -0.2, noReveal: true});
  await h.result(2300);
  await h.click(R.dockTab(page, 'Problems'), {after: 900});
  await h.moveTo(R.dock(page).getByText(/hitbox/).first(), {ox: 0.5, oy: 2.4, noReveal: true});
  await h.result(2300);
  await h.click(R.dockTab(page, 'Bones'), {after: 900});
  await h.click(page.getByRole('main').getByRole('button', {name: /^Animation, /}), {after: 900, noReveal: true});
  await h.hover(page.getByRole('menuitemradio', {name: 'Hurt'}), 700);
  await h.hover(page.getByRole('menuitemradio', {name: 'Walk'}), 900);
  await h.result(1800);
  await h.key('Escape', 500);
  // Rests on the stage's grass, beside the knight rather than over it.
  await h.moveTo(R.stage(page), {ox: 0.22, oy: 0.82, noReveal: true});
  await h.pause(300);
  await h.result(2000);
  return L.finish(f, {closing: 'knight.bbmodel is a rig with 9 bones and 6 animations, without its hitbox'});
};
