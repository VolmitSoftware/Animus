// Pairs the editor with a server by opening its link, then lists the server's NPCs.
// Fake server data: --data=test/fixtures/npc_browser (from animus-web/app/).
module.exports = async (L) => {
  await L.resetFake();
  const f = await L.session({id: '01-pair-server'});
  const page = await f.start(`${L.SITE}/#/`);
  const h = L.human(f);
  const field = page.getByRole('textbox', {name: 'Pairing link'});
  await field.waitFor();
  await page.waitForTimeout(1200);
  const {link, code} = await L.control('pair?paths=both', {});
  f.mark();
  await h.pause(400);
  await h.hover(page.getByRole('heading', {name: 'Pair a server'}), 1000);
  await h.click(field, {after: 400});
  await page.keyboard.insertText(link || `${L.SITE}/#/pair/${code}`); // a paste, not typing
  await h.result(1500);
  // The page reads the link as soon as it is there.
  const card = page.getByRole('main');
  await card.getByRole('heading', {name: /^Pair /, level: 1}).waitFor();
  await h.result(1500);
  // Rest just past each line so the cursor does not cover it.
  await h.moveTo(card.getByText(/^Works until/), {ox: 1.2});
  await h.pause(1200);
  await h.hover(card.getByRole('radiogroup', {name: 'Remember this browser'}), 1200);
  await h.click(card.getByRole('button', {name: 'Pair', exact: true}), {after: 600});
  await L.shell.waitOnline(page, 20000);
  await h.result(2000);
  await h.dock('NPCs');
  await h.hover(L.file(page, 'Baker'), 600);
  await h.result(2200);
  return L.finish(f, {closing: 'Paired with the server; every NPC is listed by name'});
};
