// Creates a trait group with a golden helmet, adds three NPCs to it by selecting
// them in the list, then shows one member wearing it.
// Trait groups and selecting several NPCs are Advanced, so the clip switches Mode first.
// Fake server data: --data=test/fixtures/npc_browser (from animus-web/app/).
module.exports = async (L) => {
  const {film: f, page, h} = await L.pairedSession('04-trait-groups');
  await page.waitForTimeout(800);
  f.mark();
  await h.pause(300);
  await h.mode('advanced');
  await h.kind('Trait groups');
  await h.click(page.getByRole('button', {name: 'New trait group', exact: true}).first(), {after: 700, noReveal: true});
  const dialog = page.getByRole('dialog', {name: 'New trait group'});
  await h.type(dialog.getByRole('textbox', {name: 'Name'}), 'Harbor crew', {after: 300});
  await h.click(dialog.getByRole('button', {name: 'Create trait group', exact: true}), {after: 1000});
  await L.opened(page, 'Harbor crew');
  await L.clearToasts(page);
  await h.tab('Look', {after: 700});
  const look = page.getByRole('tabpanel', {name: 'Look'});
  await h.click(look.getByRole('group', {name: 'Equipment slots'}).getByRole('button', {name: /^Head,/}), {after: 500});
  await h.pick(look.getByRole('button', {name: /^Change Head,/}), 'Golden helmet', {search: 'golden h', after: 900});
  await h.dock('NPCs');
  for (const name of ['Baker', 'Ferryman', 'Fishmonger']) await h.click(L.file(page, name), {after: 350, held: L.PICK_KEY});
  await page.getByRole('heading', {name: '3 NPCs', level: 1}).waitFor();
  await h.result(1500);
  await h.pick(page.getByRole('main').getByRole('button', {name: 'Add trait group', exact: true}), /harbor-crew/i, {after: 900});
  await h.result(1600);
  await L.clearToasts(page);
  await h.click(page.getByRole('button', {name: 'Clear the selection'}), {after: 700});
  await h.click(L.file(page, 'Fishmonger'), {after: 1200});
  await L.opened(page, 'Fishmonger');
  await h.moveTo(page.getByRole('img', {name: 'Preview of Fishmonger'}), {ox: 0.8, oy: 0.7});
  await h.result(2400);
  return L.finish(f, {closing: 'harbor-crew gives three NPCs a golden helmet'});
};
