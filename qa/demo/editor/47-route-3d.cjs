// The route's 3D view: the guard's patrol drawn over the town's real blocks,
// then framed on a point picked from the list, and an orbit around it.
// Needs a real server (ANIMUS_PAIR_LINK; a console pairing has every scope, terrain included)
// on the town stage.
module.exports = async (L) => {
  const {film: f, page, h} = await L.pairedSession('47-route-3d', {path: '/route/patrol', real: true});
  await L.opened(page, 'Patrol');
  await L.clearToasts(page);
  await page.mouse.move(f.pos.x, f.pos.y);
  await page.waitForTimeout(1500);
  const side = page.getByRole('complementary', {name: 'Preview and problems'});
  f.mark();
  await h.pause(300);
  await h.hover(page.getByRole('group', {name: /^Route map\./}), 600);
  await h.result(1800);
  await h.click(side.getByRole('tab', {name: '3D'}), {after: 500, noReveal: true});
  const view = side.getByRole('img', {name: 'Route in 3D'});
  await drawn(page, view);
  await h.hover(view, 400);
  await h.result(2500);
  await h.click(page.getByRole('button', {name: /^Point 3, /}), {after: 900, noReveal: true});
  await h.click(side.getByRole('tab', {name: '3D'}), {after: 300, noReveal: true});
  await drawn(page, view);
  await h.hover(view, 300);
  await h.result(2200);
  await drag(h, f, view, [0.7, 0.5], [0.35, 0.45]);
  await h.result(2500);
  return L.finish(f, {closing: 'The route in 3D over the town, framed on point 3'});
};

/** Waits until [view] stands and its terrain is loaded. */
async function drawn(page, view) {
  await view.waitFor();
  await page.waitForTimeout(500);
  await page.getByText('Loading terrain').waitFor({state: 'detached', timeout: 30000});
}

/** Presses on [loc] at [from] (fractions of its box), glides to [to] and releases: an orbit. */
async function drag(h, f, loc, from, to) {
  const b = await loc.first().boundingBox();
  await h.glide(b.x + b.width * from[0], b.y + b.height * from[1]);
  await h.pause(300);
  await f.page.mouse.down();
  await h.glide(b.x + b.width * to[0], b.y + b.height * to[1]);
  await f.page.mouse.up();
}
