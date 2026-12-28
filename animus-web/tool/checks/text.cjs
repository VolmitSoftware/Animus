// Writing in a real browser: where the caret stands while the page is built
// again, the list of suggestions beside it, the marks under wrong words, the
// code of a file, and steps that are dragged. At a desktop and at a phone.
//   node tool/checks/text.cjs [name of one check]
const assert = require('assert');
const fs = require('fs');
const os = require('os');
const path = require('path');

const {open} = require('../page.cjs');

// A Mac scrolls with Home and End, and moves the caret with Command.
const [top, end] = process.platform === 'darwin' ? ['Meta+ArrowUp', 'Meta+ArrowRight'] : ['Control+Home', 'End'];
const fixtures = path.resolve(__dirname, '../../app/test/fixtures');
const say = text => ({type: 'action', capability: 'animus:say', arguments: {text}});
const steps = (...all) => ({type: 'sequence', steps: all});
const guard = {
  schemaVersion: 1, revision: 1, id: 'town:guard', entry: 'main',
  variables: {count: {type: 'integer', initial: 0}},
  routines: {
    main: steps(
      say('Halt!'),
      {type: 'wait', ticks: 40},
      {type: 'condition', expression: 'count > 2', then: steps(say('Pass.')), else: say('Who is there?')},
      {type: 'action', capability: 'animus:give-item', arguments: {item: 'minecraft:bread', amount: 1}},
    ),
    alarm: steps(say('Alarm!'), {type: 'repeat', count: 2, body: say('Fire!')}),
  },
  triggers: [{id: 'click', event: 'interaction'}],
};
const talk = {
  schemaVersion: 1, revision: 1, id: 'town:talk', entry: 'main',
  routines: {
    main: steps(say('Hello there.'), say('Nice weather.'), {type: 'action', capability: 'animus:choices', arguments: {id: 'what', prompt: 'What now?', options: [{id: 'bread', text: 'Bread'}, {id: 'bye', text: 'Bye'}]}}),
    bread: steps(say('Here you are.')),
  },
  triggers: [{id: 'click', event: 'interaction'}, {id: 'what-bread', event: 'dialogue_choice', dialogue: 'what', choice: 'bread', routine: 'bread'}],
};

// Steps.

