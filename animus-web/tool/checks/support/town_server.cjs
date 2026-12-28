// A server for the pages of the checks. It lives in the process of the check
// and is reached through the routes of the page, so nothing listens.
const crypto = require('crypto');

const {open} = require('../../page.cjs');
const {waitOnline} = require('./shell.cjs');

const base64url = data => Buffer.from(data).toString('base64url');
const sha256 = data => 'sha256:' + crypto.createHash('sha256').update(data).digest('hex');
const {publicKey, privateKey} = crypto.generateKeyPairSync('ed25519');
const serverKey = Buffer.from(publicKey.export({format: 'jwk'}).x, 'base64url');
const fingerprint = sha256(serverKey);
const token = 'anm_check.c2VjcmV0';
const folders = {npc: 'npcs', shop: 'shops', skin: 'skins', behavior: 'behaviors', hologram: 'gui/holograms'};
const expiresIn = days => new Date(Date.now() + days * 86400000).toISOString().replace(/\.\d+Z$/, 'Z');
const fault = (status, code, message) => ({status, json: {error: {code, message}}});

/**
 * A small Animus: a catalog, one change set at a time, an import and events.
 * A page reaches it at [at], through [relay], or both ways. Its pairing holds
 * for [folders] only, when there are some. [state] is how its link stands:
 * "new", "used" or "expired".
 */
class TownServer {
  constructor({at = 'https://play.test:9797', relay = null, folders = null, state = 'new', scopes = ['read', 'validate', 'preview', 'apply:npcs', 'apply:gui', 'apply:commands', 'import']} = {}) {
    Object.assign(this, {at, relay, folders, state, scopes, ended: false, files: new Map(), results: new Map(), receipts: new Map(), sockets: new Set(), links: new Set(), sent: [], down: false, uploads: {}, imported: 'none', held: new Map()});
  }

  link({expiresAt = expiresIn(1)} = {}) {
    return 'ANM1.' + base64url(JSON.stringify({
      v: 1, ...(this.at ? {directUrl: this.at} : {}), ...(this.relay ? {relayUrl: this.relay} : {}), fingerprint, serverKey: base64url(serverKey), tokenId: 'tok_0001AbCd',
      secret: 'ZGVmZ2hpamtsbW5vcHFyc3R1dnd4eXp7fH1-f4CBgoM', scopes: this.scopes, ...(this.folders ? {folders: this.folders} : {}), expiresAt, label: 'Harbor SMP',
    }));
  }

  put(kind, id, source) {
    const key = `${kind}:${id}`, revision = (this.files.get(key)?.revision || 0) + 1, stored = kind === 'pack' ? source : {...source, revision}; // A pack file holds no revision.
    this.files.set(key, {kind, id, path: `${folders[kind]}/${id}.json`, revision, hash: sha256(JSON.stringify(stored)), source: stored});
    return key;
  }

  /** Someone on the server changes a file. */
  edit(key, change) {
    const {kind, id, source} = this.files.get(key);
    this.put(kind, id, {...source, ...change});
    this.tell({type: 'catalog', documents: [this.entry(key)]});
  }

  entry(key) {
    const {kind, id, path: place, revision, hash, source} = this.files.get(key);
    return {kind, id, path: place, revision, hash, summary: {name: source.name, type: source.type, world: source.position?.world, spawned: source.spawned, folder: source.group}};
  }

  tell(event) {
    for (const socket of this.sockets) socket.send(JSON.stringify(event));
  }

  /** What a stream says first. */
  get opening() {
    return {type: 'open', tokenId: 'tok_0001AbCd', scopes: this.scopes, expiresAt: expiresIn(7)};
  }

  /** The pairing is revoked on the server. */
  async revoke() {
    this.ended = true;
    this.tell({type: 'closing', reason: 'token-revoked'});
    for (const socket of this.sockets) await socket.close({code: 4401, reason: 'token-revoked'});
    this.sockets.clear();
  }

  /** Keeps the answers for [place] back until the returned function is called. */
  hold(place) {
    let release;
    this.held.set(place, new Promise(done => { release = () => { this.held.delete(place); done(); }; }));
    return release;
  }

