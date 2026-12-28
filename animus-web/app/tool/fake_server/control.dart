import 'dart:convert';
import 'dart:io';

import 'package:animus_editor/model/document_kind.dart';
import 'package:animus_editor/services/server/error_copy.dart';

import 'direct.dart';
import 'documents.dart';
import 'messages.dart';
import 'protocol.dart';
import 'server.dart';
import 'tokens.dart';

/// Test controls under `http://127.0.0.1:<port>/__fake/`: no auth, loopback
/// callers only, CORS-allowed for the configured origins.
///
/// - `POST pair?paths=both|direct|relay`: a fresh code. `days=N` sets the life
///   of its token, `scopes=` and `folders=` limit it; `scopes=import` adds the
///   import.
/// - `POST edit`, `delete`, `touch`: changes, deletes or rewrites documents on
///   the server side.
/// - `POST drop {"path":"direct|relay|all","seconds":N}`: cuts a connection.
/// - `POST offline {"seconds":N}`: a restart.
/// - `POST restore`, `reset`: end a cut or a restart; `reset` also loads the
///   data again and forgets every token.
/// - `POST revoke`, `expire {"tokenId":"<id>|all"}`: end tokens; `expire` with
///   `"inDays":N` moves the end.
/// - `POST name`: another server name.
/// - `POST fail?code=&times=N[&route=][&scope=]`: answers the next N requests
///   with an error.
/// - `POST drop-answer`: writes the next change set and loses the answer.
/// - `POST relay-error?code=`, `limit`: close the relay connections, or every
///   event stream.
/// - `POST slow?ms=N`: holds every request.
/// - `POST player?online=false`: the previewing player is offline.
/// - `POST plugins?running=`: integration plugins that count as running.
/// - `POST skin-sign?fail=true`: skin signing fails.
/// - `POST live {"npc","world","x","y","z"}`: where a spawned NPC stands now.
/// - `POST admin-position {"world","x","y","z","yaw"}`: where the pairing
///   player stands.
/// - `GET state`, `GET document?kind=&id=`: what the server holds.
class ControlPath {
  ControlPath(this.server);

  final FakeServer server;

  Future<void> serve(HttpRequest request) async {
    final InternetAddress? peer = request.connectionInfo?.remoteAddress;
    final String? origin = request.headers.value('origin');
    if (peer == null || !peer.isLoopback) {
      await request.drain<void>();
      return _reply(request, const FakeResponse(403, body: <String, Object?>{'error': 'loopback only'}), origin);
    }
    if (origin != null && !server.settings.allowedOrigins.contains(origin)) {
      await request.drain<void>();
      return _reply(request, FakeResponse(403, body: <String, Object?>{'error': 'origin $origin is not allowed'}), null);
    }
    FakeResponse result;
    try {
      final Object? body = await _body(request);
      result = _route(request.method, request.uri, body);
    } on ApiError catch (refused) {
      result = FakeResponse(refused.status, body: <String, Object?>{'error': refused.message});
    } on FormatException catch (failure) {
      result = FakeResponse(400, body: <String, Object?>{'error': 'invalid JSON body: ${failure.message}'});
    }
    return _reply(request, result, origin);
  }

  Future<Object?> _body(HttpRequest request) async {
    final String text = await utf8.decoder.bind(request).join();
    return text.trim().isEmpty ? null : jsonDecode(text);
  }

  Future<void> _reply(HttpRequest request, FakeResponse result, String? origin) {
    final Map<String, String> headers = origin == null
        ? const <String, String>{}
        : <String, String>{
            'Access-Control-Allow-Origin': origin,
            'Access-Control-Allow-Methods': 'GET, POST, OPTIONS',
            'Access-Control-Allow-Headers': 'Content-Type',
            'Access-Control-Allow-Private-Network': 'true',
            'Vary': 'Origin',
          };
    return writeResponse(request.response, result.withHeaders(headers));
  }

  static Map<String, Object?> _object(Object? body) {
    if (body is! Map<String, Object?>) throw invalid('Send a JSON object body.');
    return body;
  }

