// Shared setup for the rig clips (32-37). Not a clip: record.cjs only picks
// up files named NN-*.cjs. The rig clips run offline, in a blank workspace,
// with no fake server or pairing: the knight comes from a Blockbench import.
const path = require('node:path');

const KNIGHT = path.join(__dirname, '..', 'stage', 'assets', 'knight.bbmodel');

/** Waits until the rig is open and its stage has drawn every model. */
async function drawn(L, page) {
  await L.opened(page, 'Knight');
  // The stage tells its frame count and what is not built only as data attributes.
  await page.waitForFunction(() => {
    const stage = document.querySelector('[data-stage]');
    return stage && Number(stage.dataset.frames) > 0 && stage.dataset.unbuilt === '0';
  }, null, {timeout: 30000});
}

/** The picture of the knight. */
const stage = (page) => page.getByRole('main').getByRole('img', {name: /^Knight, /});

/** The column beside the stage: Bones, Bone, Keyframe and Problems. */
const dock = (page) => page.getByRole('complementary', {name: 'Preview and problems'});

/** A tab of that column. */
const dockTab = (page, name) => dock(page).getByRole('tab', {name: new RegExp(`^${name}( \\d|$)`)});

/** A bone's row in the tree of the bones, by its id. */
const bone = (page, id) => dock(page).getByRole('group', {name: 'Bones'}).getByRole('button', {name: new RegExp(`^${id}( |$)`)});

/** A handle of the picked bone, such as "Rotate arm_r along X". */
const handle = (page, name) => page.getByRole('main').getByRole('button', {name, exact: true});

/** The part of the timeline that plays: Play, the speed, the end and the length. */
const playback = (page) => page.getByRole('main').getByRole('group', {name: 'Playback'});

/** Picks an animation of the rig, or the rest pose. */
const animation = (h, page, name) => fromMenu(h, page, page.getByRole('main').getByRole('button', {name: /^Animation, /}), name);

/** Opens the menu of [button] and picks [name]. */
async function fromMenu(h, page, button, name) {
  await h.click(button, {after: 600, noReveal: true});
  await h.click(page.getByRole('menuitemradio', {name, exact: true}), {after: 700, noReveal: true});
}

/**
 * A film page on the knight's rig, with nothing filmed yet. The knight is
 * imported into a blank workspace (its hitbox group is left out by the
 * import). [prepare] runs on the film page after the stage draws, for
 * unfilmed edits.
 */
async function knightSession(L, id, {prepare} = {}) {
  const film = await L.session({id});
  await L.blankWorkspace(film.setup, 'Town');
  const chooser = film.setup.waitForEvent('filechooser');
  await L.shell.importBlockbench(film.setup);
  await (await chooser).setFiles(KNIGHT);
  await L.opened(film.setup, 'Knight');
  const url = film.setup.url();
  // The workspace is stored after the import's toast; the film page reopens it from storage.
  await film.setup.waitForTimeout(1500);
  const page = await film.start(url);
  await drawn(L, page);
  if (prepare) await prepare(page);
  await L.clearToasts(page);
  await page.waitForTimeout(1200);
  return {film, page, h: L.human(film)};
}

/** Drags with the mouse button held, the cursor gliding from [loc]'s middle by (dx, dy). */
async function drag(film, h, loc, dx, dy, {rest = 400, hold = 250} = {}) {
  await h.moveTo(loc, {noReveal: true});
  await h.pause(rest);
  const page = film.page;
  await page.mouse.down();
  await h.pause(hold);
  const {x, y} = film.pos;
  const n = 18;
  for (let i = 1; i <= n; i++) {
    const t = i / n, e = t < 0.5 ? 2 * t * t : 1 - Math.pow(-2 * t + 2, 2) / 2;
    await page.mouse.move(x + dx * e, y + dy * e);
    await h.pause(28);
  }
  film.pos = {x: x + dx, y: y + dy};
  await h.pause(hold);
  await page.mouse.up();
  await h.pause(500);
}

module.exports = {KNIGHT, drawn, stage, dock, dockTab, bone, handle, playback, animation, fromMenu, knightSession, drag};
