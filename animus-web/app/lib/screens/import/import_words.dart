import 'dart:convert';

import '../../logic/citizens/citizens_review.dart';
import '../../logic/citizens/denizen_folder.dart';
import '../../logic/citizens/java_json.dart';
import '../../logic/data_folder.dart';
import '../../logic/denizen/denizen_converter.dart';
import '../../logic/plural.dart';
import '../../logic/shopkeepers/shopkeepers_converter.dart';
import '../../model/display_name.dart';
import '../../model/document_kind.dart';
import '../../model/document_summary.dart';

/// What a conversion says about itself: the lines that need a look, and the
/// counts that Advanced lists.
final class ImportFacts {
  const ImportFacts({required this.id, required this.files, required this.characters, this.repairs = const <String>[], this.notConverted = const <String>[], this.warnings = const <String>[], this.tables = const <ImportTable>[], this.unread = const <String>[]});

  /// The id that the bundle and the reports have.
  final String id;

  /// Every file it made, by its path in the data folder.
  final Map<String, String> files;
  final List<ImportedNpc> characters;

  /// NPCs that are there and cannot spawn yet, parts that are not there, and
  /// what else to look at.
  final List<String> repairs, notConverted, warnings;
  final List<ImportTable> tables;

  /// Files of the picked folder that no converter reads.
  final List<String> unread;
}

/// Counts under a title, the largest first where they have no order.
typedef ImportTable = ({String title, List<(String, int)> rows});

/// An NPC of a conversion, as a row shows it.
typedef ImportedNpc = ({String id, String name, String? body, String? uuid, String? texture});

/// What a failed conversion means and what to do next.
String conversionProblem(String what, String message) => '$message${message.endsWith('.') ? '' : '.'} Choose the unedited $what again.';

/// A field status of a Citizens report, in words.
String fieldStatusLabel(String status) => switch (status) {
      'CONVERTED' => 'Converted',
      'REQUIRES_REVIEW' => 'Converted, check it',
      'UNSUPPORTED_PRESERVED' => 'Kept, not run',
      'REQUIRES_INTEGRATION' => 'Needs another plugin',
      _ => status.toLowerCase().replaceAll('_', ' '),
    };

/// The NPCs among [files], by name.
List<ImportedNpc> charactersOf(Map<String, String> files) {
  final Map<String, DocumentSummary> skins = <String, DocumentSummary>{};
  final List<(String, DocumentSummary)> npcs = <(String, DocumentSummary)>[];
  for (final MapEntry<String, String> file in files.entries) {
    final DocumentLocation? place = locateDocument(file.key);
    if (place == null || place.kind != DocumentKind.npc && place.kind != DocumentKind.skin) continue;
    final DocumentSummary summary = summarizeDocument(place.kind, place.id, jsonDecode(file.value));
    place.kind == DocumentKind.skin ? skins[place.id] = summary : npcs.add((place.id, summary));
  }
  return <ImportedNpc>[
    for (final (String id, DocumentSummary npc) in npcs) (id: id, name: displayName(DocumentKind.npc, id, npc.name), body: npc.type, uuid: npc.uuid, texture: skins[npc.skin]?.texture),
  ]..sort((ImportedNpc a, ImportedNpc b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));
}

List<(String, int)> _some(List<(String, int)> rows) => <(String, int)>[
      for (final (String, int) row in rows)
        if (row.$2 != 0) row,
    ];

List<(String, int)> _largest(Map<String, int> counts, [String Function(String key)? label]) =>
    <(String, int)>[for (final MapEntry<String, int> each in counts.entries) (label?.call(each.key) ?? each.key, each.value)]..sort(((String, int) a, (String, int) b) => a.$2 != b.$2 ? b.$2.compareTo(a.$2) : a.$1.compareTo(b.$1));

