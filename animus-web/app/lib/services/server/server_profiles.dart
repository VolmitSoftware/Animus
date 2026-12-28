import 'dart:async';
import 'dart:convert';

import 'pairing.dart';

/// String storage: localStorage and sessionStorage in the browser, a map in
/// tests.
abstract class KeyValueStore {
  String? read(String key);

  /// Stores [value]. False when the browser refused it, so it lasts only as
  /// long as this page.
  bool write(String key, String value);

  void remove(String key);

  /// Keys another tab changed (null: everything may have changed).
  Stream<String?> get changes;
}

class MemoryKeyValueStore implements KeyValueStore {
  MemoryKeyValueStore({this.refuseWrites = false});

  final Map<String, String> values = <String, String>{};

  /// Acts like a private window that refuses storage.
  final bool refuseWrites;
  final StreamController<String?> _changes = StreamController<String?>.broadcast(sync: true);

  @override
  String? read(String key) => values[key];

  @override
  bool write(String key, String value) {
    values[key] = value;
    return !refuseWrites;
  }

  @override
  void remove(String key) => values.remove(key);

  @override
  Stream<String?> get changes => _changes.stream;

  /// What another tab sharing this storage does: write [key] and say so.
  void writeFromOtherTab(String key, String? value) {
    if (value == null) {
      values.remove(key);
    } else {
      values[key] = value;
    }
    _changes.add(key);
  }
}

/// A token from `POST /v1/pair`.
class ServerToken {
  const ServerToken({required this.token, required this.tokenId, required this.scopes, required this.expiresAt, this.folders, this.lifetime, this.admin});

  final String token;
  final String tokenId;
  final List<String> scopes;

  /// The NPC folders the token reaches; null for every folder.
  final List<String>? folders;

  /// When the pairing ends unless used; each use moves it.
  final DateTime expiresAt;

  /// How long the pairing lasts after its last use.
  final Duration? lifetime;

  /// The UUID of the player who issued the pairing; null for the console.
  final String? admin;

  bool has(String scope) => scopes.contains(scope);

  ServerToken copyWith({DateTime? expiresAt, List<String>? scopes}) =>
      ServerToken(token: token, tokenId: tokenId, scopes: scopes ?? this.scopes, expiresAt: expiresAt ?? this.expiresAt, folders: folders, lifetime: lifetime, admin: admin);

  Map<String, Object?> toJson() => <String, Object?>{
        'token': token,
        'tokenId': tokenId,
        'scopes': scopes,
        'folders': ?folders,
        'expiresAt': expiresAt.toUtc().toIso8601String(),
        'lifetimeSeconds': ?lifetime?.inSeconds,
        'admin': ?admin,
      };

  static ServerToken? fromJson(Object? json) {
    if (json is! Map<String, Object?> || json['token'] is! String || json['tokenId'] is! String) return null;
    final DateTime? expires = DateTime.tryParse('${json['expiresAt']}');
    if (expires == null) return null;
    final Object? lifetime = json['lifetimeSeconds'];
    return ServerToken(
      token: json['token']! as String,
      tokenId: json['tokenId']! as String,
      scopes: _names(json['scopes']) ?? const <String>[],
      folders: _names(json['folders']),
      expiresAt: expires.toUtc(),
      lifetime: lifetime is num ? Duration(seconds: lifetime.toInt()) : null,
      admin: json['admin'] is String ? json['admin']! as String : null,
    );
  }
}

List<String>? _names(Object? json) => json is List<Object?> ? <String>[for (final Object? name in json) if (name is String) name] : null;

/// A paired server: where to reach it and the pinned key. The token is kept
/// apart, past this tab only when [remember] is set. What the pairing allowed
/// stays here, so that the next one can ask for the same.
class ServerProfile {
  const ServerProfile({
    required this.fingerprint,
    required this.serverKey,
    required this.name,
    this.directUrl,
    this.relayUrl,
    this.label,
    this.client,
    this.remember = false,
    this.scopes = const <String>[],
    this.folders,
  });

  final String fingerprint;
  final String serverKey;
  final String name;
  final String? directUrl;
  final String? relayUrl;

  /// The name of the link the pairing was made with (`label=`).
  final String? label;

  /// How this browser is listed on the server.
  final String? client;
  final bool remember;
  final List<String> scopes;

  /// The NPC folders the pairing is limited to; null for every folder.
  final List<String>? folders;

  String get id => serverIdOf(fingerprint);

  ServerProfile copyWith({String? name, bool? remember, List<String>? scopes}) => ServerProfile(
        fingerprint: fingerprint,
        serverKey: serverKey,
        name: name ?? this.name,
        directUrl: directUrl,
        relayUrl: relayUrl,
        label: label,
        client: client,
        remember: remember ?? this.remember,
        scopes: scopes ?? this.scopes,
        folders: folders,
      );

  Map<String, Object?> toJson() => <String, Object?>{
        'fingerprint': fingerprint,
        'serverKey': serverKey,
        'name': name,
        'directUrl': ?directUrl,
        'relayUrl': ?relayUrl,
        'label': ?label,
        'client': ?client,
        'remember': remember,
        'scopes': scopes,
        'folders': ?folders,
      };