  /** The routes of the sockets. Pages that load after it use them. */
  async listen(context) {
    if (this.relay) await context.routeWebSocket(`${this.relay}/app`, socket => this.relayed(socket));
    if (this.at) await context.routeWebSocket(this.at.replace(/^http/, 'ws') + '/animus/v1/events', socket => {
      if (this.down) return socket.close({code: 1011});
      this.sockets.add(socket);
      socket.onMessage(() => socket.send(JSON.stringify(this.opening)));
      socket.onClose(() => this.sockets.delete(socket));
    });
  }

  /** The browser's end of the relay: one socket for the requests and the events. */
  relayed(socket) {
    const send = frame => socket.send(JSON.stringify(frame));
    const streams = new Map();
    const link = online => send({type: 'status', online});
    this.links.add(link);
    socket.onClose(() => { this.links.delete(link); streams.forEach(stream => this.sockets.delete(stream)); });
    socket.onMessage(async text => {
      const {type, id, method, path: place, headers = {}, body} = JSON.parse(text);
      if (type === 'subscribe') return send({type: 'subscribed', fingerprint, online: !this.down});
      if (type === 'close') return this.sockets.delete(streams.get(id));
      if (place === '/v1/events') {
        streams.set(id, {send: event => send({type: 'event', id, event: JSON.parse(event)}), close: () => send({type: 'close', id})});
        this.sockets.add(streams.get(id));
        send({type: 'response', id, status: 200, body: {}});
        return streams.get(id).send(JSON.stringify(this.opening));
      }
      const lower = Object.fromEntries(Object.entries(headers).map(([name, value]) => [name.toLowerCase(), value]));
      const {status = 200, json, headers: more = {}} = await this.handle(method, place, lower, body);
      send({type: 'response', id, status, headers: more, body: json});
    });
  }

  async leave() {
    this.down = true;
    for (const socket of this.sockets) await socket.close({code: 1001});
    this.sockets.clear();
    for (const link of this.links) link(false);
  }

  comeBack() {
    this.down = false;
    for (const link of this.links) link(true);
  }

  answer(url, request) {
    // A server that is away takes no connection.
    if (url.origin !== this.at || this.down) return null;
    const upload = url.pathname.endsWith('/v1/imports');
    return this.handle(request.method(), url.pathname.replace(/^\/animus/, '') + url.search, request.headers(), upload ? null : request.postDataJSON());
  }

  async handle(method, address, headers, body) {
    if (this.down) return fault(503, 'unavailable', 'away');
    const [path, query = ''] = address.split('?'), place = decodeURIComponent(path);
    this.sent.push(`${method} ${place}`);
    await this.held.get(place);
    if (place === '/v1/hello') {
      const challenge = headers['x-animus-challenge'];
      return {
        json: {protocol: 1, fingerprint, animus: '1.0.0', platform: 'paper', minecraft: '26.3'},
        headers: {
          'access-control-expose-headers': 'x-animus-server-key, x-animus-proof',
          'x-animus-server-key': base64url(serverKey),
          'x-animus-proof': base64url(crypto.sign(null, Buffer.from('animus-editor-proof/1 ' + challenge), privateKey)),
        },
      };
    }
    if (place === '/v1/pair') {
      if (this.state === 'used') return fault(409, 'pairing-used', 'used');
      if (this.state === 'expired') return fault(410, 'pairing-expired', 'expired');
      return {json: {token, tokenId: 'tok_0001AbCd', scopes: this.scopes, ...(this.folders ? {folders: this.folders} : {}), expiresAt: expiresIn(7), lifetimeSeconds: 604800, fingerprint, counter: 0}};
    }
    if (headers.authorization !== `Bearer ${token}`) return fault(401, 'unauthorized', 'no');
    if (place === '/v1/token' && method === 'DELETE') return this.ended = true, {status: 204};
    if (this.ended) return fault(401, 'token-revoked', 'revoked');
    if (place === '/v1/capabilities') return {json: {features: {citizens: {available: true}, skinSigning: {available: false, reason: 'no MineSkin key'}}}};
    if (place === '/v1/catalog') return {json: {documents: [...this.files.keys()].map(key => this.entry(key)), next: null}};
    if (place === '/v1/documents/read') {
      const refs = body.refs.map(ref => `${ref.kind}:${ref.id}`);
      return {json: {documents: refs.filter(key => this.files.has(key)).map(key => ({...this.entry(key), source: this.files.get(key).source})), errors: [], remaining: []}};
    }
    if (place === '/v1/admin/position') return {json: {online: false}};
    if (place === '/v1/validate') {
      return {json: {valid: true, documents: body.documents.map(({kind, id}) => ({kind, id, diagnostics: []}))}};
    }
    if (place === '/v1/changes' && method === 'POST') return this.apply(body);
    if (/^\/v1\/changes\/[^/]+$/.test(place)) {
      const result = this.results.get(place.split('/').pop());
      return {json: {idempotencyKey: place.split('/').pop(), status: result?.status || 'unknown', ...(result ? {result} : {})}};
    }
    if (/^\/v1\/changes\/[^/]+\/undo$/.test(place)) {
      const documents = [];
      for (const [key, before] of this.receipts.get(place.split('/')[3])) {
        const [kind, id] = key.split(/:(.*)/);
        before ? this.put(kind, id, before.source) : this.files.delete(key);
        documents.push({kind, id, revision: this.files.get(key)?.revision || 0, hash: this.files.get(key)?.hash || null});
      }
      return {json: {status: 'applied', changeId: 'chg_undo0001', idempotencyKey: body.idempotencyKey, documents}};
    }
    if (place.startsWith('/v1/imports')) {
      const step = place.split('/').pop(), file = new URLSearchParams(query).get('file');
      if (file) this.uploads[file] = `imports/${file}`;
      this.imported = {stage: 'staged', apply: 'applied', rollback: 'rolled-back'}[step] || this.imported;
      return {json: this.review()};
    }
    return fault(404, 'not-found', 'no');
  }

