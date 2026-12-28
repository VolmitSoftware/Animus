// NPC folders in the list: two guards moved to a new folder town/square,
// market renamed to bazaar, then harbor moved into town with its NPCs.
// Selecting several NPCs is Advanced, so the clip switches Mode first.
// Fake server data: --data=../../qa/demo/editor/fixtures/town-deep (from animus-web/app/).
module.exports = async (L) => {
  const {film: f, page, h} = await L.pairedSession('27-npc-folders');
  const list = page.getByRole('navigation', {name: 'Files'});
  await L.file(page, 'Baker').waitFor();
  await page.waitForTimeout(1200);
  f.mark();
  await h.pause(300);
  await h.mode('advanced');
  // A folder exists while it holds NPCs: moving two guards to a typed path makes town/square.
  for (const name of ['North Guard', 'South Guard']) await h.click(L.file(page, name), {after: 400, held: L.PICK_KEY});
  await page.getByRole('heading', {name: '2 NPCs', level: 1}).waitFor();
  await h.pick(page.getByRole('main').getByRole('button', {name: /^Folder,/}), 'Use town/square', {search: 'town/square', after: 1000});
  await h.click(page.getByRole('button', {name: 'Clear the selection'}), {after: 600});
  await h.hover(L.file(page, 'North Guard'), 900);
  await h.result(1600);
  const folder = (name) => list.getByRole('button', {name: new RegExp(`^${name} \\d+ NPCs?`)});
  /** Opens the menu of the folder [name] and presses [item]. */
  const act = async (name, item) => {
    await h.hover(folder(name), 400);
    await h.click(list.getByRole('button', {name: `More, ${name}`, exact: true}), {after: 600, noReveal: true});
    await h.click(page.getByRole('menuitem', {name: item}), {after: 800, noReveal: true});
  };
  await act('market', 'Rename');
  await h.key('ControlOrMeta+a', 200);
  await page.keyboard.type('bazaar', {delay: L.slow(60)});
  await h.pause(L.TYPED_HOLD_MS);
  await h.key('Enter', 1000);
  await h.hover(folder('bazaar'), 900);
  await h.result(1600);
  await act('harbor', 'Move folder');
  const move = page.getByRole('dialog', {name: 'Move the folder harbor'});
  await h.pick(move.getByRole('button', {name: /^To,/}), 'town', {after: 700});
  await h.click(move.getByRole('button', {name: 'Move', exact: true}), {after: 1000});
  await h.hover(L.file(page, 'Ferryman'), 900);
  await h.result(2400);
  return L.finish(f, {closing: 'town/ now holds square/, bazaar/ and harbor/ with its NPCs'});
};