  static ServerProfile? fromJson(Object? json) {
    if (json is! Map<String, Object?> || json['fingerprint'] is! String || json['serverKey'] is! String) return null;
    final String fingerprint = json['fingerprint']! as String;
    // The pin is the point: a stored profile whose key does not hash to its
    // fingerprint was tampered with and is dropped.
    if (!RegExp(r'^sha256:[0-9a-f]{64}$').hasMatch(fingerprint) || fingerprintOf(json['serverKey']! as String) != fingerprint) return null;
    return ServerProfile(
      fingerprint: fingerprint,
      serverKey: json['serverKey']! as String,
      name: json['name'] is String ? json['name']! as String : serverIdOf(fingerprint),
      directUrl: json['directUrl'] as String?,
      relayUrl: json['relayUrl'] as String?,
      label: json['label'] as String?,
      client: json['client'] as String?,
      remember: json['remember'] == true,
      scopes: _names(json['scopes']) ?? const <String>[],
      folders: _names(json['folders']),
    );
  }
}

/// Saved servers in [local]; each token in [local] when the browser should
/// remember it, otherwise in [session] for this tab.
class ServerProfileStore {
  ServerProfileStore({required this.local, required this.session});

  final KeyValueStore local;
  final KeyValueStore session;

  static const String profilesKey = 'animus.servers', leavingKey = 'animus.leaving';
  static const String _tokenPrefix = 'animus.token.';
  static String tokenKey(String serverId) => '$_tokenPrefix$serverId';

  List<ServerProfile> load() => <ServerProfile>[
        for (final Object? entry in _list(local.read(profilesKey)))
          if (ServerProfile.fromJson(entry) case final ServerProfile profile) profile,
      ];

  static List<Object?> _list(String? text) {
    if (text == null) return const <Object?>[];
    try {
      final Object? json = jsonDecode(text);
      return json is List<Object?> ? json : const <Object?>[];
    } on FormatException {
      return const <Object?>[];
    }
  }

  /// False when the browser refused to store the list.
  bool save(List<ServerProfile> profiles) =>
      local.write(profilesKey, jsonEncode(<Map<String, Object?>>[for (final ServerProfile profile in profiles) profile.toJson()]));

  /// Another tab changed the saved servers.
  Stream<void> get changes => local.changes.where((String? key) => key == null || key == profilesKey);

  /// Another tab changed the token of a server: it paired again, or forgot it.
  Stream<void> get tokenChanges => local.changes.where((String? key) => key == null || key.startsWith(_tokenPrefix));

  /// Where the token of [profile] belongs, and where it does not.
  (KeyValueStore, KeyValueStore) _places(ServerProfile profile) => profile.remember ? (local, session) : (session, local);

  ServerToken? token(ServerProfile profile) => _read(session, profile) ?? _read(local, profile);

  static ServerToken? _read(KeyValueStore store, ServerProfile profile) {
    final String? text = store.read(tokenKey(profile.id));
    if (text == null) return null;
    try {
      return ServerToken.fromJson(jsonDecode(text));
    } on FormatException {
      return null;
    }
  }

  /// False when the browser refused to keep the token, so it lasts only
  /// until this page closes.
  bool saveToken(ServerProfile profile, ServerToken token) {
    final (KeyValueStore keep, KeyValueStore other) = _places(profile);
    other.remove(tokenKey(profile.id));
    return keep.write(tokenKey(profile.id), jsonEncode(token.toJson()));
  }

  /// Removes the token of [profile], or only the one named [tokenId]: another
  /// tab may have paired again since.
  void forgetToken(ServerProfile profile, [String? tokenId]) {
    for (final KeyValueStore store in <KeyValueStore>[session, local]) {
      if (tokenId == null || _read(store, profile)?.tokenId == tokenId) store.remove(tokenKey(profile.id));
    }
  }

  /// Keeps a pairing that was given up here until its server ended it, so a
  /// page that closes before that leaves it to the next one.
  void keepLeaving(ServerProfile profile, ServerToken token) {
    final KeyValueStore store = _places(profile).$1;
    store.write(leavingKey, jsonEncode(<Object?>[..._list(store.read(leavingKey)), <String, Object?>{'server': profile.toJson(), 'token': token.toJson()}]));
  }

  /// The server ended the pairing [tokenId], or it came back.
  void dropLeaving(String tokenId) {
    for (final KeyValueStore store in <KeyValueStore>[session, local]) {
      final List<Object?> kept = _list(store.read(leavingKey));
      final List<Object?> left = <Object?>[for (final Object? entry in kept) if (_leaving(entry)?.$2.tokenId != tokenId) entry];
      if (left.length == kept.length) continue;
      left.isEmpty ? store.remove(leavingKey) : store.write(leavingKey, jsonEncode(left));
    }
  }

  List<(ServerProfile, ServerToken)> leaving() => <(ServerProfile, ServerToken)>[
        for (final KeyValueStore store in <KeyValueStore>[session, local])
          for (final Object? entry in _list(store.read(leavingKey)))
            if (_leaving(entry) case final (ServerProfile, ServerToken) left) left,
      ];

  static (ServerProfile, ServerToken)? _leaving(Object? entry) {
    if (entry is! Map<String, Object?>) return null;
    final ServerProfile? profile = ServerProfile.fromJson(entry['server']);
    final ServerToken? token = ServerToken.fromJson(entry['token']);
    return profile == null || token == null ? null : (profile, token);
  }
}