/// What a Citizens conversion made. Its lines name the NPC, and in Advanced
/// also the place in saves.yml.
ImportFacts citizensFacts(CitizensReview review, Map<String, String> names, {required bool advanced}) => ImportFacts(
      id: review.preview.id,
      files: review.preview.files,
      characters: charactersOf(review.preview.files),
      repairs: <String>[for (final String issue in review.issues) plainWarning(issue, names, advanced: advanced)],
      warnings: <String>[for (final String warning in review.warnings) plainWarning(warning, names, advanced: advanced)],
      tables: <ImportTable>[
        (
          title: 'Counts',
          rows: _some(<(String, int)>[
            ('Records', review.preview.records),
            ('Valid definitions', review.preview.valid),
            ('Unique skins', review.preview.skins),
            ('References resolved', review.resolvedReferences),
            ('References unresolved', review.unresolvedReferences),
            ('Locations remapped', review.remappedLocations),
            ('Patrol routes', review.conversions['routes'] ?? 0),
            ('Look-close', review.conversions['lookClose'] ?? 0),
            ('Text behaviors', review.conversions['textBehaviors'] ?? 0),
            ('Command behaviors', review.conversions['commandBehaviors'] ?? 0),
            ('Skins kept to check', review.conversions['skinsKept'] ?? 0),
          ])
        ),
        (title: 'Fields by status', rows: _largest(review.classification, fieldStatusLabel)),
        (title: 'Traits', rows: _largest(review.traits)),
        (title: 'Body types', rows: _largest(review.types)),
      ],
    );

/// What a Shopkeepers conversion made. [linked] says that a Citizens save
/// was there to check the links with.
ImportFacts shopkeepersFacts(ShopkeepersPreview preview, {required bool linked}) => ImportFacts(
      id: preview.id,
      files: preview.files,
      characters: charactersOf(preview.files),
      warnings: <String>[
        if (preview.skippedOffers > 0) '${countOf(preview.skippedOffers, 'offer')} could not convert and stay in source.yml.',
        if (preview.linksMissing > 0) '${countOf(preview.linksMissing, 'shop')} ${preview.linksMissing == 1 ? 'points' : 'point'} at a Citizens NPC that is not in the save.',
        if (!linked && preview.linksUnchecked > 0) '${countOf(preview.linksUnchecked, 'shop')} ${preview.linksUnchecked == 1 ? 'links' : 'link'} to Citizens NPCs that were not checked.',
      ],
      notConverted: <String>[for (final JElement issue in (preview.summary.get('issues')! as JArray).elements) issue.asPrimitive.asString],
      tables: <ImportTable>[
        (
          title: 'Counts',
          rows: _some(<(String, int)>[
            ('Shops', preview.shops),
            ('Trading offers', preview.tradeOffers),
            ('Shown only', preview.staticOffers),
            ('Kept in source.yml', preview.skippedOffers),
            ('New mob NPCs', preview.npcs),
            ('Citizens links found', preview.linksFound),
            ('Citizens links not found', preview.linksMissing),
            ('Citizens links unchecked', preview.linksUnchecked),
          ])
        ),
      ],
    );

/// What a Denizen conversion made of a picked [folder].
ImportFacts denizenFacts(DenizenFolder folder, DenizenPreview preview) => ImportFacts(
      id: preview.id,
      files: preview.files,
      characters: charactersOf(preview.files),
      warnings: <String>[
        if (preview.preserved > 0) '${countOf(preview.preserved, 'script part')} kept but not run.',
        if (preview.flagsPreserved > 0) '${countOf(preview.flagsPreserved, 'flag')} kept but not run.',
        if (folder.skipped.isNotEmpty) '${countOf(folder.skipped.length, 'file')} in the folder not read.',
      ],
      notConverted: <String>[for (final JElement issue in (preview.report.get('issues')! as JArray).elements) issue.asPrimitive.asString],
      tables: <ImportTable>[
        (
          title: 'Counts',
          rows: _some(<(String, int)>[
            ('Scripts read', folder.scripts),
            ('Behaviors', preview.behaviors),
            ('NPCs bound', preview.bindings),
            ('Flags imported', preview.flagsImported),
            ('Kept, not run', preview.preserved),
            ('Flags kept, not run', preview.flagsPreserved),
          ])
        ),
      ],
      unread: folder.skipped,
    );
