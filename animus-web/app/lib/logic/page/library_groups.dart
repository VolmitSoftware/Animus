/// The kinds of files in the Library and the headings they stand under.
library;

import '../../model/document_kind.dart';

/// One row of the Library: a kind, or the conversations among the behaviors.
typedef LibraryRowKind = ({DocumentKind kind, bool conversations});

const List<(String, List<LibraryRowKind>)> libraryGroups = <(String, List<LibraryRowKind>)>[
  (
    'Say and do',
    <LibraryRowKind>[
      (kind: DocumentKind.behavior, conversations: true),
      (kind: DocumentKind.behavior, conversations: false),
      (kind: DocumentKind.quest, conversations: false),
      (kind: DocumentKind.serverBehaviors, conversations: false),
    ],
  ),
  (
    'Trade and show',
    <LibraryRowKind>[
      (kind: DocumentKind.shop, conversations: false),
      (kind: DocumentKind.hologram, conversations: false),
      (kind: DocumentKind.inventory, conversations: false),
      (kind: DocumentKind.menu, conversations: false),
      (kind: DocumentKind.textAnimation, conversations: false),
      (kind: DocumentKind.presets, conversations: false),
    ],
  ),
  ('Move', <LibraryRowKind>[(kind: DocumentKind.route, conversations: false), (kind: DocumentKind.recording, conversations: false)]),
  (
    'Look',
    <LibraryRowKind>[
      (kind: DocumentKind.skin, conversations: false),
      (kind: DocumentKind.rig, conversations: false),
      (kind: DocumentKind.animation, conversations: false),
    ],
  ),
  ('Shared settings', <LibraryRowKind>[(kind: DocumentKind.group, conversations: false), (kind: DocumentKind.pack, conversations: false)]),
];

/// Kinds that are one file each: their row opens it.
const Set<DocumentKind> singleFiles = <DocumentKind>{DocumentKind.presets, DocumentKind.serverBehaviors};

/// "Shops", "Conversations", "Trait groups".
String libraryLabel(LibraryRowKind row) => row.conversations ? 'Conversations' : row.kind.label;
