// The gizmo on the rig stage: picks the right arm on the model, swings it
// with a Rotate handle, then raises the head with the Move handle; the panel
// of the bone shows the new rest rotation and pivot. Offline: the knight is
// imported unfilmed into a blank workspace (see rig.cjs).
const R = require('./rig.cjs');

module.exports = async (L) => {
  const {film: f, page, h} = await R.knightSession(L, '33-rig-gizmo', {
    // A three-quarter view, so every handle has length on screen.
    prepare: async (p) => {
      await R.stage(p).focus();
      for (const k of ['ArrowLeft', 'ArrowLeft', 'ArrowLeft', 'ArrowUp']) { await p.keyboard.press(k); await p.waitForTimeout(150); }
      await R.dockTab(p, 'Bone').click();
    },
  });
  const panel = R.dock(page);
  const handles = page.getByRole('main').getByRole('radiogroup', {name: 'Handles'});
  f.mark();
  await h.pause(400);
  // The dots of the bones are drawn, so each is found by its place on the stage.
  await h.click(R.stage(page), {ox: 0.589, oy: 0.429, after: 700, noReveal: true});
  await R.handle(page, 'Move arm_r along X').waitFor();
  await h.click(handles.getByRole('radio', {name: 'Rotate'}), {after: 700});
  await R.drag(f, h, R.handle(page, 'Rotate arm_r along X'), 80, 0);
  await h.moveTo(panel.getByRole('spinbutton', {name: 'Rotation X'}), {oy: 1.9, noReveal: true});
  await h.pause(300);
  await h.result(2000);
  await h.click(R.stage(page), {ox: 0.498, oy: 0.389, after: 700, noReveal: true});
  await R.handle(page, 'Rotate head along Y').waitFor();
  await h.click(handles.getByRole('radio', {name: 'Move'}), {after: 700});
  await R.drag(f, h, R.handle(page, 'Move head along Y'), 0, -45);
  await h.moveTo(panel.getByRole('spinbutton', {name: 'Pivot Y'}), {oy: 1.9, noReveal: true});
  await h.pause(300);
  await h.result(2200);
  return L.finish(f, {closing: 'arm_r has a new rest rotation and the head sits higher'});
};
