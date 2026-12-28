// The connection: online, reconnecting while the server's editor listener is down
// (the status bar and the Overview both say so), Try now once it is back, and
// the resync in the Server tab's activity.
// Needs a real server (ANIMUS_PAIR_LINK) on the town stage, and two shell commands
// that cut and restore the editor link mid-clip (the burner toggles [editor] listenerEnabled in
// plugins/Animus/config.toml, which Animus hotloads):
//   ANIMUS_LINK_DOWN="sed -i '' 's/^listenerEnabled = true/listenerEnabled = false/' <config.toml>"
//   ANIMUS_LINK_UP="sed -i '' 's/^listenerEnabled = false/listenerEnabled = true/' <config.toml>"
// While the link is down the browser logs refused connections; that is expected.
const {execSync} = require('node:child_process');

module.exports = async (L) => {
  const down = process.env.ANIMUS_LINK_DOWN, up = process.env.ANIMUS_LINK_UP;
  if (!down || !up) throw new Error('44-live-bar needs ANIMUS_LINK_DOWN and ANIMUS_LINK_UP');
  const {film: f, page, h} = await L.pairedSession('44-live-bar', {real: true, mode: 'advanced'});
  const connection = page.getByRole('main').getByRole('group', {name: 'Connection'});
  await connection.waitFor();
  await page.mouse.move(f.pos.x, f.pos.y);
  await page.waitForTimeout(1200);
  const badge = page.getByRole('contentinfo').getByRole('button', {name: /^Connection:/});
  f.mark();
  await h.pause(300);
  await rest(h, badge);
  await h.result(1600);
  await rest(h, connection.getByText('Online', {exact: true}));
  await h.result(1800);
  execSync(down, {stdio: 'ignore'});
  await badge.filter({hasText: 'Not reachable'}).waitFor();
  await h.moveTo(connection.getByText(/Next try at/), {ox: 0.4, oy: 2.2, noReveal: true});
  await h.result(2000);
  await rest(h, badge);
  await h.result(1800);
  // The cursor rests on Try now before the link comes back; the editor's own retry can win the race, so the press is skipped then.
  const retry = connection.getByRole('button', {name: 'Try now'});
  await h.hover(retry, 600);
  execSync(up, {stdio: 'ignore'});
  await page.waitForTimeout(900);
  if (await retry.isVisible().catch(() => false)) {
    await page.mouse.down(); await L.sleep(60); await page.mouse.up();
  }
  await badge.filter({hasText: 'Online'}).waitFor();
  await h.result(1500);
  await h.dock('Server', {after: 600});
  const server = page.getByRole('tabpanel', {name: 'Server'});
  await h.click(server.getByRole('button', {name: 'Activity'}), {after: 500, noReveal: true});
  await h.moveTo(server.getByText(/^Resynced with the server/), {ox: 1.2, noReveal: true});
  await h.result(2200);
  return L.finish(f, {closing: 'Online, not reachable while the link was down, then online again'});
};

/** Rests beside [loc], so its words stay readable. */
async function rest(h, loc) {
  await h.moveTo(loc, {ox: -0.25, noReveal: true});
  await h.pause(400);
}
