// Every state of a pairing, from the pasted link to a forgotten server:
//   node tool/checks/pairing.cjs       each width once, in one theme
//   node tool/checks/pairing.cjs all   each width light and dark
//   SHOTS_DIR=folder  keeps a picture of every state
const assert = require('assert');
const path = require('path');

const {open} = require('../page.cjs');
const {waitOnline} = require('./support/shell.cjs');
const {TownServer, npc} = require('./support/town_server.cjs');

const RELAY = 'wss://relay.test';
const button = (page, name) => page.getByRole('button', {name, exact: true});
const word = (page, text) => page.getByText(text, {exact: true}).first();
const show = (page, address) => page.evaluate(hash => { location.hash = hash; }, address);
const workspace = page => page.evaluate(() => /^#\/workspace\/[^/?]+/.exec(location.hash)?.[0]);

async function pairing({width, dark}) {
  const name = `${width} px, ${dark ? 'dark' : 'light'}`, phone = width < 760;

  /** A page with [server] behind it, at [at]. */
  const visit = async (server, at) => {
    server.put('npc', 'town/guard', npc('guard', 'Guard'));
    const run = await open({hosted: true, width, height: phone ? 844 : 900, dark, coarse: phone, api: (url, request) => server.answer(url, request)});
    await server.listen(run.context);
    // The route of a socket holds for pages that load after it.
    await run.page.reload();
    await run.page.goto(`https://editor.test/#${at}`);
    return run;
  };

  const kept = async (page, state) => {
    const over = await page.evaluate(() => document.documentElement.scrollWidth - innerWidth);
    assert(over <= 0, `${name}, ${state}: ${over} px wider than the window`);
    if (process.env.SHOTS_DIR) await page.screenshot({path: path.join(process.env.SHOTS_DIR, `${width}-${dark ? 'dark' : 'light'}-${state}.png`), animations: 'disabled'});
  };

  const pair = async page => {
    await button(page, 'Pair').click();
    await waitOnline(page);
  };

  /** The Overview, with its Details open. */
  const facts = async page => {
    await show(page, await workspace(page));
    await page.getByRole('heading', {name: 'Server', exact: true}).waitFor();
    if (await button(page, 'Details').getAttribute('aria-expanded') === 'false') await button(page, 'Details').click();
    await word(page, 'Fingerprint').waitFor();
  };

  // A link by hand, then both ways and a limit to folders.
  const both = new TownServer({relay: RELAY, folders: ['town', 'market/north'], scopes: ['read', 'validate', 'preview', 'apply:npcs']});
  let {browser, page} = await visit(both, '/pair');
  try {
    const field = page.getByRole('textbox', {name: 'Pairing link', exact: true});
    await word(page, '/animus editor pair').waitFor();
    await kept(page, '01-no-link');
    await field.fill('https://play.test:9797');
    await word(page, 'This is not a pairing link.').waitFor();
    await kept(page, '02-not-a-link');
    await field.fill(`https://editor.test/#/pair/${both.link()}`);
    await page.getByRole('heading', {name: 'Pair Harbor SMP'}).waitFor();
    await word(page, 'town, market/north').waitFor();
    await kept(page, '03-limited-to-folders');
    await button(page, 'Details').click();
    await word(page, 'Browser name').waitFor();
    await kept(page, '04-details');
    both.down = true;
    await button(page, 'Pair').click();
    await page.getByText(/^The server (did not answer|is not connected to the relay)\.$/).waitFor({timeout: 15000});
    await kept(page, '05-no-answer');
    both.down = false;
    await pair(page);
    assert(!both.link().includes(await page.evaluate(() => location.hash)), `${name}: the code stands in the address`);
    await facts(page);
    await word(page, 'town, market/north').waitFor();
    await kept(page, '06-online');

    // Away, tried again, and back.
    await both.leave();
    await page.getByRole('main').getByText('Not reachable', {exact: true}).waitFor();
    await button(page, 'Try now').first().waitFor();
    const strip = word(page, 'Harbor SMP is not reachable.');
    await strip.waitFor({timeout: 15000});
    assert(await strip.evaluate(node => node.scrollWidth <= node.clientWidth), `${name}: the strip is cut`);
    await kept(page, '07-not-reachable');
    both.comeBack();
    await waitOnline(page, 40000);

    // Forgotten, taken back, and forgotten for good.
    const forget = async () => {
      await page.getByRole('button', {name: /, workspaces$/}).click();
      await page.getByRole('menuitem', {name: 'Forget server', exact: true}).click();
      await word(page, 'Forgot Harbor SMP').waitFor();
    };
    const ended = () => both.sent.filter(each => each === 'DELETE /v1/token').length;
    await forget();
    await page.getByRole('heading', {name: 'Pair a server'}).or(page.getByRole('heading', {name: 'In this browser'})).first().waitFor();
    await kept(page, '08-forgotten');
    await button(page, 'Undo').click();
    await waitOnline(page, 40000);
    assert.strictEqual(ended(), 0, `${name}: the pairing ended although it was taken back`);
    await forget();
    await button(page, 'Dismiss alert').click();
    for (let left = 50; left > 0 && ended() === 0; left--) await page.waitForTimeout(100);
    assert.strictEqual(ended(), 1, `${name}: the server still has the pairing`);
    await kept(page, '09-after-forgetting');
  } finally {
    await browser.close();
  }

  // Links that lead nowhere.
  for (const [state, title] of [['used', 'This link was already used.'], ['expired', 'This link expired.']]) {
    const server = new TownServer({state});
    ({browser, page} = await visit(server, `/pair/${server.link()}`));
    try {
      await button(page, 'Pair').click();
      await word(page, title).waitFor();
      await page.getByText(/^\/animus editor pair scopes=/).waitFor();
      await kept(page, `10-${state}`);
    } finally {
      await browser.close();
    }
  }

  // One way each, and a pairing that ends on the server.
  for (const [way, server] of [['relay', new TownServer({at: null, relay: RELAY})], ['direct', new TownServer()]]) {
    ({browser, page} = await visit(server, `/pair/${server.link()}`));
    try {
      await button(page, 'Pair').waitFor();
      await kept(page, `11-${way}-only-link`);
      await pair(page);
      await facts(page);
      await kept(page, `12-${way}-only`);
      await server.revoke();
      await word(page, 'Pairing ended').waitFor();
      await kept(page, `13-${way}-pairing-ended`);
      await page.getByRole('main').getByRole('button', {name: 'Pair again', exact: true}).first().click();
      await page.getByRole('heading', {name: 'Pair Harbor SMP'}).waitFor();
      await page.getByText(/^\/animus editor pair scopes=/).waitFor();
      await kept(page, `14-${way}-pair-again`);
    } finally {
      await browser.close();
    }
  }
  console.log(`pairing: ${name}`);
}

(async () => {
  const sizes = [{width: 1600, dark: true}, {width: 768, dark: false}, {width: 390, dark: true}];
  for (const size of sizes) {
    await pairing(size);
    if (process.argv[2] === 'all') await pairing({...size, dark: !size.dark});
  }
})().catch(error => {
  console.error(error);
  process.exitCode = 1;
});
