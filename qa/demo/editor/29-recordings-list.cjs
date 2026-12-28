// The Recordings of the Library, each with its length; a click opens one.
// Fake server data: --data=../../qa/demo/editor/fixtures/town-deep (from animus-web/app/).
module.exports = async (L) => {
  const {film: f, page, h} = await L.pairedSession('29-recordings-list');
  await page.waitForTimeout(1200);
  f.mark();
  await h.pause(300);
  await h.kind('Recordings');
  // Each hover rests on the row the viewer reads.
  for (const name of [/gate to the well/, /paces the pier/]) {
    await h.moveTo(L.file(page, name), {ox: 0.5});
    await h.pause(1400);
  }
  await h.click(L.file(page, 'Market loop'), {after: 1200});
  await L.opened(page, 'Market loop');
  await h.moveTo(page.getByRole('main').getByRole('img', {name: 'Recording in 3D'}), {ox: 0.85, oy: 0.4});
  await h.result(2200);
  return L.finish(f, {closing: 'Recordings listed with their length; a click opens one'});
};
