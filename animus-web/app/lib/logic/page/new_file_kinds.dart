/// Which kinds of files have an id of their own, and where a new file goes.
library;

import '../../model/document_kind.dart';

/// Kinds whose id is fixed or worked out from the content, so the form
/// asks for none.
const Set<DocumentKind> fixedIdKinds = <DocumentKind>{DocumentKind.skin, DocumentKind.presets, DocumentKind.serverBehaviors, DocumentKind.recording};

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
