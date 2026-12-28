// Sets quest rewards (Advanced), previews the finish in the journal, then checks and
// applies the new quest to the server from the Server tab.
// Needs a real server (ANIMUS_PAIR_LINK) with the town stage's town/baker. Quest rewards with
// experience need apply:commands, which a console pairing has. The applied quest stays on the
// server, so reset the stage (or delete quests/town/bread-for-the-baker.json) before another take.
module.exports = async (L) => {
  const {film: f, page, h} = await L.questSession('12-quest-rewards-apply');
  const main = page.getByRole('main');
  const preview = page.getByRole('tabpanel', {name: 'Preview'});
  await h.tab('Rewards', {after: 600});
  await h.type(main.getByRole('spinbutton', {name: 'Experience'}), '120', {clear: true, delay: 55, after: 250});
  await h.click(main.getByRole('button', {name: 'Add flag'}), {after: 600});
  await h.type(main.getByRole('textbox', {name: 'Name'}), 'baker_helped', {clear: true, delay: 55, after: 250});
  await h.pick(preview.getByRole('combobox', {name: 'Stage'}), 'Finished', {after: 800});
  await h.result(1600);
  await h.dock('Server');
  const server = page.getByRole('tabpanel', {name: 'Server'});
  await h.hover(server.getByRole('button', {name: /^Bread for the baker/}), 800);
  await h.click(server.getByRole('button', {name: 'Check', exact: true}), {after: 1200});
  await h.result(1600);
  await h.click(page.getByRole('button', {name: 'Apply 1 change'}), {after: 1200, noReveal: true});
  await h.hover(server.getByRole('group', {name: 'Applied', exact: true}).getByText('Bread for the baker'), 600);
  await h.result(2200);
  return L.finish(f, {closing: 'Applied to the server: 120 experience and the baker_helped flag'});
};
