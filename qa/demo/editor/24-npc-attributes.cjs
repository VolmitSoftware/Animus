// Sets the size on the Look tab, which the stage draws at once, then adds an
// attribute from the searchable list on the Advanced More tab.
// Fake server data: --data=../../qa/demo/editor/fixtures/town-deep (from animus-web/app/).
module.exports = async (L) => {
  const {film: f, page, h} = await L.pairedSession('24-npc-attributes');
  await L.file(page, 'Baker').waitFor();
  await page.waitForTimeout(1200);
  f.mark();
  await h.pause(300);
  await h.click(L.file(page, 'Baker'), {after: 1400});
  await h.tab('Look');
  const scale = page.getByRole('tabpanel', {name: 'Look'}).getByRole('spinbutton', {name: 'Scale'});
  await h.type(scale, '2', {clear: true, after: 300});
  await h.key('Enter', 500);
  await h.moveTo(page.getByRole('img', {name: /^Preview of Baker/}), {ox: 0.85, oy: 0.75});
  await h.result(2400);
  await h.mode('advanced');
  await h.tab('More');
  const panel = page.getByRole('tabpanel', {name: 'More'});
  await h.pick(panel.getByRole('button', {name: 'Add attribute', exact: true}), 'Oxygen bonus', {search: 'oxy', after: 1000});
  await h.type(panel.getByRole('spinbutton', {name: 'Oxygen bonus'}), '4', {clear: true, after: 300});
  await h.key('Enter', 600);
  await h.result(2000);
  return L.finish(f, {closing: 'Baker is twice as big and has an oxygen bonus of 4'});
};
