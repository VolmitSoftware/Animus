// Search: opens a file by its name, then switches the theme from the keyboard
// with Mod+K.
// Fake server data: --data=test/fixtures/gui_editors (from animus-web/app/).
module.exports = async (L) => {
  const {film: f, page, h} = await L.pairedSession('42-command-palette');
  await page.waitForTimeout(1200);
  f.mark();
  await h.pause(300);
  await h.click(page.getByRole('button', {name: /^Search files and settings/}), {after: 900, noReveal: true});
  const search = page.getByRole('dialog', {name: 'Search'});
  const results = search.getByRole('listbox', {name: 'Results'});
  await h.moveTo(results, {ox: 0.8, oy: 0.3});
  await h.pause(1400);
  await page.keyboard.type('welc', {delay: L.slow(120)});
  await h.pause(L.TYPED_HOLD_MS);
  await h.hover(results.getByRole('option').first(), 800);
  await h.key('Enter', 1200);
  const stage = page.getByRole('img', {name: 'Preview of Welcome to town'});
  await h.moveTo(stage, {ox: 0.85, oy: 0.2});
  await h.result(1800);
  await h.key('ControlOrMeta+k', 900);
  await page.keyboard.type('light theme', {delay: L.slow(120)});
  await h.pause(L.TYPED_HOLD_MS);
  await h.hover(results.getByRole('option', {name: 'Light theme'}), 800);
  await h.key('Enter', 1000);
  await h.moveTo(stage, {ox: 0.85, oy: 0.2});
  await h.result(2000);
  return L.finish(f, {closing: 'Opened Welcome to town and switched to the light theme from Search'});
};
