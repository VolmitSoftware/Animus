// The presets file's defaults and named presets, then Copy fields in on a
// text animation that names a preset, so Animus can read it.
// Fake server data: --data=test/fixtures/gui_editors (from animus-web/app/).
module.exports = async (L) => {
  const {film: f, page, h} = await L.pairedSession('41-gui-presets-style', {mode: 'advanced'});
  await page.waitForTimeout(1200);
  f.mark();
  await h.pause(300);
  const main = page.getByRole('main');
  await h.kind('Presets', {after: 1500});
  await h.hover(main.getByRole('button', {name: /^For, /}), 1300);
  await h.hover(main.getByRole('spinbutton', {name: 'Each frame'}).first(), 1300);
  await h.click(main.getByRole('button', {name: /^glow/}), {after: 900});
  await h.hover(main.getByRole('combobox', {name: 'Order'}).last(), 1200);
  await h.result(1800);
  await h.kind('Text animations');
  await h.click(L.file(page, 'Sparkle'), {after: 1500});
  await h.moveTo(main.getByText(/^Uses the preset glow/), {ox: 0.95, oy: 1.6});
  await h.pause(1600);
  await h.click(main.getByRole('button', {name: 'Copy fields in'}), {after: 1200});
  await h.hover(main.getByRole('combobox', {name: 'Order'}), 900);
  await h.hover(main.getByRole('spinbutton', {name: 'Each frame'}), 900);
  await h.moveTo(page.getByRole('tabpanel', {name: 'Preview'}), {ox: 0.75, oy: 0.4});
  await h.result(1800);
  return L.finish(f, {closing: 'town:sparkle now holds the glow preset fields itself'});
};
