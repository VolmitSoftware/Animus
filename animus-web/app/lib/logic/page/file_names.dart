/// Which field of a file holds the name that people see.
library;

import '../../model/document_kind.dart';

/// The path of that field, or null for a kind that goes by its id.
String? namePathOf(DocumentKind kind) => switch (kind) {
      DocumentKind.npc || DocumentKind.pack => r'$.name',
      DocumentKind.shop || DocumentKind.inventory || DocumentKind.quest => r'$.title',
      DocumentKind.skin => r'$.label',
      DocumentKind.recording => r'$.description',
      _ => null,
    };

/// [id] with [name] as its last part: `town:old` and "New sign" make
/// `town:new-sign`.
String idWithName(String id, String name) {
  final int at = id.lastIndexOf(RegExp(r'[:/]'));
  final String last = name.trim().toLowerCase().replaceAll(RegExp(r'[^a-z0-9._/-]+'), '-').replaceAll(RegExp(r'^-+|-+$'), '');
  return '${id.substring(0, at + 1)}$last';
}

/// The part of an id that a list groups by: the namespace, or the folder.
String folderOfId(String id) {
  final int colon = id.indexOf(':');
  if (colon > 0) return id.substring(0, colon);
  final int slash = id.lastIndexOf('/');
  return slash < 0 ? '' : id.substring(0, slash);
}
