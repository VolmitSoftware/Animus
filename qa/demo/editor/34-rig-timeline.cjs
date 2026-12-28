// The rig timeline: picks the knight's walk, plays it, halves the speed, has
// it run back and forth and lengthens it from 20 to 30 ticks. Offline: the
// knight is imported unfilmed into a blank workspace (see rig.cjs).
const R = require('./rig.cjs');

module.exports = async (L) => {
  const {film: f, page, h} = await R.knightSession(L, '34-rig-timeline');
  const playback = R.playback(page);
  const play = async (name) => h.click(playback.getByRole('button', {name}), {after: 300, noReveal: true});
  f.mark();
  await h.pause(400);
  await R.animation(h, page, 'Walk');
  await play('Play');
  await h.result(2500);
  // Paused while the settings change, then played again with them.
  await play('Pause');
  await R.fromMenu(h, page, playback.getByRole('button', {name: /^Speed, /}), '0.5x');
  await R.fromMenu(h, page, playback.getByRole('button', {name: /^After the end, /}), 'Back and forth');
  await h.type(playback.getByRole('spinbutton', {name: 'Length in ticks'}), '30', {clear: true, after: 300});
  await h.key('Enter', 600);
  await h.hover(playback.getByText(/\/ 30 ticks/), 300);
  await play('Play');
  await h.result(2500);
  await play('Pause');
  await h.moveTo(R.stage(page), {ox: 0.85, oy: 0.8, noReveal: true});
  await h.pause(400);
  return L.finish(f, {closing: 'Walk plays at half speed, back and forth, over 30 ticks'});
};
