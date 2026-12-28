import 'package:arcane_ui/arcane_ui.dart';
import 'package:arcane_ui/workbench.dart';

import '../../frame/file/file_editor.dart';
import '../../logic/gui/gui_catalog.dart';
import '../../logic/gui/gui_expression.dart';
import '../../logic/gui/gui_json.dart';
import '../../logic/plural.dart';
import '../form/ordered_rows.dart';
import '../form/setting_row.dart';
import '../pick/pick_field.dart';
import '../row_fact.dart';
import 'action_fields.dart';
import 'action_names.dart';
import 'action_words.dart';
import 'gui_rows.dart';
import 'gui_scope.dart';
import 'named_rows.dart';

/// The actions that a click in a window, a menu or a hologram runs, in their
/// order.
class ActionRows extends StatelessWidget implements SettingPlace {
  const ActionRows(
    this.file,
    this.path, {
    required this.label,
    this.names = ExpressionNames.standard,
    this.lists = const <String>[],
    this.pages = const <String>[],
    this.unavailable = const <String, String>{},
    this.steps = false,
    this.keeps = true,
    super.key,
  });

  /// The same with everything that [scope] knows.
  ActionRows.scoped(this.file, this.path, GuiScope scope, {required this.label, this.steps = false, this.keeps = true, super.key})
      : names = scope.names,
        lists = scope.lists,
        pages = scope.pages,
        unavailable = scope.unavailable;

  final FileContext file;
  final String path, label;
  final ExpressionNames names;

  /// Named lists of actions of the file, that an action can run.
  final List<String> lists;

  /// Lists of the file whose pages an action can turn.
  final List<String> pages;

  /// Kinds that do nothing here, with the reason.
  final Map<String, String> unavailable;

  /// The steps of a timed sequence, which can start at a tick of their own.
  final bool steps;

  /// Leaves an empty list in the file after the last action went.
  final bool keeps;

  @override
  Iterable<String> get places => <String>[path];

  GuiScope get _scope => GuiScope(names: names, lists: lists, pages: pages, unavailable: unavailable);

  @override
  Widget build(BuildContext context) {
    final GuiScope scope = _scope;
    final String noun = steps ? 'step' : 'action';
    return OrderedRows(
      file,
      path,
      label: label,
      noun: noun,
      keeps: keeps,
      also: scope,
      nothing: 'No ${steps ? 'steps' : 'actions'} yet',
      removed: (Object? value) => _nested(asMap(value)) ? 'Removed "${actionLabel(asString(asMap(value)['type']) ?? '')}"' : null,
      adds: (void Function(Object? value) add, {String? disabledBecause}) => PickField<String>(
        label: 'Add $noun',
        adds: true,
        because: disabledBecause,
        picks: () => actionPicks(unavailable),
        onPicked: (String type) => add(newAction(type)),
      ),
      item: (int index, Object? value) {
        final JsonMap action = asMap(value);
        final String type = asString(action['type']) ?? '';
        final Object? tick = steps ? action['atTicks'] : null;
        return OrderedItem(
          actionLabel(type),
          content: NamedWords(actionLabel(type), <String>[if (tick != null) 'at $tick ticks', ?actionWords(action, file.editor.actions.nameOf)].join(', ')),
          body: () => StyledBox(children: <Widget>[WorkProperties(depth: 1, children: actionFieldRows(file, indexPath(path, index), scope, step: steps))]),
        );
      },
    );
  }

  static bool _nested(JsonMap action) => nestedActionFields.any((String key) => action[key] is JsonList && (action[key]! as JsonList).isNotEmpty || action[key] is JsonMap && (action[key]! as JsonMap).isNotEmpty);
}

final RegExp _listName = RegExp(r'^[A-Za-z0-9_-]{1,64}$');

/// Lists of actions that any click of the file can run with "Call a named
/// list".
class NamedActionRows extends StatelessWidget implements SettingPlace {
  const NamedActionRows(this.file, this.path, this.scope, {super.key});

  final FileContext file;
  final String path;
  final GuiScope scope;

  @override
  Iterable<String> get places => <String>[path];

  @override
  Widget build(BuildContext context) => NamedRows(
        file,
        path,
        label: 'Named actions',
        noun: 'list',
        also: scope,
        nothing: 'No lists yet',
        valued: true,
        refuses: (String to) => _listName.hasMatch(to) ? null : 'Use 1 to 64 letters, digits, _ or -',
        blank: (JsonMap now) {
          int next = now.length + 1;
          while (now.containsKey('list$next')) {
            next++;
          }
          return ('list$next', <Object?>[]);
        },
        // The clicks that run it take the new name along.
        renamed: (String name, String to) => renameTarget(file, path, renameKey(asMap(file.latest.at(path)), name, to), type: 'call', field: 'action', from: name, to: to, step: 'rename list'),
        removed: (String name, Object? value) => asList(value).isEmpty ? null : 'Removed the list $name',
        item: (String name, Object? value) => OrderedItem(
          name,
          marks: <Widget>[RowFact(countOf(asList(value).length, 'action'))],
          body: () => ActionRows.scoped(file, childPath(path, name), scope, label: name),
        ),
      );
}

/// The names that the lists of a file have.
List<String> namedLists(JsonMap json) => asMap(json['actions']).keys.toList();

/// The group with the named lists of a file.
Widget namedActionsGroup(FileContext file, GuiScope scope) => partGroup(
      file,
      'Named actions',
      const <String>[r'$.actions'],
      () => <Widget>[NamedActionRows(file, r'$.actions', scope)],
      also: scope,
      depth: 0,
      summary: () => switch (asMap(file.at(r'$.actions')).length) {
        0 => 'None',
        final int count => '$count',
      },
    );
