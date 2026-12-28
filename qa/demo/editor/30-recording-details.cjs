// A recording's page: rewrites gate-walk's description, adds a tag, sets its
// default playback, then reads the recorded facts in Advanced.
// Fake server data: --data=../../qa/demo/editor/fixtures/town-deep (from animus-web/app/).
module.exports = async (L) => {
  const {film: f, page, h} = await L.pairedSession('30-recording-details', {path: '/recordings'});
  const gate = L.file(page, /gate to the well/);
  await gate.waitFor();
  await page.waitForTimeout(1200);
  f.mark();
  await h.pause(300);
  await h.click(gate, {after: 1400});
  const rec = page.getByRole('main');
  await h.type(rec.getByRole('textbox', {name: 'Description'}), 'The night watch walks from the gate to the well.', {clear: true, delay: 40, after: 300});
  await h.click(rec.getByRole('button', {name: 'Add tag', exact: true}), {after: 400});
  await page.keyboard.type('night', {delay: L.slow(60)});
  await h.pause(L.TYPED_HOLD_MS);
  await h.key('Enter', 700);
  await h.key('Escape', 300);
  await h.click(rec.getByRole('radio', {name: 'Back and forth', exact: true}), {after: 900});
  await h.result(1500);
  await h.mode('advanced');
  await h.click(rec.getByRole('button', {name: /^Facts/}), {ox: 0.3, after: 900});
  await h.moveTo(rec.getByRole('button', {name: /^Facts/}), {ox: 0.75, oy: 3});
  await h.result(2000);
  return L.finish(f, {closing: 'gate-walk has a new description, the night tag and back-and-forth playback'});
};
