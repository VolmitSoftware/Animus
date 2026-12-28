// The North Guard's combat: Who it fights becomes Monsters and players, then
// in Advanced its Avoidance gets a range and a return point dragged on the map.
// Fake server data: --data=../../qa/demo/editor/fixtures/town-deep (from animus-web/app/).
module.exports = async (L) => {
  const {film: f, page, h} = await L.pairedSession('26-npc-combat-locations');
  await L.file(page, 'North Guard').waitFor();
  await page.waitForTimeout(1200);
  f.mark();
  await h.pause(300);
  await h.click(L.file(page, 'North Guard'), {after: 1400});
  await h.tab('Combat');
  const panel = page.getByRole('tabpanel', {name: 'Combat'});
  await h.pick(panel.getByRole('combobox', {name: 'Who it fights'}), 'Monsters and players', {after: 900});
  await h.result(1500);
  await h.mode('advanced');
  await h.click(panel.getByRole('button', {name: /^Avoidance/}), {ox: 0.3, after: 900});
  await h.type(panel.getByRole('spinbutton', {name: 'Range', exact: true}), '12', {clear: true, after: 300});
  await h.click(panel.getByRole('button', {name: 'Set return point'}), {after: 1000});
  const map = panel.getByRole('group', {name: /^Return point\. X/});
  await h.reveal(map);
  await h.result(1500);
  const box = await map.boundingBox();
  await h.moveTo(map.getByRole('button', {name: 'Return point', exact: true}), {noReveal: true});
  await h.pause(400);
  await page.mouse.down();
  await h.glide(box.x + box.width * 0.35, box.y + box.height * 0.25);
  await page.mouse.up();
  await h.pause(700);
  await h.hover(panel.getByRole('spinbutton', {name: 'Position Z'}), 600);
  await h.result(2200);
  return L.finish(f, {closing: 'North Guard fights monsters and players, and flees to a return point'});
};
