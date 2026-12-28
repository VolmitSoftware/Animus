// The rig's animation names: opens the group, looks at the names that the
// server plays by itself, adds the name salute for the wave animation and
// opens it from its row. Offline: the knight is imported unfilmed into a
// blank workspace (see rig.cjs).
const R = require('./rig.cjs');

module.exports = async (L) => {
  const {film: f, page, h} = await R.knightSession(L, '36-rig-animations');
  const panel = R.dock(page);
  f.mark();
  await h.pause(400);
  await h.click(panel.getByRole('button', {name: /^Animation names/}), {ox: 0.3, after: 900});
  await h.hover(panel.getByRole('textbox', {name: 'Name idle'}), 700);
  await h.hover(panel.getByRole('textbox', {name: 'Name walk'}), 500);
  await h.result(1800);
  await h.click(panel.getByRole('button', {name: 'Add name'}), {after: 700});
  const added = panel.getByRole('textbox', {name: /^Name /}).last();
  await h.type(added, 'salute', {clear: true, after: 300});
  await h.key('Enter', 700);
  await h.pick(panel.getByRole('combobox', {name: 'Animation for salute'}), 'Wave', {after: 800});
  await h.hover(panel.getByRole('textbox', {name: 'Name salute'}), 400);
  await h.result(1800);
  await h.click(panel.getByRole('group', {name: 'salute'}).getByRole('button', {name: 'Open Wave'}), {after: 1000});
  await L.opened(page, 'Wave');
  await h.moveTo(page.getByRole('main').getByRole('button', {name: /^Animation, Wave/}), {ox: -0.6, noReveal: true});
  await h.result(2300);
  return L.finish(f, {closing: 'salute now plays the wave animation, and wave is open'});
};
