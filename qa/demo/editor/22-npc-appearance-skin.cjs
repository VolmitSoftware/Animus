// The skin chooser behind Basics' Change: a saved skin by its face, then a
// built-in skin, with the figure wearing each one before it is taken.
// The built-in skin makes a skin file the fake server does not have yet,
// so its lookup answers 404 once; that is expected.
// Fake server data: --data=../../qa/demo/editor/fixtures/town-deep (from animus-web/app/).
module.exports = async (L) => {
  const {film: f, page, h} = await L.pairedSession('22-npc-appearance-skin');
  await L.file(page, 'Baker').waitFor();
  await page.waitForTimeout(1200);
  f.mark();
  await h.pause(300);
  await h.click(L.file(page, 'Baker'), {after: 1500});
  const change = page.getByRole('button', {name: 'Change the skin'});
  const stage = page.getByRole('img', {name: /^Preview of Baker/});
  const dialog = page.getByRole('dialog', {name: 'Choose a skin'});
  const wear = dialog.getByRole('button', {name: 'Wear', exact: true}).last();
  await h.click(change, {after: 900});
  await h.click(dialog.getByRole('group', {name: 'Saved skins'}).getByRole('button').first(), {after: 1200, noReveal: true});
  await h.click(wear, {after: 1200, noReveal: true});
  // Rest on the stage beside the model, not over it.
  await h.moveTo(stage, {ox: 0.82, oy: 0.7});
  await h.result(2200);
  await h.click(change, {after: 900});
  await h.click(dialog.getByRole('radio', {name: 'Built-in', exact: true}), {after: 800, noReveal: true});
  await h.click(dialog.getByRole('button', {name: /^Smith/}), {after: 1200, noReveal: true});
  await h.click(wear, {after: 1200, noReveal: true});
  await h.moveTo(stage, {ox: 0.82, oy: 0.7});
  await h.result(2400);
  return L.finish(f, {closing: 'Baker wears a saved skin, then the built-in Smith skin'});
};