  review() {
    const state = this.imported, staged = state !== 'none';
    return {
      state, uploads: this.uploads, commandNamespaces: [], transactions: [], lines: staged ? ['Citizens save imports/saves.yml: 2 NPCs, 2 valid, 1 unique skins'] : [],
      ...(staged ? {citizens: {importId: 'c'.repeat(64), source: 'imports/saves.yml', mode: 'reject', report: 'report.json'}, reports: {citizens: {importId: 'c'.repeat(64), records: 2, valid: 2, skins: 1, issues: []}}} : {}),
      ...(state === 'applied' ? {npcs: 2, preserved: {}} : {}),
    };
  }

  apply({idempotencyKey, documents}) {
    if (this.results.has(idempotencyKey)) return {json: this.results.get(idempotencyKey)};
    const conflicts = documents.filter(each => (this.files.get(`${each.kind}:${each.id}`)?.hash ?? null) !== (each.baseHash ?? null));
    if (conflicts.length) {
      return {status: 409, json: {status: 'conflict', idempotencyKey, conflicts: conflicts.map(each => ({...each, current: this.files.get(`${each.kind}:${each.id}`) || null}))}};
    }
    const changeId = `chg_${String(this.results.size + 1).padStart(8, '0')}`;
    this.receipts.set(changeId, documents.map(each => [`${each.kind}:${each.id}`, this.files.get(`${each.kind}:${each.id}`)]));
    const written = documents.map(({kind, id, source, delete: gone}) => {
      const key = `${kind}:${id}`;
      if (gone) return this.files.delete(key), {kind, id, revision: 0, hash: null};
      this.put(kind, id, source);
      return {kind, id, revision: this.files.get(key).revision, hash: this.files.get(key).hash};
    });
    const result = {status: 'applied', changeId, idempotencyKey, documents: written};
    this.results.set(idempotencyKey, result);
    return {json: result};
  }
}

/** A sound NPC of the folder town. */
const npc = (id, name, x = 0.5) => ({
  schemaVersion: 2, uuid: `00000000-0000-4000-8000-${Buffer.from(id.padEnd(6, '0').slice(0, 6)).toString('hex')}`, id, group: 'town', name,
  type: 'minecraft:player', spawned: true, position: {world: 'world', x, y: 64, z: 0.5, yaw: 0, pitch: 0},
});

/** A page paired with [server] through its link. */
async function openPaired(server, options = {}) {
  const run = await open({hosted: true, api: (url, request) => server.answer(url, request), ...options});
  await server.listen(run.context);
  // The route of a socket holds for pages that load after it.
  await run.page.reload();
  await run.page.goto(`https://editor.test/#/pair/${server.link()}`);
  await run.page.getByRole('button', {name: 'Pair', exact: true}).click();
  await waitOnline(run.page);
  return run;
}

module.exports = {TownServer, npc, openPaired};
