import 'package:arcane_ui/arcane_ui.dart';
import 'package:arcane_ui/workbench.dart';

import '../../frame/editor_scope.dart';
import '../../frame/file/file_editor.dart';
import '../../frame/reveal.dart' show fieldId;
import '../../logic/gui/gui_json.dart';
import '../../logic/inspect/behavior_edit.dart';
import '../../logic/inspect/behavior_steps.dart' show routineNameProblem;
import '../../logic/inspect/behavior_words.dart';
import '../../parts/form/setting_group.dart';
import '../../parts/text/guide_names.dart';
import 'name_field.dart';
import 'step_list.dart';
import 'step_scope.dart';

/// One routine: its name in the heading, and its steps.
class RoutineGroup extends StatelessWidget {
  const RoutineGroup(this.scope, this.name, this.index, {super.key});

  final StepScope scope;
  final String name;
  final int index;

  FileContext get _file => scope.file;
  String get _path => childPath(r'$.routines', name);
  String get _title => behaviorTitle(name);

  static String _renaming(int index) => 'rename routine $index';

  /// Opens the field for the name of the routine at [index].
  static void rename(FileContext file, int index) => file.editor.view.change(() {
        file.state.open[_renaming(index)] = true;
        file.state.open['group-${file.full(r'$')}-${file.tab?.slug ?? ''}-${_groupId(index)}'] = true;
      });

  /// The name can change while the group is open.
  static String _groupId(int index) => 'routine-$index';

  @override
  Widget build(BuildContext context) {
    final bool entry = scope.entry == name, only = scope.routines.length == 1;
    return Watch<bool>(
      read: (Editor editor) => _file.state.open[_renaming(index)] ?? false,
      also: (scope.inputs, name, index, _file.part(_path), _file.report.problems.length),
      builder: (BuildContext context, Editor editor, bool renaming) => SettingGroup(
        _file,
        id: _groupId(index),
        label: _title,
        paths: <String>[_path],
        also: (scope.inputs, renaming, name),
        startsOpen: entry || scope.routines.length <= 3,
        marks: () => <Widget>[if (entry) const _StartsHere()],
        tools: () => <Widget>[
          ArcaneDropdownMenu(
            alignment: DropdownAlignment.right,
            menuLabel: 'More, $_title',
            trigger: IconButton(icon: ArcaneIcon.ellipsis(size: IconSize.sm), tooltip: 'More, $_title', size: ButtonSize.iconSm),
            items: <ArcaneMenuItem>[
              MenuItemAction(label: 'Rename', onSelect: () => rename(_file, index)),
              if (!entry) MenuItemAction(label: 'Start here', onSelect: () => _file.edit(r'$.entry', name, step: 'start in $_title')),
              if (!only) const MenuItemSeparator(),
              if (!only) MenuItemAction(label: 'Delete routine', destructive: true, onSelect: _delete),
            ],
          ),
        ],
        rows: () => <Widget>[
          if (renaming)
            RenameField(
              id: '${fieldId(_path)}-name',
              name: name,
              label: 'Name of $_title',
              refuses: (String to) => routineNameProblem(to, <String>[for (final String other in scope.latest.routines) if (other != name) other]),
              onRename: (String to) => scope.change('rename routine $name to $to', (JsonMap latest) => renameRoutine(latest, name, to, scope.catalog)),
              onDone: () => editor.view.change(() => _file.state.open[_renaming(index)] = false),
            ),
          GuideNames(behavior: scope.namesIn(name), child: StepField(scope, <JsonStep>['routines', name], label: 'Steps of $_title')),
        ],
      ),
    );
  }

  void _delete() {
    final StepScope now = scope.latest;
    final JsonMap routines = asMap(now.document['routines']);
    final int steps = stepsInside(<String, Object?>{'type': 'sequence', 'steps': <Object?>[routines[name]]}, now.catalog);
    now.change('delete routine $name', (JsonMap latest) {
      final JsonMap rest = <String, Object?>{...asMap(latest['routines'])}..remove(name);
      return <String, Object?>{...latest, 'routines': rest, if (latest['entry'] == name) 'entry': rest.keys.firstOrNull};
    });
    _file.editor.toasts.undoable(steps == 0 ? 'Deleted $_title' : 'Deleted $_title and ${steps == 1 ? 'its step' : 'its $steps steps'}');
  }
}

class _StartsHere extends StatelessWidget {
  const _StartsHere();

  static const BoxStyle _words = BoxStyle(fontSize: Length.px(12), weight: 400, whiteSpace: WhiteSpace.nowrap);

  @override
  Widget build(BuildContext context) => StyledBox.text('Starts here', tag: BoxTag.span, styles: <BoxStyle>[_words, BoxStyle(color: WorkColors.of(context).muted)]);
}
