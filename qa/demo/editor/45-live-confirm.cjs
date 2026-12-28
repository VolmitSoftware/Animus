// Sending a browser workspace to a paired server (Advanced): the server holds the mayor
// differently, so Use mine is picked, and Send asks before it replaces the server's copy.
// Needs a real server (ANIMUS_PAIR_LINK) on the town stage, with town/mayor named "Mayor".
// Before filming it makes a blank workspace, gets town/mayor from the server and renames it
// there, so the copies differ. Put the name back after a take before recording again:
//   animus edit town/mayor {"name":"Mayor"}
module.exports = async (L) => {
  const f = await L.session({id: '45-live-confirm'});
  await f.context.addInitScript(() => { try { localStorage.setItem('animus.mode', 'advanced'); } catch (e) {} });
  const setup = f.setup;
  setup.setDefaultTimeout(30000);
  await L.pair(setup, {code: L.pairCodeFromEnv()});
  const ws = await L.blankWorkspace(setup, 'Town edits');
  await setup.goto(`${L.SITE}/${ws}/sync`);
  const there = setup.getByRole('tabpanel', {name: 'Server'});
  await there.getByRole('radio', {name: 'Get'}).click();
  await there.getByText(/^\d+ not here/).waitFor();
  // Every file is ticked at first.
  const ticked = there.getByRole('button', {name: /^Select /, pressed: true});
  for (let left = await ticked.count(); left > 0; left--) await ticked.first().click();
  await there.getByRole('button', {name: 'Select Mayor', exact: true}).click();
  await there.getByRole('button', {name: 'Get 1', exact: true}).click();
  await setup.getByText(/^Got 1 file/).first().waitFor();
  await setup.goto(`${L.SITE}/${ws}/npc/${encodeURIComponent('town/mayor')}`);
  await L.opened(setup, 'Mayor');
  await setup.getByRole('main').getByRole('textbox', {name: 'Name', exact: true}).fill('&6Mayor Elena');
  await setup.waitForTimeout(1500);
  const page = await f.start(`${L.SITE}/${ws}/sync`);
  page.setDefaultTimeout(30000);
  const h = L.human(f);
  const send = page.getByRole('tabpanel', {name: 'Server'});
  const summary = send.getByText(/\d+ new, \d+ changed, \d+ same/);
  await summary.waitFor();
  await L.clearToasts(page);
  await page.waitForTimeout(1200);
  f.mark();
  await h.pause(300);
  await h.moveTo(summary, {ox: 1.1, noReveal: true});
  await h.result(1800);
  await h.click(send.getByRole('button', {name: /^Mayor Elena/}), {after: 900, noReveal: true});
  await h.hover(page.getByRole('list', {name: 'Changed fields'}).getByRole('listitem').first(), 1500);
  await h.click(send.getByRole('radio', {name: 'Use mine'}), {after: 800, noReveal: true});
  await h.type(send.getByRole('textbox', {name: 'Change note'}), 'Rename the mayor', {after: 400});
  await h.click(send.getByRole('button', {name: 'Send 1', exact: true}), {after: 600, noReveal: true});
  const confirm = page.getByRole('alertdialog', {name: /^Replace 1 file/});
  await confirm.waitFor();
  // Under the question, so the cursor does not cover what it replaces.
  await h.moveTo(confirm.getByText('Mayor Elena'), {ox: 0.3, oy: 2.6, noReveal: true});
  await h.result(2500);
  await h.click(confirm.getByRole('button', {name: 'Replace and send'}), {after: 1200, noReveal: true});
  const done = send.getByText(/^Sent 1 file/);
  await done.waitFor();
  // Beside the result line, so the cursor does not cover the change id.
  await h.moveTo(done, {ox: 1.15, noReveal: true});
  await h.result(2500);
  return L.finish(f, {closing: 'Send asked first, then replaced the mayor on the server'});
};
