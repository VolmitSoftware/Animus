// The holographic menu editor, opened from the Library in Advanced: turns Play
// off, picks the market button on the stage, moves it, gives it a hover growth
// and a click sound, and turns Play on again.
// Fake server data: --data=test/fixtures/gui_editors (from animus-web/app/).
module.exports = async (L) => {
  const {film: f, page, h} = await L.pairedSession('40-menu', {mode: 'advanced'});
  await page.waitForTimeout(1200);
  f.mark();
  await h.pause(300);
  await h.kind('Menus');
  await h.click(L.file(page, 'Hub'), {after: 1500});
  const parts = page.getByRole('main').getByRole('group', {name: 'Components', exact: true});
  const stage = page.getByRole('img', {name: 'Preview of Hub'});
  // Where the market icon stands on the stage; the list of components is the way by keyboard.
  const icon = {ox: 0.2, oy: 0.46};
  await h.moveTo(stage, {ox: 0.85, oy: 0.2});
  await h.pause(1200);
  // With Play off a press opens the row of a component instead of running its actions.
  const play = page.getByRole('button', {name: 'Play', exact: true});
  await h.click(play, {after: 700, noReveal: true});
  await h.click(stage, {...icon, after: 1000, noReveal: true});
  await h.hover(parts.getByRole('button', {name: 'market', exact: true}), 900);
  await h.type(parts.getByRole('spinbutton', {name: 'Position Y'}), '0.8', {clear: true, after: 600});
  await h.key('Enter', 300);
  await h.moveTo(stage, {ox: 0.85, oy: 0.2});
  await h.result(1800);
  await h.click(parts.getByRole('button', {name: /^Hover and click box/}), {after: 800});
  await h.type(parts.getByRole('spinbutton', {name: 'Highlight'}), '0.3', {clear: true});
  await h.type(parts.getByRole('spinbutton', {name: 'Hover time'}), '8', {clear: true});
  await h.pick(parts.getByRole('button', {name: 'Add action'}), 'Play a sound', {search: 'sound', after: 900});
  await h.hover(parts.getByRole('button', {name: /^Play a sound/}), 900);
  await h.result(1800);
  await h.click(play, {after: 700, noReveal: true});
  // Rests on the icon's corner: the stage shows the hover without the cursor over the icon.
  await h.moveTo(stage, {ox: 0.17, oy: 0.42, noReveal: true});
  await h.pause(700);
  await h.result(1800);
  return L.finish(f, {closing: 'market moved, grows on hover and plays a sound'});
};
