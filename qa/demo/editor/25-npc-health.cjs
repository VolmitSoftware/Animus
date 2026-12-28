// Health and death on the Combat tab: makes the Town Crier killable with 40
// health, then in Advanced gives it armor, regeneration and a respawn delay.
// Fake server data: --data=../../qa/demo/editor/fixtures/town-deep (from animus-web/app/).
module.exports = async (L) => {
  const {film: f, page, h} = await L.pairedSession('25-npc-health');
  await L.file(page, 'Town Crier').waitFor();
  await page.waitForTimeout(1200);
  f.mark();
  await h.pause(300);
  await h.click(L.file(page, 'Town Crier'), {after: 1400});
  await h.tab('Combat');
  const panel = page.getByRole('tabpanel', {name: 'Combat'});
  await h.turn(panel.getByRole('radiogroup', {name: 'Can be hurt'}), 'On', {after: 900});
  await h.type(panel.getByRole('spinbutton', {name: 'Max health'}), '40', {clear: true, after: 300});
  await h.moveTo(panel.getByText('20 hearts'), {ox: 1.2});
  await h.result(1600);
  await h.mode('advanced');
  await h.click(panel.getByRole('button', {name: /^Damage/}), {ox: 0.3, after: 900});
  await h.type(panel.getByRole('spinbutton', {name: 'Armor', exact: true}), '0.3', {after: 300});
  await h.turn(panel.getByRole('radiogroup', {name: 'Regenerates'}), 'On', {after: 900});
  await h.result(1500);
  await h.click(panel.getByRole('button', {name: /^Respawn/}), {ox: 0.3, after: 900});
  await h.hover(panel.getByRole('group', {name: 'After death'}), 1200);
  const delay = panel.getByRole('spinbutton', {name: 'Delay'});
  await h.type(delay, '200', {clear: true, after: 300});
  await h.key('Enter', 400);
  await h.moveTo(delay, {ox: 1.9});
  await h.result(2200);
  return L.finish(f, {closing: 'Town Crier: 40 health, 0.3 armor, regenerates, respawns after 200 ticks'});
};
