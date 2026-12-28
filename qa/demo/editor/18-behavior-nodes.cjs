// The behavior editor: the greeter reads as plain sentences in Simple, Edit in
// Advanced shows its steps, a step opens and folds on its line, and a new Say
// step is added to the end of Main.
// Offline: no fake server needed. The example workspace is made before filming.
module.exports = async (L) => {
  const f = await L.session({id: '18-behavior-nodes'});
  const ws = await L.examplesWorkspace(f.setup);
  const page = await f.start(`${L.SITE}/${ws}/list/behavior`);
  const h = L.human(f);
  await L.file(page, 'Greeter').waitFor();
  await L.clearToasts(page);
  await page.waitForTimeout(1500);
  f.mark();
  await h.pause(300);
  await h.click(L.file(page, 'Greeter'), {after: 1400});
  const plain = page.getByRole('region', {name: 'What it does'});
  await h.moveTo(plain.getByRole('listitem').filter({hasText: 'Look at the player'}).first(), {ox: 0.6});
  await h.pause(1400);
  await h.click(plain.getByRole('button', {name: 'Edit in Advanced', exact: true}), {after: 1400});
  const steps = page.getByRole('group', {name: 'Steps of Main', exact: true});
  const look = steps.getByRole('button', {name: 'Look at the player', exact: true});
  await h.click(look, {ox: 0.4, after: 900});
  await h.result(1600);
  await h.click(look, {ox: 0.4, after: 700});
  await h.click(steps.getByRole('button', {name: /^If /}), {ox: 0.4, after: 900});
  await h.pick(steps.getByRole('button', {name: 'Add step', exact: true}).last(), 'Say', {search: 'say', after: 1000});
  await h.type(steps.getByRole('textbox', {name: 'Text', exact: true}), 'The ferry leaves at dusk.', {clear: true});
  await h.key('Escape', 300);
  const said = steps.getByRole('button', {name: 'Say: The ferry leaves at dusk.', exact: true});
  await h.click(said, {ox: 0.4, after: 800});
  await h.moveTo(said, {ox: 0.75});
  await h.pause(600);
  await h.result(2200);
  return L.finish(f, {closing: 'Main now ends with Say: The ferry leaves at dusk.'});
};
