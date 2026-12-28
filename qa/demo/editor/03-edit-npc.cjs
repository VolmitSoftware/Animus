// Edits an NPC: a saved skin on Basics, then a helmet, a sword and scale 2 on
// its Look tab.
// Fake server data: --data=test/fixtures/npc_browser (from animus-web/app/).
module.exports = async (L) => {
  const {film: f, page, h} = await L.pairedSession('03-edit-npc');
  await L.file(page, 'Baker').waitFor();
  await page.waitForTimeout(800);
  f.mark();
  await h.pause(300);
  await h.click(L.file(page, 'Baker'), {after: 1200});
  await L.opened(page, 'Baker');
  await h.result(1500);
  await h.click(page.getByRole('button', {name: 'Change the skin'}), {after: 900});
  const skins = page.getByRole('dialog', {name: 'Choose a skin'});
  await h.click(skins.getByRole('group', {name: 'Saved skins'}).getByRole('button').first(), {after: 900, noReveal: true});
  await h.click(skins.getByRole('button', {name: 'Wear', exact: true}).last(), {after: 1200, noReveal: true});
  await h.tab('Look');
  const look = page.getByRole('tabpanel', {name: 'Look'});
  const slots = look.getByRole('group', {name: 'Equipment slots'});
  await h.click(slots.getByRole('button', {name: /^Head,/}), {after: 600});
  await h.pick(look.getByRole('button', {name: /^Change Head,/}), 'Diamond helmet', {search: 'diamond h', after: 1000});
  await h.click(slots.getByRole('button', {name: /^Main hand,/}), {after: 600});
  await h.pick(look.getByRole('button', {name: /^Change Main hand,/}), 'Diamond sword', {search: 'diamond sw', after: 1000});
  await h.result(1800);
  const scale = look.getByRole('spinbutton', {name: 'Scale'});
  await h.type(scale, '2', {clear: true, after: 300});
  // The view still looks at the hand that got the sword; Reset view frames the whole figure.
  await h.click(page.getByRole('button', {name: 'Reset view'}).first(), {after: 700, noReveal: true});
  // Rest beside the field so the value and the preview read clearly.
  await h.moveTo(scale, {ox: 1.9, noReveal: true});
  await h.result(2200);
  return L.finish(f, {closing: 'Baker wears a saved skin and diamond gear, at scale 2'});
};
