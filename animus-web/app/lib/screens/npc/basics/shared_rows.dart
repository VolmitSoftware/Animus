import 'dart:convert';

import 'package:arcane_ui/arcane_ui.dart';
import 'package:arcane_ui/workbench.dart';

import '../../../frame/file/file_editor.dart';
import '../../../logic/citizens/definition_validation.dart' show effectiveActivationDiagnostics;
import '../../../logic/diagnostic_text.dart' show diagnosticField;
import '../../../logic/gui/gui_json.dart';
import '../../../logic/npc/group_merge.dart' show groupMergeNpc;
import '../../../logic/npc/group_model.dart';
import '../../../logic/npc/module_rows.dart' show moduleName, moduleSettingCount;
import '../../../logic/npc/npc_attributes.dart' show attributeLabel, attributesField;
import '../../../logic/plural.dart';
import '../../../logic/words.dart' show inSentence;
import '../../../model/animus_document.dart';
import '../../../model/document_kind.dart';
import '../../../parts/file_icon.dart';
import '../../../parts/form/json_field.dart' show FaultLine;
import '../../../parts/form/ordered_rows.dart';
import '../../../parts/form/setting_group.dart';
import '../../../parts/form/setting_row.dart';
import '../../../parts/pick/file_picker.dart';
import '../../../parts/row_fact.dart';
import '../../../state/editor_store.dart';
import '../../../state/library.dart';
import '../npc_values.dart';

/// The trait groups of an NPC in the order they count: a later one wins, and
/// the NPC's own values win over all.
class TraitGroupRows extends StatelessWidget implements SettingPlace {
  const TraitGroupRows(this.file, this.values, {super.key});

  final FileContext file;
  final NpcValues values;

  @override
  Iterable<String> get places => const <String>[r'$.groups'];

  @override
  Widget build(BuildContext context) {
    final List<String> listed = npcGroups(values.own);
    final List<Diagnostic> clashes = values.merged == null ? const <Diagnostic>[] : effectiveActivationDiagnostics(values.own, workspaceGroups(file.store.workspace?.documents ?? const <AnimusDocument>[]));
    return StyledBox(children: <Widget>[
      OrderedRows(
        file,
        r'$.groups',
        label: 'Trait groups',
        noun: 'trait group',
        duplicates: false,
        max: npcGroupLimit,
        also: values,
        nothing: 'None',
        item: _item,
        adds: (void Function(Object? value) add, {String? disabledBecause}) => FilePicker(
          kind: DocumentKind.group,
          value: null,
          label: 'Add trait group',
          adds: true,
          because: disabledBecause,
          whereKey: listed.join('\n'),
          where: (LibraryEntry entry) => !listed.contains(entry.id),
          onChanged: (String? id) {
            if (id != null && !npcGroups(asMap(file.latest.at(r'$'))).contains(id)) add(id);
          },
        ),
      ),
      if (clashes.isNotEmpty)
        StyledBox(styles: const <BoxStyle>[BoxStyle(padding: Insets.symmetric(horizontal: Length.px(12), vertical: Length.px(4)))], children: <Widget>[
          for (final Diagnostic each in clashes) FaultLine(problemWords(file, each)),
        ]),
    ]);
  }

  OrderedItem _item(int index, Object? value) {
    final String id = asString(value) ?? '';
    final LibraryEntry? entry = file.store.libraryEntry(DocumentKind.group, id);
    return OrderedItem(
      entry?.name ?? id,
      leading: const FileIcon(DocumentKind.group),
      marks: <Widget>[if (entry == null) const RowFact('Not in this workspace')],
      tools: <Widget>[if (entry != null) _openTool(entry)],
      menu: <ArcaneMenuItem>[if (entry != null) MenuItemAction(label: 'Open', onSelect: () => file.open(DocumentKind.group, id))],
    );
  }

  Widget _openTool(LibraryEntry entry) => IconButton(icon: ArcaneIcon.arrowUpRight(size: IconSize.sm), tooltip: 'Open ${entry.name}', size: ButtonSize.iconSm, onPressed: () => file.open(DocumentKind.group, entry.id));
}

/// Every setting that counts because a trait group has it.
class FromGroupsPart extends StatelessWidget implements SettingPlace {
  const FromGroupsPart(this.file, this.values, {super.key});

  final FileContext file;
  final NpcValues values;

  @override
  Iterable<String> get places => const <String>[r'$.groups'];

  static const BoxStyle _value = BoxStyle(whiteSpace: WhiteSpace.nowrap, overflowX: BoxOverflow.hidden, ellipsis: true, minWidth: Length.zero, display: BoxDisplay.block);

  List<EffectiveRow> get _rows => <EffectiveRow>[
        for (final EffectiveRow row in values.merged?.rows ?? const <EffectiveRow>[])
          if (row.source != groupMergeNpc) row,
      ];

  @override
  Widget build(BuildContext context) {
    final List<EffectiveRow> rows = _rows;
    if (rows.isEmpty) return const StyledBox();
    return SettingGroup(
      file,
      label: 'From trait groups',
      depth: 1,
      // The rows above answer for the list; this one would open with each
      // group that is added to it.
      paths: const <String>[],
      also: values,
      summary: () => countOf(rows.length, 'setting'),
      rows: () => <Widget>[
        for (final EffectiveRow row in rows)
          WorkProperty(
            label: _label(row.path),
            tip: file.advanced ? row.path : null,
            control: StyledBox.text(_shown(row), tag: BoxTag.span, title: _shown(row), styles: const <BoxStyle>[_value]),
            tools: <Widget>[
              Button.ghost(label: 'Open ${row.source}', semanticLabel: 'Open ${row.source}, which sets ${inSentence(_label(row.path))}', size: ButtonSize.sm, onPressed: () => file.open(DocumentKind.group, row.source)),
            ],
          ),
      ],
    );
  }

  String _label(String path) {
    if (path.startsWith('modules.')) return moduleName(path.substring(8));
    if (path.startsWith('$attributesField.')) return attributeLabel(path.substring(attributesField.length + 1));
    return file.entry('\$.$path')?.label ?? diagnosticField('\$.$path') ?? humanizeKey(path);
  }

  String _shown(EffectiveRow row) => switch (row.value) {
        true => 'On',
        false => 'Off',
        final num number => WorkNumber.write(number.toDouble()),
        final String id when row.path == 'skin' => file.editor.actions.nameOf(DocumentKind.skin, id),
        final String text => humanizeKey(text),
        final List<Object?> items when items.every((Object? each) => each is String) => items.join(', '),
        final Object? value when row.path.startsWith('modules.') => countOf(moduleSettingCount(value), 'setting'),
        final Object? value => jsonEncode(value),
      };
}
