import 'package:arcane_ui/arcane_ui.dart';
import 'package:arcane_ui/workbench.dart';

import '../../frame/file/file_editor.dart';
import '../../logic/gui/gui_json.dart';
import '../../logic/gui/gui_layout.dart';
import '../../parts/form/choice_field.dart';
import '../../parts/form/setting_row.dart';
import '../../parts/gui/action_rows.dart' show namedLists;
import '../../parts/gui/component_rows.dart';
import '../../parts/gui/gui_rows.dart';
import '../../parts/gui/gui_scope.dart';
import '../../parts/pick/pick_field.dart';
import 'chest_pane.dart';
import 'chest_work.dart';

/// What actions and expressions of a chest GUI can name.
GuiScope chestScope(JsonMap json) => GuiScope(chest: true, lists: namedLists(json), pages: const <String>[]);

/// The scope inside of the template of the list.
GuiScope chestListScope(JsonMap json) => chestScope(json).withLocal(asString(asMap(json['list'])['var']) ?? 'entry');

/// Which window the settings belong to, while it is not the base.
class ShownVariant extends StatelessWidget {
  const ShownVariant(this.view, {super.key});

  final ChestView view;

  @override
  Widget build(BuildContext context) => WorkProperty(
        label: 'Editing',
        tools: <Widget>[Button.ghost(label: 'Show base', size: ButtonSize.sm, onPressed: () => view.show(null))],
        control: FieldWords(view.nameOf(view.variant!)),
      );
}

/// A value of a row that is only read.
class FieldWords extends StatelessWidget {
  const FieldWords(this.text, {super.key});

  final String text;

  static const BoxStyle _words = BoxStyle(whiteSpace: WhiteSpace.nowrap, overflowX: BoxOverflow.hidden, ellipsis: true, minWidth: Length.zero);

  @override
  Widget build(BuildContext context) => StyledBox.text(text, title: text, styles: const <BoxStyle>[_words]);
}

/// Says that the shown variant takes [field] from the base window, with the
/// way to give it one of its own.
class TakenFromBase extends StatelessWidget {
  const TakenFromBase(this.view, this.field, {super.key});

  final ChestView view;
  final String field;

  @override
  Widget build(BuildContext context) => GuiNotice(
        '${view.nameOf(view.variant!)} takes its $field from the base window',
        tone: WorkTone.neutral,
        acts: <Widget>[GuiAct('Set here', () => view.own(field))],
      );
}

/// The settings of the picked slot: its letter, or what lies in it alone.
class ChestSlot extends StatelessWidget {
  const ChestSlot(this.file, {super.key});

  final FileContext file;

  @override
  Widget build(BuildContext context) => WorkScroll(id: 'chest-slot', child: ChestWatch(file, _slot));

  Widget _slot(ChestView view) {
    final ChestCell cell = view.layout.cell(view.slot);
    final JsonMap json = view.json;
    final String? letter = cell.maskChar;
    final bool own = cell.source == ChestCellSource.slot;
    final bool entry = !own && letter != null && letter == view.listLetter;
    final String slots = view.place('slots'), slot = childPath(slots, '${view.slot}');
    final String? definition = entry ? r'$.list.template' : (cell.definition == null ? null : formatPath(cell.definition!));
    final (String where, String? tip) = switch (cell.source) {
      ChestCellSource.slot => ('Own slot', 'Drawn over the letter of the mask.'),
      _ when entry => ('List entry', 'Every entry of the list uses this template.'),
      ChestCellSource.mask => ('Key $letter', 'Every $letter slot shows this key, so a change here shows in all of them.'),
      _ => (letter == null ? 'Empty' : 'Letter $letter has no key', null),
    };
    final String taken = own ? 'slots' : 'keys';
    return StyledBox(children: <Widget>[
      WorkProperties(children: <Widget>[
        if (view.variant != null) ShownVariant(view),
        SettingRow(
          file,
          slot,
          label: slotLabel(view.slot),
          tip: tip,
          own: true,
          named: false,
          tools: <Widget>[
            if (own)
              Button.ghost(label: 'Use the mask', size: ButtonSize.sm, onPressed: () => view.useMask(view.slot))
            else if (!entry)
              Button.ghost(label: 'Use own slot', size: ButtonSize.sm, onPressed: () => _useOwn(view, definition)),
          ],
          control: (String id) => FieldWords(where),
        ),
        if (!own)
          WorkProperty(
            label: 'Key',
            tip: 'The letter of the mask for this slot. Slots with the same letter show the same thing.',
            controlId: 'chest-slot-key',
            tools: <Widget>[if (letter != null && !entry && definition == null) Button.ghost(label: 'Add key', size: ButtonSize.sm, onPressed: () => view.addKey(letter))],
            control: ChoiceField<String>(
              id: 'chest-slot-key',
              label: 'Key',
              beside: false,
              value: letter ?? ' ',
              options: <Pick<String>>[
                const Pick<String>(' ', 'Empty'),
                for (final String each in view.letters) Pick<String>(each, '$each: ${view.letterName(each)}'),
                if (letter != null && !view.letters.contains(letter)) Pick<String>(letter, '$letter: No key'),
              ],
              onChanged: (String next) {
                view.paint(view.slot, next);
                view.endStroke();
              },
            ),
          ),
      ]),
      if (definition != null && !entry && view.takes(taken)) TakenFromBase(view, taken),
      if (definition != null)
        StyledBox(key: ValueKey<String>(definition), children: <Widget>[
          WorkProperties(children: componentRows(file, definition, entry ? chestListScope(json) : chestScope(json), depth: 0)),
        ]),
    ]);
  }

  /// A copy of what the letter draws, or a stone, that only this slot has.
  void _useOwn(ChestView view, String? definition) {
    final FileContext now = file.latest;
    final String place = childPath(view.target('slots'), '${view.slot}');
    final Object? copy = deepCopy(definition == null ? blankKey() : now.at(definition));
    if (view.takes('slots')) {
      final JsonMap base = asMap(variantFieldStart(asMap(now.document.json), 'slots'));
      now.edit(view.target('slots'), <String, Object?>{...base, '${view.slot}': copy}, step: 'use own slot');
    } else {
      now.edit(place, copy, step: 'use own slot');
    }
  }
}
