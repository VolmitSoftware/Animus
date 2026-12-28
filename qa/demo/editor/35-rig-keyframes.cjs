// Keyframes on the wave animation's arm_l rotation track: selects one, edits
// its value and easing, drags it along the lane, then keys the arm again at
// the playhead. Offline: the knight is imported unfilmed into a blank
// workspace (see rig.cjs), and the wave is opened before filming.
const R = require('./rig.cjs');

module.exports = async (L) => {
  const key = (p, tick) => p.getByRole('main').getByRole('button', {name: `arm_l rotation keyframe at tick ${tick}`, exact: true});
  const {film: f, page, h} = await R.knightSession(L, '35-rig-keyframes', {
    prepare: async (p) => {
      await R.bone(p, 'arm_l').click();
      await p.getByRole('main').getByRole('button', {name: /^Animation, /}).click();
      await p.getByRole('menuitemradio', {name: 'Wave', exact: true}).click();
      await key(p, 6).waitFor();
    },
  });
  const panel = R.dock(page);
  const middle = async (tick) => { const b = await key(page, tick).boundingBox(); return b.x + b.width / 2; };
  const first = await middle(0), perTick = (await middle(12) - first) / 12;
  f.mark();
  await h.pause(400);
  await h.click(key(page, 6), {after: 700, noReveal: true});
  const heading = panel.getByRole('heading', {name: /^Keyframe at tick/});
  await h.moveTo(heading, {ox: 1.2, noReveal: true}); // beside the heading, which names the key's tick
  await h.pause(300);
  await h.result(1800);
  await h.type(panel.getByRole('spinbutton', {name: 'Value Z'}), '-170', {clear: true, after: 300});
  await h.key('Enter', 700);
  await h.pick(panel.getByRole('combobox', {name: 'Easing'}), /^Ease out$/, {after: 700});
  await h.result(1800);
  await R.drag(f, h, key(page, 6), 2 * perTick, 0);
  await key(page, 8).waitFor();
  await h.moveTo(heading, {ox: 1.2, noReveal: true});
  await h.pause(300);
  await h.result(2000);
  // A press on the ruler moves the playhead there; the arrow keys step it to exactly 16.
  const playhead = page.getByRole('main').getByRole('slider', {name: 'Playhead'});
  const ruler = await playhead.boundingBox();
  await h.click(playhead, {ox: (first + 16 * perTick - ruler.x) / ruler.width, after: 400, noReveal: true});
  for (let i = 0; i < 16; i++) {
    const at = Number(await playhead.getAttribute('aria-valuenow'));
    if (at === 16) break;
    await h.key(at < 16 ? 'ArrowRight' : 'ArrowLeft', 150);
  }
  await h.click(page.getByRole('main').getByRole('button', {name: 'Add keyframe to arm_l'}), {after: 600, noReveal: true});
  await h.moveTo(key(page, 16), {ox: 2.6, noReveal: true}); // beside the new key, off it and the playhead
  await h.pause(300);
  await h.result(2300);
  return L.finish(f, {closing: 'arm_l has an eased key at tick 8 and a new one at tick 16'});
};
