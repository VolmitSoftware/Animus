/// What the kinds of files are called in a sentence.
library;

import '../../model/document_kind.dart';

/// How one document of [kind] is named in a sentence: "rig", "chest GUI".
String kindNoun(DocumentKind kind) => switch (kind) {
      DocumentKind.npc => 'NPC',
      DocumentKind.inventory => 'chest GUI',
      DocumentKind.menu => 'menu',
      DocumentKind.textAnimation => 'text animation',
      DocumentKind.serverBehaviors => 'server behaviors list',
      DocumentKind.presets => 'presets file',
      _ => kind.label.substring(0, kind.label.length - 1).toLowerCase(),
    };

/// The plural: "rigs", "chest GUIs", "NPCs".
String kindPlural(DocumentKind kind) => switch (kind) {
      DocumentKind.npc => 'NPCs',
      DocumentKind.inventory => 'chest GUIs',
      _ => kind.label.toLowerCase(),
    };
