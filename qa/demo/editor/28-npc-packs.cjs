// A pack, opened from Packs in Advanced: sets market-stalls to 1.1.0, rewrites
// its description and adds the economy module as optional.
// Fake server data: --data=../../qa/demo/editor/fixtures/town-deep (from animus-web/app/).
module.exports = async (L) => {
  const {film: f, page, h} = await L.pairedSession('28-npc-packs');
  await page.waitForTimeout(1200);
  f.mark();
  await h.pause(300);
  await h.mode('advanced');
  await h.kind('Packs');
  await h.click(L.file(page, 'Market stalls'), {after: 1400});
  const pack = page.getByRole('main');
  await h.type(pack.getByRole('textbox', {name: 'Version'}), '1.1.0', {clear: true, after: 300});
  await h.type(pack.getByRole('textbox', {name: 'Description'}), 'Stall keepers who buy and sell at the town market.', {clear: true, delay: 40, after: 300});
  await h.result(1500);
  const modules = pack.getByRole('group', {name: 'Modules'});
  await h.click(modules.getByRole('button', {name: 'Add module', exact: true}), {after: 900});
  await h.type(modules.getByRole('textbox', {name: 'Name'}), 'economy', {clear: true, after: 300});
  await h.key('Enter', 600);
  await h.turn(modules.getByRole('radiogroup', {name: 'Required'}), 'Off', {after: 600});
  await h.moveTo(modules.getByRole('button', {name: /^economy/}), {ox: 0.6, noReveal: true});
  await h.result(2200);
  return L.finish(f, {closing: 'market-stalls 1.1.0 uses the economy module, now optional'});
};
