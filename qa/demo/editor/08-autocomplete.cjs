// Completion of a placeholder and a colour tag in a new conversation:
// {player_name} and <red> in a line, then a Give item step's item picked by its name.
// Fake server data: --data=test/fixtures/npc_browser (from animus-web/app/).
module.exports = async (L) => {
  const {film: f, page, h, ws} = await L.pairedSession('08-autocomplete');
  // Unfilmed: a new conversation to type in.
  await page.evaluate((hash) => { location.hash = hash; }, `${ws}/new/conversation`);
  const dialog = page.getByRole('dialog', {name: 'New conversation'});
  await dialog.getByRole('textbox', {name: 'Name'}).fill('Harbor welcome');
  await dialog.getByRole('button', {name: 'Create conversation', exact: true}).click();
  await L.opened(page, 'Harbor welcome');
  await L.clearToasts(page);
  await page.mouse.move(f.pos.x, f.pos.y);
  await page.waitForTimeout(1200);
  // Types into the focused field at the clip's typing speed.
  const say = async (text, hold = 500) => {
    await page.keyboard.type(text, {delay: L.slow(60)});
    await h.pause(hold);
  };
  const script = page.getByRole('main');
  f.mark();
  await h.pause(300);
  await h.click(script.getByRole('textbox', {name: 'Line'}).first(), {after: 200});
  await h.key('ControlOrMeta+a', 200);
  await say('Hello ', 200);
  await say('{', 1500);
  await h.key('Enter', 700);
  await say(', ', 200);
  await say('<re', 1500);
  await h.key('Enter', 700);
  await say('welcome aboard', 900);
  await h.result(1500);
  await h.click(script.getByRole('button', {name: 'Add step', exact: true}).last(), {after: 500});
  await h.click(page.getByRole('menuitem', {name: 'Do', exact: true}), {after: 800, noReveal: true});
  await h.pick(script.getByRole('button', {name: /^Action,/}), 'Give item', {search: 'give', after: 800});
  await h.pick(script.getByRole('button', {name: /^Item,/}), 'Diamond sword', {search: 'diamond sw', after: 900});
  await h.result(2000);
  return L.finish(f, {closing: 'Completed {player_name} and <red>, then picked Diamond sword by name'});
};
