// Makes a route: random order, a wait range and new picks each time in its
// settings, two points placed on the map, then one point's own wait and spread.
// Fake server data: --data=test/fixtures/npc_browser (from animus-web/app/).
module.exports = async (L) => {
  const {film: f, page, h} = await L.pairedSession('07-routes');
  await page.waitForTimeout(800);
  f.mark();
  await h.pause(300);
  await h.kind('Routes');
  await h.click(page.getByRole('button', {name: 'New route', exact: true}).first(), {after: 700, noReveal: true});
  const dialog = page.getByRole('dialog', {name: 'New route'});
  await h.type(dialog.getByRole('textbox', {name: 'Name'}), 'Harbor walk', {after: 300});
  await h.click(dialog.getByRole('button', {name: 'Create route', exact: true}), {after: 1200});
  await L.opened(page, 'Harbor walk');
  await L.clearToasts(page);
  const editor = page.getByRole('main');
  const map = editor.getByRole('group', {name: /^Route map\. /});
  await h.click(editor.getByRole('button', {name: 'Add points', exact: true}), {after: 500});
  // Empty spots on the new route's map (x -5 to 11, z -5 to 11; the four points sit at 0 and 6).
  for (const [ox, oy] of [[0.72, 0.2], [0.3, 0.86]]) await h.click(map, {ox, oy, after: 700, noReveal: true});
  await h.click(editor.getByRole('button', {name: 'Select', exact: true}), {after: 500});
  await h.result(1500);
  await h.pick(editor.getByRole('combobox', {name: 'Order'}), 'Random');
  await h.click(editor.getByRole('button', {name: /^Route settings/}), {ox: 0.3, after: 700});
  await h.click(editor.getByRole('radio', {name: 'Range', exact: true}), {after: 500});
  await h.type(editor.getByRole('spinbutton', {name: 'Shortest wait'}), '2', {clear: true, after: 300});
  await h.type(editor.getByRole('spinbutton', {name: 'Longest wait'}), '5', {clear: true, after: 300});
  await h.click(editor.getByRole('radio', {name: 'New each time', exact: true}), {after: 700});
  await h.result(1500);
  await h.click(map.getByRole('button', {name: 'Point 1', exact: true}), {after: 800, noReveal: true});
  const point = page.getByRole('tabpanel', {name: 'Point'});
  await h.type(point.getByRole('spinbutton', {name: 'Wait', exact: true}), '3', {after: 300});
  await h.type(point.getByRole('spinbutton', {name: 'Spread', exact: true}), '1', {after: 300});
  await h.result(2000);
  return L.finish(f, {closing: 'Harbor walk: random order, waits 2 to 5 s; point 1 waits 3 s with spread 1'});
};
