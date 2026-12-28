// Builds a quest (Advanced): New quest with the baker as giver, a kill objective
// added to stage 1, and a second stage whose objective becomes "bring 3 bread to
// Baker", with the journal preview on stage 2.
// Needs a real server (ANIMUS_PAIR_LINK) with the town stage's town/baker.
module.exports = async (L) => {
  const {film: f, page, h} = await L.questSession('11-quest-editor');
  const main = page.getByRole('main');
  const preview = page.getByRole('tabpanel', {name: 'Preview'});
  await h.hover(preview.getByRole('heading', {name: /^In /}), 900);
  await h.tab('Stages', {after: 600});
  await h.click(main.getByRole('button', {name: 'Add objective'}), {after: 500});
  await h.click(page.getByRole('menuitem', {name: /^Kill mobs or an NPC/}), {after: 900, noReveal: true});
  await h.result(1500);
  await h.click(main.getByRole('button', {name: 'Add stage'}), {after: 900});
  await h.click(main.getByRole('button', {name: 'Talk to Baker', exact: true}), {ox: 0.3, after: 700});
  await h.pick(main.getByRole('combobox', {name: 'Type'}).last(), 'Bring items to an NPC', {after: 600});
  await h.hover(main.getByRole('button', {name: 'Item, Bread'}), 600);
  await h.type(main.getByRole('spinbutton', {name: 'Amount'}).last(), '3', {clear: true, delay: 55, after: 300});
  await h.key('Enter', 200);
  await h.pick(preview.getByRole('combobox', {name: 'Stage'}), '2 of 2', {after: 800});
  // Rests under the journal entry so the cursor does not cover it.
  await h.moveTo(preview.getByRole('button', {name: /^Slot 1, .*Bring 3 bread to Baker/s}), {ox: 0.5, oy: 13});
  await h.pause(300);
  await h.result(2200);
  return L.finish(f, {closing: 'Two stages: wheat and a zombie, then 3 bread for the baker'});
};
