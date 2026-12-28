// A hologram's lines beside the stage, then a new text line that plays the
// town:sparkle text animation on both sides of its text.
// Fake server data: --data=test/fixtures/gui_editors (from animus-web/app/).
module.exports = async (L) => {
  const {film: f, page, h} = await L.pairedSession('39-hologram-animation');
  await page.waitForTimeout(1200);
  f.mark();
  await h.pause(300);
  await h.kind('Holograms');
  await h.click(L.file(page, 'Welcome to town'), {after: 1500});
  const lines = page.getByRole('main').getByRole('group', {name: 'Lines', exact: true});
  const stage = page.getByRole('img', {name: 'Preview of Welcome to town'});
  await h.moveTo(stage, {ox: 0.85, oy: 0.2});
  await h.pause(1300);
  await h.hover(lines.getByRole('button', {name: 'Welcome to town', exact: true}), 900);
  await h.hover(lines.getByRole('button', {name: 'Emerald', exact: true}), 900);
  await h.hover(lines.getByRole('button', {name: 'Oak log', exact: true}), 900);
  await h.click(lines.getByRole('button', {name: 'Add line', exact: true}), {after: 900});
  const line = lines.getByRole('textbox', {name: 'Line 6'});
  await h.type(line, '|animation.sp', {clear: true, after: 600});
  await h.click(page.getByRole('option', {name: /^sparkle/}), {after: 900, noReveal: true});
  await line.press('End');
  await line.pressSequentially(' &aMarket open |animation.sparkle|', {delay: L.slow(60)});
  await h.pause(L.TYPED_HOLD_MS);
  await h.key('Escape', 300);
  await h.moveTo(stage, {ox: 0.85, oy: 0.2});
  await h.result(2500);
  await h.moveTo(stage, {ox: 0.9, oy: 0.3});
  await h.result(2000);
  return L.finish(f, {closing: 'The new line plays town:sparkle on both sides of Market open'});
};