async function openFolder(page, folder) {
  const chooser = page.waitForEvent('filechooser');
  await page.getByRole('button', {name: 'Open folder', exact: true}).click();
  await (await chooser).setFiles(folder);
  await page.waitForFunction(() => /^#\/workspace\//.test(location.hash));
}

/** The guard and the talk above as a folder on the disk. */
function town() {
  const folder = path.join(fs.mkdtempSync(path.join(os.tmpdir(), 'text-')), 'Town');
  fs.mkdirSync(path.join(folder, 'behaviors/town'), {recursive: true});
  fs.writeFileSync(path.join(folder, 'behaviors/town/guard.json'), JSON.stringify(guard, null, 2));
  fs.writeFileSync(path.join(folder, 'behaviors/town/talk.json'), JSON.stringify(talk, null, 2));
  return folder;
}

const show = (page, at) => page.evaluate(below => { location.hash = /^#\/workspace\/[^/?]+/.exec(location.hash)[0] + below; }, at);
const field = (page, name) => page.getByRole('main').getByLabel(name, {exact: true}).and(page.locator('input, textarea')).first();
const row = (page, name) => page.getByRole('main').getByRole('button', {name, exact: typeof name === 'string'}).last();

const words = box => box.evaluate(each => each.value);

/** The JSON of the open file, from its code. */
async function written(page, id) {
  await show(page, `/behavior/${encodeURIComponent(id)}?view=code`);
  const text = await words(page.getByRole('textbox', {name: /^Code of/}));
  await show(page, `/behavior/${encodeURIComponent(id)}`);
  return JSON.parse(text);
}

const said = list => list.map(step => step.arguments?.text ?? step.capability ?? step.type);

/** The suggestions, all of them in the window. */
async function suggestions(page, coarse) {
  const list = page.getByRole('listbox');
  await list.waitFor();
  const {width, height} = page.viewportSize(), at = await list.boundingBox();
  assert(at.x >= 0 && at.y >= 0 && at.x + at.width <= width + 1 && at.y + at.height <= height + 1, `the suggestions leave the window: ${JSON.stringify(at)}`);
  if (coarse) {
    const least = Math.min(...await list.getByRole('option').evaluateAll(all => all.map(each => each.getBoundingClientRect().height)));
    assert(least >= 44, `a suggestion is ${least} px high`);
  }
  return list;
}

const middle = async box => {
  const {x, y, width, height} = await box.boundingBox();
  return [x + width / 2, y + height / 2];
};

async function drag(page, from, [toX, toY]) {
  const [x, y] = await middle(from);
  await page.mouse.move(x, y);
  await page.mouse.down();
  await page.mouse.move((x + toX) / 2, (y + toY) / 2, {steps: 6});
  await page.mouse.move(toX, toY, {steps: 6});
  await page.mouse.up();
}

// What is checked.

const checks = {
  /** Typing in the middle of a line stays there, however fast it is. */
  async caret({page}) {
    await show(page, '/behavior/town%3Atalk');
    const line = field(page, 'Line');
    await line.click();
    await page.keyboard.press('Home');
    for (let at = 0; at < 6; at++) await page.keyboard.press('ArrowRight');
    await page.keyboard.type('my dear friend, how are you ', {delay: 0});
    assert.strictEqual(await words(line), 'Hello my dear friend, how are you there.');
    await page.keyboard.press('End');
    await page.keyboard.press('Enter');
    await page.keyboard.type('Second line.', {delay: 0});
    await page.keyboard.press('Enter');
    await page.keyboard.type('Third line.', {delay: 0});
    const file = await written(page, 'town:talk');
    assert.deepStrictEqual(said(file.routines.main.steps).slice(0, 4), ['Hello my dear friend, how are you there.', 'Second line.', 'Third line.', 'Nice weather.']);
  },

  /** The list opens at the caret, inside the window, and Enter takes a row. */
  async suggestions({page, coarse}) {
    await show(page, '/behavior/town%3Atalk');
    const line = field(page, 'Line');
    await line.click();
    await page.keyboard.press('End');
    await page.keyboard.type(' {pl');
    const list = await suggestions(page, coarse);
    assert(await line.evaluate(box => !!document.getElementById(box.getAttribute('aria-activedescendant'))), 'the field does not say which suggestion is picked');
    await page.keyboard.press('Enter');
    await list.waitFor({state: 'detached'});
    await page.keyboard.type('!');
    assert.strictEqual(await words(line), 'Hello there. {player_name}!');

    await show(page, '/behavior/town%3Aguard');
    await row(page, 'If count > 2').click();
    const asks = field(page, 'Expression');
    await asks.click();
    await page.keyboard.press('ControlOrMeta+a');
    await page.keyboard.type('fl');
    await suggestions(page, coarse);
    await page.keyboard.press('Escape');
    await page.getByRole('listbox').waitFor({state: 'detached'});
    assert.strictEqual(await words(asks), 'fl', 'Escape changed the words');
  },

  /** A word that is wrong has a line under it once the typing rests. */
  async marks({page}) {
    await show(page, '/behavior/town%3Aguard');
    await row(page, 'If count > 2').click();
    const asks = field(page, 'Expression');
    await asks.click();
    await page.keyboard.press('ControlOrMeta+a');
    await page.keyboard.type('cuont > 2');
    await page.keyboard.press('Escape');
    await page.keyboard.press('Tab');
    await page.waitForFunction(() => [...document.querySelectorAll('main *')].some(each => /wavy/.test(getComputedStyle(each).textDecorationLine + getComputedStyle(each).textDecorationStyle) && each.textContent === 'cuont'));
  },

  /** The code takes keys and values from the schema and is used as one step. */
  async code({page, coarse}) {
    await show(page, '/behavior/town%3Aguard?view=code');
    const code = page.getByRole('textbox', {name: /^Code of/});
    const before = JSON.parse(await words(code));
    await code.click();
    await page.keyboard.press(top);
    await page.keyboard.press(end);
    await page.keyboard.press('Enter');
    await page.keyboard.type('"ser');
    const list = await suggestions(page, coarse);
    await list.getByRole('option', {name: /^server/}).first().waitFor();
    await page.keyboard.press('Enter');
    await page.getByRole('button', {name: 'Discard'}).waitFor();
    await page.keyboard.press('Escape');
    const now = await words(code);
    assert(/"server":/.test(now), `the key is not in the code: ${now.slice(0, 80)}`);
    await page.getByRole('button', {name: 'Discard'}).click();
    assert.deepStrictEqual(JSON.parse(await words(code)), before);
  },

  /** A step goes where the line shows, also into another list. */
  async drag({page, coarse}) {
    if (coarse) return; // Only the mouse is driven here; a finger has the menu too.
    await show(page, '/behavior/town%3Aguard');
    const halt = row(page, 'Say: Halt!'), wait = row(page, /^Wait 40/);
    const below = await wait.boundingBox();
    await drag(page, halt, [below.x + 60, below.y + below.height - 2]);
    assert.deepStrictEqual(said((await written(page, 'town:guard')).routines.main.steps).slice(0, 2), ['wait', 'Halt!']);
    const alarm = await row(page, 'Say: Alarm!').boundingBox();
    await drag(page, row(page, /^Give/), [alarm.x + 60, alarm.y + alarm.height - 2]);
    const file = await written(page, 'town:guard');
    assert.deepStrictEqual(said(file.routines.alarm.steps), ['Alarm!', 'animus:give-item', 'repeat']);
    assert.strictEqual(file.routines.main.steps.length, 3);

    await show(page, '/behavior/town%3Atalk');
    const line = name => page.getByRole('group', {name, exact: true});
    const second = line('Nice weather.');
    await second.hover();
    const first = await line('Hello there.').boundingBox();
    const grip = page.locator('div', {has: second}).filter({has: page.getByTitle('Drag to move')}).last().getByTitle('Drag to move');
    await drag(page, grip, [first.x + 80, first.y + 3]);
    assert.deepStrictEqual(said((await written(page, 'town:talk')).routines.main.steps).slice(0, 2), ['Nice weather.', 'Hello there.']);
  },

  /** Steps that lie deep keep room for an expression. */
  async room({page, coarse}) {
    await openFolder(page, path.join(fixtures, 'nested_steps'));
    await show(page, '/behavior/shop%3Agate-guard');
    const outer = await row(page, /^If seen/).boundingBox(), inner = await row(page, /^Explosion/).boundingBox();
    if (coarse) assert(inner.x - outer.x <= 8, `a level stands ${inner.x - outer.x} px further in`);
    await row(page, /^Explosion/).click();
    const box = await field(page, 'X').boundingBox();
    assert(box.width >= 240, `an expression has ${box.width} px`);
  },
};

(async () => {
  const wanted = process.argv[2], folder = town();
  if (wanted && !checks[wanted]) throw new Error(`No check ${wanted}. There are ${Object.keys(checks).join(', ')}`);
  try {
    for (const [width, height, dark] of [[1440, 900, true], [390, 844, false]]) {
      for (const [name, check] of Object.entries(checks)) {
        if (wanted && name !== wanted) continue;
        const coarse = width < 500, where = `${name} at ${width} px`;
        const {browser, page, problems} = await open({hosted: true, width, height, dark, coarse, storage: {'animus.mode': 'advanced'}});
        try {
          if (name !== 'room') await openFolder(page, folder);
          await check({page, coarse});
          assert(await page.evaluate(() => document.documentElement.scrollWidth <= innerWidth), 'the page is wider than the window');
          assert.deepStrictEqual(problems, []);
          console.log(`text: ${where}`);
        } catch (error) {
          error.message = `${where}: ${error.message}`;
          throw error;
        } finally {
          await browser.close();
        }
      }
    }
  } finally {
    fs.rmSync(path.dirname(folder), {recursive: true});
  }
})().catch(error => {
  console.error(error);
  process.exitCode = 1;
});
