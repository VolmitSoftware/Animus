// Writes a conversation from the keyboard, deletes the question it starts with,
// tests it in the browser and gives it to an NPC.
// Fake server data: --data=test/fixtures/npc_browser (from animus-web/app/).
module.exports = async (L) => {
  const {film: f, page, h} = await L.pairedSession('05-conversation');
  await page.waitForTimeout(800);
  // Types into the focused line at the clip's typing speed.
  const say = async (text, hold = 600) => {
    await page.keyboard.type(text, {delay: L.slow(55)});
    await h.pause(hold);
  };
  f.mark();
  await h.pause(300);
  await h.kind('Conversations');
  await h.click(page.getByRole('button', {name: 'New conversation', exact: true}).first(), {after: 800, noReveal: true});
  const dialog = page.getByRole('dialog', {name: 'New conversation'});
  await h.type(dialog.getByRole('textbox', {name: 'Name'}), 'Harbor welcome', {after: 300});
  await h.click(dialog.getByRole('button', {name: 'Create conversation', exact: true}), {after: 1200});
  await L.opened(page, 'Harbor welcome');
  await L.clearToasts(page);
  const script = page.getByRole('main');
  await h.click(script.getByRole('textbox', {name: 'Line'}).first(), {after: 200});
  await h.key('ControlOrMeta+a', 200);
  await say('Welcome to the harbor, ', 200);
  await say('{', 1400);
  await h.key('Enter', 900);
  await h.key('End', 200);
  await h.key('Enter', 500);
  await say('Where to? [Ferry] [Market]', 1000);
  await h.key('Enter', 600);
  await h.result(1600);
  await h.key('ControlOrMeta+Enter', 500);
  await say('The ferry leaves at dusk.', 1000);
  const old = 'What brings you here?';
  await h.hover(script.getByRole('group', {name: old, exact: true}), 400);
  await h.click(script.getByRole('button', {name: `More, ${old}`, exact: true}), {after: 500});
  await h.click(page.getByRole('menuitem', {name: 'Delete', exact: true}), {after: 900, noReveal: true});
  // What followed its answers is not reached any more, and goes too.
  for (const part of ['Just looking', 'Goodbye']) await h.click(script.getByRole('button', {name: `Delete ${part}`, exact: true}), {after: 700});
  await L.clearToasts(page);
  await h.result(1500);
  const test = page.getByRole('tabpanel', {name: 'Test'});
  await h.click(test.getByRole('button', {name: 'Run', exact: true}), {after: 1200});
  await h.click(test.getByRole('group', {name: 'Answers'}).getByRole('button', {name: 'Ferry', exact: true}), {after: 900});
  await h.result(2000);
  await h.pick(script.getByRole('button', {name: 'Add NPC or trait group', exact: true}), 'Fishmonger');
  await h.result(2000);
  return L.finish(f, {closing: 'A question with two answers, said by the fishmonger'});
};
