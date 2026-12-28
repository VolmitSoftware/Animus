// The NPC preview drawing the server's real terrain around the guard and its patrol:
// terrain off and on, then a wider radius and an orbit along the route.
// Needs a real server (ANIMUS_PAIR_LINK; a console pairing has every scope, terrain included)
// on the town stage, with town/guard walking the patrol route.
module.exports = async (L) => {
  const {film: f, page, h} = await L.pairedSession('46-terrain-stage', {real: true});
  await L.file(page, 'Guard').click();
  await L.opened(page, 'Guard');
  const stage = page.getByRole('img', {name: 'Preview of Guard'});
  const terrainDrawn = async () => {
    await page.waitForTimeout(500);
    await page.getByText('Loading terrain').waitFor({state: 'detached', timeout: 30000});
  };
  await stage.waitFor();
  await terrainDrawn();
  await L.clearToasts(page);
  // A wide preview, with enough of the ground in it.
  const bar = await page.getByRole('separator', {name: 'Preview and problems'}).boundingBox();
  await page.mouse.move(bar.x, 700); await page.mouse.down();
  await page.mouse.move(850, 700, {steps: 12}); await page.mouse.up();
  await stage.hover();
  for (let i = 0; i < 4; i++) { await page.mouse.wheel(0, 240); await page.waitForTimeout(120); }
  await terrainDrawn();
  await page.mouse.move(f.pos.x, f.pos.y);
  await page.waitForTimeout(2000);
  const view = async (role, name) => {
    await h.click(page.getByRole('button', {name: 'More for the view'}), {after: 500, noReveal: true});
    await h.click(page.getByRole(role, {name, exact: true}), {after: 300, noReveal: true});
  };
  f.mark();
  await h.pause(300);
  await h.hover(stage, 400);
  await h.result(2500);
  await view('menuitemcheckbox', 'Terrain');
  await h.result(2000);
  await view('menuitemcheckbox', 'Terrain');
  await terrainDrawn();
  await h.result(1500);
  await view('menuitem', 'Radius');
  await h.click(page.getByRole('menuitemradio', {name: '24 blocks', exact: true}), {after: 300, noReveal: true});
  await terrainDrawn();
  await h.result(2000);
  await drag(h, f, stage, [0.6, 0.45], [0.42, 0.55]);
  await h.result(2500);
  return L.finish(f, {closing: 'The stage draws the server blocks around the guard and its patrol'});
};

/** Presses on [loc] at [from] (fractions of its box), glides to [to] and releases: an orbit. */
async function drag(h, f, loc, from, to) {
  const b = await loc.first().boundingBox();
  await h.glide(b.x + b.width * from[0], b.y + b.height * from[1]);
  await h.pause(300);
  await f.page.mouse.down();
  await h.glide(b.x + b.width * to[0], b.y + b.height * to[1]);
  await f.page.mouse.up();
}