  static DocumentKind _kind(Map<String, Object?> body) {
    final String name = body['kind'] is String ? body['kind']! as String : '';
    return DocumentKind.parse(name) ?? (throw invalid('kind: unknown kind $name'));
  }

  /// What a server-side change reports as its source: `server` unless the
  /// body says `"origin": "file"`.
  static String _origin(Map<String, Object?> body) {
    final Object origin = body['origin'] ?? 'server';
    if (origin != 'server' && origin != 'file') throw invalid('origin: server or file');
    return origin as String;
  }

  static Duration _seconds(Map<String, Object?> body) {
    final Object? seconds = body['seconds'];
    if (seconds is! num || seconds < 0) throw invalid('seconds: expected a non-negative number');
    return Duration(milliseconds: (seconds * 1000).round());
  }

  FakeResponse _route(String method, Uri uri, Object? body) {
    final String route = uri.path.substring('/__fake'.length);
    if (method == 'OPTIONS') return const FakeResponse(204);
    switch ('$method $route') {
      case 'POST /pair':
        final String paths = uri.queryParameters['paths'] ?? 'both';
        final PairPaths chosen = switch (paths) {
          'both' => PairPaths.both,
          'direct' => PairPaths.direct,
          'relay' => PairPaths.relay,
          _ => throw invalid('paths: both, direct or relay'),
        };
        final List<String> named = <String>[
          for (final String scope in (uri.queryParameters['scopes'] ?? '').split(','))
            if (scope.isNotEmpty) scope,
        ];
        for (final String scope in named) {
          if (!allScopes.contains(scope)) throw invalid('scopes: comma separated scopes from editor-v1.schema.json');
        }
        final num? days = uri.queryParameters['days'] == null ? null : num.tryParse(uri.queryParameters['days']!);
        if (uri.queryParameters['days'] != null && (days == null || days <= 0)) throw invalid('days: a positive token lifetime in days');
        final List<String> folders = <String>[
          for (final String folder in (uri.queryParameters['folders'] ?? '').split(','))
            if (folder.isNotEmpty) folder,
        ];
        if (!folders.every(npcFolderPattern.hasMatch)) throw invalid('folders: comma separated NPC folders below npcs/, such as town or town/market');
        return FakeResponse(200, body: server.pair(chosen, grantedScopes(named), days, folders));
      case 'POST /edit':
        final Map<String, Object?> edit = _object(body);
        fields(edit, r'$', <String>{'kind', 'id', 'source', 'origin'});
        final DocumentKind kind = _kind(edit);
        final String id = stringField(edit, 'id', documentIdPattern, r'$.id');
        final Object? source = edit['source'];
        if (source is! Map<String, Object?>) throw invalid('source: expected an object');
        return FakeResponse(200, body: server.api.serverEdit(kind, id, source, _origin(edit)));
      case 'POST /delete':
        final Map<String, Object?> delete = _object(body);
        fields(delete, r'$', <String>{'kind', 'id', 'origin'});
        final DocumentKind kind = _kind(delete);
        final String id = stringField(delete, 'id', documentIdPattern, r'$.id');
        if (!server.api.serverDelete(kind, id, _origin(delete))) return const FakeResponse(404, body: <String, Object?>{'error': 'no such document'});
        return FakeResponse(200, body: <String, Object?>{'deleted': <String, Object?>{'kind': kind.wireName, 'id': id}});
      case 'POST /touch':
        final Map<String, Object?> touch = body == null ? const <String, Object?>{} : _object(body);
        fields(touch, r'$', <String>{'kind', 'count', 'origin'});
        final Object? count = touch['count'];
        if (count != null && (count is! int || count < 1)) throw invalid('count: a positive whole number of documents');
        final DocumentKind? kind = touch.containsKey('kind') ? _kind(touch) : null;
        return FakeResponse(200, body: <String, Object?>{'touched': server.api.touch(kind, count as int?, _origin(touch))});
      case 'POST /drop':
        final Map<String, Object?> drop = _object(body);
        final Object? path = drop['path'];
        if (path != 'direct' && path != 'relay' && path != 'all') throw invalid('path: direct, relay or all');
        final Duration duration = _seconds(drop);
        server.drop(path! as String, duration);
        return FakeResponse(200, body: <String, Object?>{'dropped': path, 'until': instant(now().add(duration))});
      case 'POST /offline':
        final Duration duration = _seconds(_object(body));
        server.goOffline(duration);
        return FakeResponse(200, body: <String, Object?>{'offline': true, 'until': instant(now().add(duration))});
      case 'POST /revoke':
        final Map<String, Object?> revoke = _object(body);
        final Object? tokenId = revoke['tokenId'];
        if (tokenId is! String) throw invalid('tokenId: a token id or all');
        return FakeResponse(200, body: <String, Object?>{'revoked': server.api.revoke(tokenId)});
      case 'POST /expire':
        final Map<String, Object?> expire = body == null ? const <String, Object?>{} : _object(body);
        final Object tokenId = expire['tokenId'] ?? 'all';
        if (tokenId is! String) throw invalid('tokenId: a token id or all');
        final Object? days = expire['inDays'];
        if (days != null && (days is! num || days < 0)) throw invalid('inDays: a non-negative number of days');
        final DateTime at = days == null ? now() : now().add(Duration(minutes: ((days as num) * 1440).round()));
        final List<String> moved = server.api.tokens.expireAt(tokenId, at);
        // Expired now: close their streams at once rather than at the next tick.
        if (days == null) server.api.housekeeping();
        return FakeResponse(200, body: <String, Object?>{'expired': moved, 'expiresAt': instant(at)});
      case 'POST /fail':
        final String code = uri.queryParameters['code'] ?? '';
        final int times = int.tryParse(uri.queryParameters['times'] ?? '1') ?? -1;
        if (times < 1) throw invalid('times: a positive whole number');
        final String? retry = uri.queryParameters['retryAfterMillis'];
        final int? retryAfterMillis = retry == null ? null : int.tryParse(retry);
        if (retry != null && (retryAfterMillis == null || retryAfterMillis < 0)) throw invalid('retryAfterMillis: a non-negative whole number of milliseconds');
        try {
          server.api.failNext(code, times,
              route: uri.queryParameters['route'], message: uri.queryParameters['message'], retryAfterMillis: retryAfterMillis, scope: uri.queryParameters['scope']);
        } on Object {
          throw invalid('code: an error-code from editor-v1.schema.json; only rate-limited and busy take retryAfterMillis, only scope-missing takes scope');
        }
        return FakeResponse(200, body: <String, Object?>{
          'code': code,
          'times': times,
          'route': ?uri.queryParameters['route'],
          'retryAfterMillis': ?retryAfterMillis,
          'scope': ?uri.queryParameters['scope'],
        });
      case 'POST /name':
        final Map<String, Object?> rename = _object(body);
        fields(rename, r'$', <String>{'name'});
        final Object? name = rename['name'];
        if (name is! String || name.trim().isEmpty || name.length > 128) throw invalid('name: 1 to 128 characters, as a MOTD');
        server.api.renamed = name;
        return FakeResponse(200, body: <String, Object?>{'name': name});
      case 'POST /slow':
        final int? millis = int.tryParse(uri.queryParameters['ms'] ?? '');
        if (millis == null || millis < 0 || millis > 60000) throw invalid('ms: 0 to 60000 milliseconds each request waits before it runs');
        server.api.slowMillis = millis;
        return FakeResponse(200, body: <String, Object?>{'slowMillis': millis});
      case 'POST /drop-answer':
        server.api.dropNextApply = true;
        return const FakeResponse(200, body: <String, Object?>{'dropNextApply': true});
      case 'POST /relay-error':
        final String code = uri.queryParameters['code'] ?? '';
        // The editor's copy table holds every relay-error code (its test checks the schema).
        if (!relayErrorCopy.containsKey(code)) throw invalid('code: a relay-error code from editor-v1.schema.json');
        return FakeResponse(200, body: <String, Object?>{'code': code, 'closed': server.relay.failAll(code)});
      case 'POST /limit':
        server.api.events.closeAll('limit');
        return const FakeResponse(200, body: <String, Object?>{'closed': 'limit'});
      case 'POST /player':
        final String? online = uri.queryParameters['online'];
        if (online != 'true' && online != 'false') throw invalid('online: true or false');
        server.api.playerOnline = online == 'true';
        return FakeResponse(200, body: <String, Object?>{'online': server.api.playerOnline});
      case 'POST /plugins':
        final String running = uri.queryParameters['running'] ?? '';
        final Set<String> plugins = <String>{for (final String plugin in running.split(',')) if (plugin.isNotEmpty) plugin};
        const Set<String> known = <String>{'modelengine', 'mythicmobs', 'libsdisguises'};
        if (!known.containsAll(plugins)) throw invalid('running: a comma separated list of ${known.join(', ')}');
        server.api.runningPlugins = plugins;
        return FakeResponse(200, body: <String, Object?>{'running': plugins.toList()..sort()});
      case 'POST /live':
        final Map<String, Object?> live = _object(body);
        final Object? npc = live['npc'], world = live['world'], x = live['x'], y = live['y'], z = live['z'];
        if (npc is! String) throw invalid('npc: an NPC id');
        if (x == null) {
          server.api.live.remove(npc);
        } else {
          if (world is! String || x is! num || y is! num || z is! num) throw invalid('world, x, y and z: where the NPC stands, or leave x out to clear it');
          server.api.live[npc] = (world: world, x: x.toDouble(), y: y.toDouble(), z: z.toDouble());
        }
        return FakeResponse(200, body: <String, Object?>{'npc': npc, 'live': x != null});
      case 'POST /admin-position':
        final Map<String, Object?> spot = _object(body);
        fields(spot, r'$', <String>{'online', 'world', 'x', 'y', 'z', 'yaw', 'pitch'});
        if (spot['online'] == false || !spot.containsKey('world')) {
          server.api.adminPosition = null;
          return const FakeResponse(200, body: <String, Object?>{'online': false});
        }
        final Object? world = spot['world'], x = spot['x'], y = spot['y'], z = spot['z'];
        final Object yaw = spot['yaw'] ?? 0, pitch = spot['pitch'] ?? 0;
        if (world is! String || world.isEmpty || x is! num || y is! num || z is! num || yaw is! num || pitch is! num) {
          throw invalid('world, x, y, z and optional yaw and pitch: where the paired player stands; {} or {"online": false} takes them offline');
        }
        server.api.adminPosition = (world: world, x: x.toDouble(), y: y.toDouble(), z: z.toDouble(), yaw: yaw.toDouble(), pitch: pitch.toDouble());
        return const FakeResponse(200, body: <String, Object?>{'online': true});
      case 'POST /skin-sign':
        final String? fail = uri.queryParameters['fail'];
        if (fail != 'true' && fail != 'false') throw invalid('fail: true or false');
        server.api.skinJobs.failing = fail == 'true';
        return FakeResponse(200, body: <String, Object?>{'failing': server.api.skinJobs.failing});
      case 'POST /restore':
        server.restore();
        return const FakeResponse(200, body: <String, Object?>{'restored': true});
      case 'POST /reset':
        server.reset();
        return const FakeResponse(200, body: <String, Object?>{'reset': true});
      case 'GET /state':
        return FakeResponse(200, body: server.state());
      case 'GET /document':
        final DocumentKind kind = DocumentKind.parse(uri.queryParameters['kind'] ?? '') ?? (throw invalid('kind: unknown kind'));
        final StoredDocument? stored = server.api.documents.find(kind, uri.queryParameters['id'] ?? '');
        if (stored == null) return const FakeResponse(404, body: <String, Object?>{'error': 'no such document'});
        return FakeResponse(200, body: <String, Object?>{...stored.version, 'source': jsonDecode(stored.content)});
      default:
        return FakeResponse(404, body: <String, Object?>{'error': 'no control $method /__fake$route'});
    }
  }
}
