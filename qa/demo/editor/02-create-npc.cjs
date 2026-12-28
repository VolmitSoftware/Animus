// Creates an NPC from the list's New NPC, gives it a saved skin and a position,
// then turns its 3D preview.
// Fake server data: --data=test/fixtures/npc_browser (from animus-web/app/).
// The new NPC is not on the fake server yet, so the stage's terrain lookup
// (/animus/v1/terrain/position) answers 404 each time the stage asks (about ten
// times in a take); that is expected.
module.exports = async (L) => {
  const {film: f, page, h} = await L.pairedSession('02-create-npc');
  await L.file(page, 'Baker').waitFor();
  await page.waitForTimeout(800);
  f.mark();
  await h.pause(300);
  await h.click(page.getByRole('button', {name: 'New NPC', exact: true}), {after: 800, noReveal: true});
  const dialog = page.getByRole('dialog', {name: 'New NPC'});
  await h.type(dialog.getByRole('textbox', {name: 'Name'}), 'Harbor Lookout');
  await h.hover(dialog.getByRole('button', {name: /^Body,/}), 900);
  await h.click(dialog.getByRole('button', {name: 'Create NPC', exact: true}), {after: 1200});
  await L.opened(page, 'Harbor Lookout');
  await h.result(1600);
  const basics = page.getByRole('tabpanel', {name: 'Basics'});
  await h.click(basics.getByRole('button', {name: 'Change the skin'}), {after: 900});
  const skins = page.getByRole('dialog', {name: 'Choose a skin'});
  await h.click(skins.getByRole('group', {name: 'Saved skins'}).getByRole('button').first(), {after: 900, noReveal: true});
  await h.click(skins.getByRole('button', {name: 'Wear', exact: true}).last(), {after: 1200, noReveal: true});
  await h.type(basics.getByRole('spinbutton', {name: 'Position X'}), '12', {clear: true, after: 300});
  await h.key('Tab', 900);
  await h.click(basics.getByRole('button', {name: 'Stand on the ground'}), {after: 900});
  await h.result(1600);
  const stage = page.getByRole('img', {name: 'Preview of Harbor Lookout'});
  await h.moveTo(stage, {ox: 0.5, oy: 0.55});
  const {x, y} = f.pos;
  await page.mouse.down();
  await h.glide(x + 140, y + 10);
  await h.glide(x - 140, y - 10);
  await h.glide(x + 20, y);
  await page.mouse.up();
  await h.result(2000);
  return L.finish(f, {closing: 'Harbor Lookout is new, wearing a saved skin, shown in the preview'});
};
