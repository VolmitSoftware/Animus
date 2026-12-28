// A step that takes a value: a new Repeat step's Times switches from a typed
// number to an expression, and the line below the field says what is wrong in it.
// Offline: no fake server needed. The example workspace is made before filming.
module.exports = async (L) => {
  const f = await L.session({id: '19-typed-values'});
  await f.context.addInitScript(() => { try { localStorage.setItem('animus.mode', 'advanced'); } catch (e) {} });
  const ws = await L.examplesWorkspace(f.setup);
  const page = await f.start(`${L.SITE}/${ws}/behavior/greeter%3Agreeter`);
  const h = L.human(f);
  await L.opened(page, 'Greeter');
  await L.clearToasts(page);
  // Folding Main before filming brings the Wave routine up the page.
  await page.getByRole('button', {name: /^Main/}).first().click();
  await page.waitForTimeout(1500);
  const steps = page.getByRole('group', {name: 'Steps of Wave', exact: true});
  f.mark();
  await h.pause(300);
  await h.pick(steps.getByRole('button', {name: 'Add step', exact: true}), 'Repeat', {search: 'repeat', after: 1000});
  const times = steps.getByRole('group', {name: 'Times', exact: true});
  await h.hover(times.getByRole('spinbutton', {name: 'Times'}), 900);
  await h.click(times.getByRole('button', {name: /^Fill Times from/}), {after: 700});
  await h.hover(page.getByRole('menuitemradio', {name: 'From a variable'}), 700);
  await h.click(page.getByRole('menuitemradio', {name: 'From an expression'}), {after: 900, noReveal: true});
  const expr = times.getByRole('textbox', {name: 'Times'});
  await h.type(expr, 'min(3, player.level', {clear: true, after: 400});
  // The line below the field says what is wrong as soon as the focus leaves it.
  await page.evaluate(() => document.activeElement.blur());
  const problem = times.getByRole('alert');
  await problem.waitFor();
  await h.moveTo(problem, {ox: 1.08});
  await h.pause(600);
  await h.result(2000);
  await h.click(expr, {ox: 0.95, after: 300});
  await page.keyboard.press('End');
  await page.keyboard.type(')', {delay: L.slow(50)});
  await page.keyboard.press('Escape');
  const header = steps.getByRole('button', {name: 'Repeat min(3, player.level) times', exact: true});
  await header.waitFor();
  await h.moveTo(header, {ox: 0.8});
  await h.pause(600);
  await h.result(2200);
  return L.finish(f, {closing: 'Times is now min(3, player.level), checked by the editor'});
};
