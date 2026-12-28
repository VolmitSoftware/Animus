// Builds a shop with a trade and an offer that buys, shows it as a chest window
// and as the trading screen (Advanced), and gives it to an NPC in Settings.
// The fishmonger is used because the baker already opens a shop.
// Fake server data: --data=test/fixtures/npc_browser (from animus-web/app/).
module.exports = async (L) => {
  const {film: f, page, h} = await L.pairedSession('06-shop-offers');
  await page.waitForTimeout(800);
  f.mark();
  await h.pause(300);
  await h.kind('Shops');
  await h.click(page.getByRole('button', {name: 'New shop', exact: true}).first(), {after: 700, noReveal: true});
  const dialog = page.getByRole('dialog', {name: 'New shop'});
  await h.type(dialog.getByRole('textbox', {name: 'Title'}), '&3Harbor Goods', {after: 300});
  await h.hover(dialog.getByRole('combobox', {name: 'Start from'}), 700);
  await h.click(dialog.getByRole('button', {name: 'Create shop', exact: true}), {after: 1000});
  await L.opened(page, 'Harbor Goods');
  await L.clearToasts(page);
  const offers = page.getByRole('tabpanel', {name: 'Offers'});
  const add = async (kind) => {
    await h.click(offers.getByRole('button', {name: 'Add offer', exact: true}), {after: 500});
    await h.click(page.getByRole('menuitem', {name: kind, exact: true}), {after: 900, noReveal: true});
  };
  await add('Trade');
  await h.pick(offers.getByRole('button', {name: /^Gives,/}), 'Enchanted book', {search: 'enchanted bo', after: 800});
  await h.type(offers.getByRole('spinbutton', {name: 'Takes, amount'}), '2', {clear: true, after: 900});
  await h.result(1500);
  await add('Buys');
  await h.type(offers.getByRole('spinbutton', {name: 'Pays'}), '25', {clear: true, after: 300});
  await h.result(1500);
  await h.mode('advanced');
  const shown = page.getByRole('tabpanel', {name: 'Preview'}).getByRole('combobox', {name: 'Shown as'});
  await h.pick(shown, 'Trading screen', {after: 900});
  await h.result(2000);
  await h.pick(shown, 'Chest window', {after: 900});
  await h.result(1600);
  await h.tab('Settings', {after: 800});
  await h.pick(page.getByRole('group', {name: 'Opened by'}).getByRole('button', {name: /^Add NPC/}), 'Fishmonger', {after: 1000});
  await h.result(2000);
  return L.finish(f, {closing: 'Harbor Goods: a trade and a buy offer, opened by the fishmonger'});
};
