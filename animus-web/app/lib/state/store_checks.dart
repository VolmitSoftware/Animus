part of 'editor_store.dart';

/// [current] with [change] in it, not checked yet; null when the file is not
/// there afterwards.
AnimusDocument? _after(AnimusDocument? current, DocumentChange change) {
  final String source;
  Object? json;
  if (change.update case final JsonUpdate update) {
    if (current == null) return null;
    json = update(current.json);
    if (jsonEquals(json, current.json)) return current;
    source = prettyJson(json);
  } else {
    if (change.source == null || change.source == current?.source) return change.source == null ? null : current;
    source = change.source!;
    try {
      json = jsonDecode(source);
    } on FormatException {
      // The check says so.
    }
  }
  return AnimusDocument(
    kind: change.kind,
    id: change.id,
    path: current?.path ?? change.path ?? documentPath(change.kind, change.id),
    source: source,
    json: json,
    diagnostics: const <Diagnostic>[],
  );
}

/// What rigs and animations say about each other, anew for those that the
/// [changed] files belong to.
void _checkRigs(Map<String, AnimusDocument> byKey, Set<String> changed) {
  bool moved(DocumentKind kind, Object? id) => changed.contains('${kind.wireName}:$id');
  if (!changed.any((String key) => key.startsWith('rig:') || key.startsWith('animation:'))) return;
  for (final MapEntry<String, AnimusDocument> entry in byKey.entries.toList()) {
    final AnimusDocument document = entry.value;
    final JsonMap json = asMap(document.json);
    final List<Diagnostic> links;
    if (document.kind == DocumentKind.rig) {
      final Iterable<Object?> played = asMap(json['animations']).values;
      if (!changed.contains(entry.key) && !played.any((Object? id) => moved(DocumentKind.animation, id))) continue;
      links = validateRigAnimations(json, <String, Object?>{for (final Object? id in played) '$id': byKey['${DocumentKind.animation.wireName}:$id']?.json});
    } else if (document.kind == DocumentKind.animation) {
      if (!changed.contains(entry.key) && !moved(DocumentKind.rig, json['rig'])) continue;
      links = validateAnimationStructure(json, byKey['${DocumentKind.rig.wireName}:${json['rig']}']?.json);
    } else {
      continue;
    }
    byKey[entry.key] = document.copyWith(diagnostics: <Diagnostic>[
      for (final Diagnostic each in document.diagnostics)
        if (!rigLinkCodes.contains(each.code)) each,
      ...links,
    ]);
  }
}

/// What a change would do, without storing it.
extension StoreTrial on EditorStore {
  /// The files that [changes] would leave different, checked; null for one
  /// that would be gone.
  Map<String, AnimusDocument?> tried(List<DocumentChange> changes) {
    final Map<String, AnimusDocument> now = _workspace?.byKey ?? const <String, AnimusDocument>{};
    final Map<String, AnimusDocument> byKey = Map<String, AnimusDocument>.of(now);
    _put(changes, byKey);
    return <String, AnimusDocument?>{
      for (final String key in <String>{...now.keys, ...byKey.keys})
        if (!identical(now[key], byKey[key])) key: byKey[key],
    };
  }
}

extension _StoreChecks on EditorStore {
  /// Puts [changes] into [byKey], each file checked, and answers the keys that
  /// they touched.
  Set<String> _put(List<DocumentChange> changes, Map<String, AnimusDocument> byKey) {
    final Set<String> touched = <String>{};
    for (final DocumentChange change in changes) {
      final String key = documentKey(change.kind, change.id);
      final AnimusDocument? existing = byKey[key];
      final AnimusDocument? next = _after(existing, change);
      if (identical(next, existing)) continue;
      next == null ? byKey.remove(key) : byKey[key] = next;
      touched.add(key);
    }
    for (final String key in touched) {
      if (byKey[key] case final AnimusDocument draft) byKey[key] = _check(draft);
    }
    _checkRigs(byKey, touched);
    return touched;
  }

  /// [draft] with its problems. The screen and the write ask for the same text
  /// one after the other, which is checked once.
  AnimusDocument _check(AnimusDocument draft) {
    final String key = documentKey(draft.kind, draft.id);
    final AnimusDocument? known = _checked[key];
    if (known != null && known.source == draft.source && known.path == draft.path) return known;
    final AnimusDocument checked = validateSource(DocumentLocation(draft.kind, draft.id), draft.path, draft.source, schemas);
    if (_unsettled.isNotEmpty) _checked[key] = checked;
    return checked;
  }
}
