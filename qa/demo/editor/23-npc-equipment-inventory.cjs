// Equipment as slots on the Look tab. Picks a helmet, a chestplate and a stack
// of bread in the main hand.
// Fake server data: --data=../../qa/demo/editor/fixtures/town-deep (from animus-web/app/).
module.exports = async (L) => {
  const {film: f, page, h} = await L.pairedSession('23-npc-equipment-inventory');
  await L.file(page, 'Baker').waitFor();
  await page.waitForTimeout(1200);
  f.mark();
  await h.pause(300);
  await h.click(L.file(page, 'Baker'), {after: 1400});
  await h.tab('Look');
  const look = page.getByRole('tabpanel', {name: 'Look'});
  const slots = look.getByRole('group', {name: 'Equipment slots'});
  await h.hover(slots, 900);
  /** Opens [slot] and picks [item] after typing [text]. */
  const equip = async (slot, text, item) => {
    await h.click(slots.getByRole('button', {name: new RegExp(`^${slot},`)}), {after: 600});
    await h.pick(look.getByRole('button', {name: new RegExp(`^Change ${slot},`)}), item, {search: text, after: 900});
  };
  await equip('Head', 'golden hel', 'Golden helmet');
  await h.result(1600);
  await equip('Chest', 'leather ches', 'Leather chestplate');
  await h.result(1600);
  await equip('Main hand', 'bread', 'Bread');
  await h.type(look.getByRole('spinbutton', {name: /^Main hand/}), '3', {clear: true, after: 300});
  await h.key('Enter', 500);
  await h.moveTo(page.getByRole('img', {name: /^Preview of Baker/}), {ox: 0.82, oy: 0.7});
  await h.result(2400);
  return L.finish(f, {closing: 'Baker wears a golden helmet and a leather chestplate, holding 3 bread'});
};
