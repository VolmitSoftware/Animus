/// Which kinds the New dialog offers, and where a new file goes.
library;

import '../../model/document_kind.dart';
import '../offline/new_documents.dart';
import 'editor_mode.dart';

/// The kinds Simple mode offers: the Simple nav's jobs that can be made in
/// the browser (recordings are made in game).
const List<DocumentKind> simpleNewKinds = <DocumentKind>[
  DocumentKind.npc,
  DocumentKind.behavior,
  DocumentKind.shop,
  DocumentKind.route,
  DocumentKind.hologram,
];

/// Kinds whose id is fixed or worked out from the content, so the form
/// asks for none.
const Set<DocumentKind> fixedIdKinds = <DocumentKind>{DocumentKind.skin, DocumentKind.presets, DocumentKind.serverBehaviors, DocumentKind.recording};

/// The Kind picker's entries: Simple's kinds or every creatable one, with
/// [current] kept when the address names a kind the mode does not list.
List<DocumentKind> newPageKinds(EditorMode mode, {DocumentKind? current}) {
  final List<DocumentKind> base = mode == EditorMode.advanced ? creatableKinds : simpleNewKinds;
  if (current == null || base.contains(current)) return base;
  return <DocumentKind>[...base, current];
}

/// The folder a new file made from [kind]/[id]'s screen goes in, in
/// the form [target] expects: the NPC folder for an NPC, the namespace for
/// a namespaced kind, the rig for an animation made from a rig. Null when
/// the kinds share no folder.
String? folderFor(DocumentKind kind, String id, DocumentKind target) {
  if (target == DocumentKind.animation) {
    if (kind == DocumentKind.rig) return id;
    if (kind == DocumentKind.animation) {
      final int slash = id.lastIndexOf('/');
      return slash > 0 ? id.substring(0, slash) : null;
    }
    return null;
  }
  final String? folder = switch (kind) {
    DocumentKind.npc => id.contains('/') ? id.substring(0, id.lastIndexOf('/')) : null,
    DocumentKind.route || DocumentKind.recording || DocumentKind.pack || DocumentKind.group || DocumentKind.presets || DocumentKind.serverBehaviors || DocumentKind.skin => null,
    _ => id.contains(':') ? id.substring(0, id.indexOf(':')) : null,
  };
  if (folder == null || folder.isEmpty) return null;
  return switch (target) {
    DocumentKind.npc => folder.replaceAll(':', '/'),
    DocumentKind.route || DocumentKind.recording || DocumentKind.pack || DocumentKind.group || DocumentKind.presets || DocumentKind.serverBehaviors || DocumentKind.skin => null,
    // A namespace is one path segment: the NPC folder's first part.
    _ => folder.split('/').first,
  };
}
