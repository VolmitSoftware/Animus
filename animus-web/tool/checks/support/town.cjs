// A town with a file of every kind, for the checks that go through all screens.
const fs = require('fs');
const path = require('path');

const root = path.resolve(__dirname, '../../..');

const read = file => JSON.parse(fs.readFileSync(file, 'utf8'));
const fixture = name => path.join(root, 'app/test/fixtures', name);

/** The files under [folder] by their place in a data folder. */
const under = folder => Object.fromEntries(fs.readdirSync(folder, {recursive: true})
  .filter(name => name.endsWith('.json') && path.dirname(name) !== '.')
  .map(name => [`Town/${name}`, read(path.join(folder, name))]));
const examples = ['dialogue', 'greeter', 'patrol', 'personal-guard', 'quest', 'shop', 'town-guard'];
const fixtures = ['groups_recordings', 'npc_preview', 'npc_browser', 'gui_editors', 'rig_editor'];
const town = {
  ...Object.assign({}, ...examples.map(name => under(path.join(root, '../examples/packs', name)))),
  'Town/quests/town/herbs.json': read(path.join(root, '../examples/quests/town/herbs.json')),
  ...Object.assign({}, ...fixtures.map(name => under(fixture(name)))),
  'Town/packs/economy/pack.json': read(fixture('typed_forms/packs/economy/pack.json')),
  // One with problems.
  'Town/packs/town/pack.json': {schemaVersion: 1, id: 'town', name: 'Town', version: '1.2.0', modules: {'animus:economy': {currency: 'coins'}}},
  'Town/server-behaviors.json': {schemaVersion: 1, behaviors: ['greeter:greeter', 'town:gone']},
};

/** Its files by their address below the workspace. */
const files = [
  '/npc/town%2Fbaker', '/npc/players%2Fhero', '/npc/armour%2Fdiamond-stand', '/group/watch', '/skin/dc33741fb113d5f1f3876ba48fb235adefc63628862c1e659f4061d8c7c18717',
  '/route/town-patrol', '/recording/market-loop', '/rig/town%3Agolem', '/animation/town%3Agolem%2Fwalk',
  '/behavior/harbor%3Aferryman', '/behavior/greeter%3Agreeter', '/quest/town%3Aherbs', '/server-behaviors/server-behaviors',
  '/shop/town%3Amarket', '/inventory/town%3Aboard', '/menu/town%3Ahub', '/hologram/town%3Awelcome', '/text-animation/town%3Asparkle', '/presets/presets', '/pack/economy', '/pack/town',
];

module.exports = {town, files};
