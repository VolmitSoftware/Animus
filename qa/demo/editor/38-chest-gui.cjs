// The chest GUI editor, opened from the Library in Advanced: slot 4 of the
// window drawn as in game becomes its own slot, a cake button with a message.
// Fake server data: --data=test/fixtures/gui_editors (from animus-web/app/).
module.exports = async (L) => {
  const {film: f, page, h} = await L.pairedSession('38-chest-gui', {mode: 'advanced'});
  await page.waitForTimeout(1200);
  f.mark();
  await h.pause(300);
  await h.kind('Chest GUIs');
  await h.click(L.file(page, 'Town board'), {after: 1500});
  const slot = page.getByRole('complementary', {name: 'Preview and problems'}).getByRole('tabpanel', {name: 'Slot'});
  const slot4 = page.getByRole('main').getByRole('button', {name: /^Slot 4,/});
  await h.hover(page.getByRole('main').getByRole('group', {name: 'Chest window'}), 900);
  await h.click(slot4, {after: 900});
  await h.moveTo(slot.getByText('Key #', {exact: true}), {ox: 1.4});
  await h.pause(1100);
  await h.click(slot.getByRole('button', {name: 'Use own slot'}), {after: 900});
  await h.pick(slot.getByRole('combobox', {name: 'Type'}), 'Button', {after: 900});
  await h.pick(slot.getByRole('button', {name: /^Item, /}), 'Cake', {search: 'cake', after: 900});
  await h.type(slot.getByRole('textbox', {name: 'Name'}), '&eDaily reward');
  await h.pick(slot.getByRole('button', {name: 'Add action'}), 'Send a message', {search: 'message', after: 900});
  await h.type(slot.getByRole('textbox', {name: 'Message'}), '&aCome back tomorrow.', {clear: true});
  await h.key('Escape', 400);
  // Resting on slot 4 shows its tooltip, the name players read.
  await h.moveTo(slot4, {ox: 0.85, oy: 0.85});
  await h.pause(600);
  await h.result(1900);
  return L.finish(f, {closing: 'Slot 4 is now a cake button that sends a message'});
};
