// Steps around the frame of the editor, for the clips in qa/demo/editor.
// Everything is found by role and name, so a new look changes nothing here.

const workspaceAddress = () => /^#\/workspace\/[^/?]+/.exec(location.hash)?.[0];

/** Presses [name] under "Open" on Start: "Open folder", "Open zip", "Blank workspace". */
async function startAction(page, name) {
  await page.getByRole('button', {name, exact: true}).click();
}

/** Waits until a workspace shows its frame, and returns its address. */
async function workspaceOpen(page) {
  const address = await page.waitForFunction(workspaceAddress);
  await page.getByRole('tab', {name: 'NPCs', exact: true}).waitFor();
  return address.jsonValue();
}

/** Opens the workspace of the examples from Start. */
async function openExamples(page) {
  await page.getByRole('button', {name: 'Innkeeper', exact: true}).dblclick();
  await workspaceOpen(page);
}

/** Makes a blank workspace from Start and names it in its Overview. */
async function blankWorkspace(page, name) {
  await startAction(page, 'Blank workspace');
  // A blank workspace opens with the form for its first NPC over it.
  await page.getByRole('dialog', {name: 'New NPC'}).getByRole('button', {name: 'Cancel', exact: true}).click();
  await workspaceOpen(page);
  const field = page.getByRole('textbox', {name: 'Name', exact: true});
  await field.fill(name);
  await field.press('Enter');
}

/** Opens the file dialog of the Blockbench import in the form of a new rig. */
async function importBlockbench(page) {
  const address = await workspaceOpen(page);
  await page.evaluate(hash => { location.hash = hash; }, `${address}/new/rig`);
  await page.getByRole('dialog').getByRole('button', {name: 'Import .bbmodel', exact: true}).click();
}

/** Waits until the footer says that the server of the open workspace is online. */
async function waitOnline(page, timeout = 20000) {
  await page.getByRole('contentinfo').getByText(/^Online/).waitFor({timeout});
}

/** Waits until every edit is stored: before that the page asks before it closes. */
async function stored(page) {
  await page.waitForFunction(() => window.dispatchEvent(new Event('beforeunload', {cancelable: true})));
}

module.exports = {startAction, workspaceOpen, openExamples, blankWorkspace, importBlockbench, waitOnline, stored};
