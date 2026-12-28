// Run on the server (Advanced): the events that town:bells can start
// on change to those of players and the server, and the list of server
// behaviors names it.
// Offline: no fake server needed. fixture: fixtures/harbor-server (opened as a
// data folder before filming).
const path = require('node:path');

module.exports = async (L) => {
  const f = await L.session({id: '20-server-behaviors'});
  await f.context.addInitScript(() => { try { localStorage.setItem('animus.mode', 'advanced'); } catch (e) {} });
  await f.setup.goto(`${L.SITE}/#/`);
  const chooser = f.setup.waitForEvent('filechooser', {timeout: 20000});
  await L.shell.startAction(f.setup, 'Open folder');
  await (await chooser).setFiles(path.join(__dirname, 'fixtures', 'harbor-server'));
  const ws = await L.workspaceHash(f.setup);
  await f.setup.waitForTimeout(1200);
  const page = await f.start(`${L.SITE}/${ws}/behavior/town%3Abells`);
  const h = L.human(f);
  await L.opened(page, 'Bells');
  await L.clearToasts(page);
  // Opened before filming, so that the trigger and the setting are on one screen.
  await page.getByRole('group', {name: 'Triggers'}).getByRole('button', {name: / runs /}).first().click();
  await page.getByRole('button', {name: /^Settings Runs/}).click();
  await page.mouse.move(f.pos.x, f.pos.y);
  await page.waitForTimeout(1500);
  const event = page.getByRole('button', {name: /^Event,/});
  f.mark();
  await h.click(event, {after: 900});
  await h.hover(L.option(page, 'On click'), 900);
  await h.result(1500);
  await h.key('Escape', 500);
  const server = page.getByRole('radiogroup', {name: 'Run on the server'});
  await h.hover(server, 900);
  await h.turn(server, 'On', {after: 1000});
  await h.click(event, {after: 900});
  await h.hover(L.option(page, 'Player joins'), 900);
  await h.result(1800);
  await h.key('Escape', 500);
  await h.kind('Server behaviors', {after: 1200});
  const listed = page.getByRole('main').getByText('town:bells');
  await listed.first().waitFor();
  await h.moveTo(listed, {ox: 1.4});
  await h.result(2400);
  return L.finish(f, {closing: 'town:bells runs on the server and is listed in server-behaviors.json'});
};
