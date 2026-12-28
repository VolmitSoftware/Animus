// The rig's bone tree: adds a child bone under the left arm, names it, then
// moves the name tag under the head. Offline: the knight is imported
// unfilmed into a blank workspace (see rig.cjs); no fake server needed.
const R = require('./rig.cjs');

module.exports = async (L) => {
  const {film: f, page, h} = await R.knightSession(L, '32-rig-tree');
  f.mark();
  await h.pause(400);
  await h.click(R.bone(page, 'arm_l'), {after: 900});
  await h.click(R.dock(page).getByRole('button', {name: 'Add child to arm_l'}), {after: 900});
  // The new bone asks for its name in its row.
  await page.keyboard.type('shield', {delay: L.slow(80)});
  await h.pause(L.TYPED_HOLD_MS);
  await h.key('Enter', 900);
  await h.hover(R.bone(page, 'shield'), 600);
  await h.result(1600);
  await h.click(R.bone(page, 'tag_name'), {after: 700});
  await h.click(R.dockTab(page, 'Bone'), {after: 900});
  await h.pick(R.dock(page).getByRole('combobox', {name: 'Parent'}), 'head', {after: 900});
  await h.click(R.dockTab(page, 'Bones'), {after: 700});
  // Rest on the row beside the bone's name.
  await h.moveTo(R.bone(page, 'tag_name'), {ox: 0.6, noReveal: true});
  await h.pause(400);
  await h.result(2300);
  return L.finish(f, {closing: 'Added shield under arm_l and moved tag_name under head'});
};
