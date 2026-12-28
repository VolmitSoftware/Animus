// Plays gate-walk in 3D: Play walks the figure along the recorded steps, the
// scrub moves it, and Events jumps it to the door.
// Fake server data: --data=../../qa/demo/editor/fixtures/town-deep (from animus-web/app/).
module.exports = async (L) => {
  const {film: f, page, h} = await L.pairedSession('31-recording-playback', {path: '/recordings'});
  const gate = L.file(page, /gate to the well/);
  await gate.waitFor();
  await page.waitForTimeout(1200);
  f.mark();
  await h.pause(300);
  await h.click(gate, {after: 1400});
  const rec = page.getByRole('main');
  // Rest in the empty corner of the view, clear of the figure and the way.
  const view = rec.getByRole('img', {name: 'Recording in 3D'});
  await view.waitFor();
  await page.getByText('Loading terrain').waitFor({state: 'detached'});
  await h.moveTo(view, {ox: 0.8, oy: 0.8});
  await h.pause(900);
  await h.click(rec.getByRole('button', {name: 'Play', exact: true}), {after: 300});
  await h.moveTo(view, {ox: 0.8, oy: 0.8});
  await h.pause(4200);
  await h.click(rec.getByRole('button', {name: 'Pause', exact: true}), {after: 900});
  await h.result(1500);
  const scrub = rec.getByRole('slider', {name: 'Scrub'});
  const box = await scrub.boundingBox();
  await h.moveTo(scrub, {ox: 0.4, noReveal: true});
  await page.mouse.down();
  await h.glide(box.x + box.width * 0.15, box.y + box.height / 2);
  await h.glide(box.x + box.width * 0.6, box.y + box.height / 2);
  await page.mouse.up();
  await h.result(1500);
  await h.click(page.getByRole('tabpanel', {name: 'Events'}).getByRole('button', {name: /^10\.0 s/}), {after: 900});
  await rec.getByText('10.0 s of 12.0 s', {exact: true}).waitFor();
  await h.moveTo(view, {ox: 0.8, oy: 0.8});
  await h.result(2200);
  return L.finish(f, {closing: 'gate-walk played, scrubbed and jumped to its door event at 10 s'});
};
