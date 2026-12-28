import 'package:arcane_ui/arcane_ui.dart';
import 'package:arcane_ui/workbench.dart';

import '../../frame/editor_scope.dart';
import '../../frame/file/file_editor.dart';
import '../../frame/reveal.dart' show fieldId;
import '../../logic/conversation/conversation_check.dart';
import '../../logic/conversation/conversation_edit.dart' show unreachedBlocks;
import '../../logic/conversation/conversation_json.dart';
import '../../logic/conversation/conversation_model.dart';
import '../../logic/gui/gui_json.dart';
import '../../logic/plural.dart';
import '../../logic/suggest/field_profile.dart' show BehaviorNames;
import '../../model/animus_document.dart';
import '../../model/document_kind.dart';
import '../behavior/step_place.dart';
import '../behavior/step_scope.dart';
import 'script_edits.dart';
import 'script_outline.dart';

/// What the page keeps of an open script between two of its versions.
final class ScriptDesk {
  ScriptDesk(this._window, this._changed);

  final PageWindow _window;

  /// Draws the script again.
  final VoidCallback _changed;

  /// Parts of the steps editor ask for one. No row of a script drags in it.
  final WorkDragGroup group = WorkDragGroup();
  final Map<String, CaretControl> _controls = <String, CaretControl>{};

  /// The rows from top to bottom, and whether each one is a text to write in.
  List<(String, bool)> rows = const <(String, bool)>[];

  /// The empty text that somebody is about to fill in. It is no mistake yet.
  String? get held => _held;
  String? _held;

  void hold(String? row) {
    if (row == _held) return;
    _held = row;
    _changed();
  }

  void leave(String row) {
    if (_held == row) hold(null);
  }

  CaretControl control(String row) => _controls[row] ??= CaretControl();

  (String, CaretText?)? _coming;

  /// The text of [row] takes the focus once the edit just made is on the
  /// page. With [keeps] its caret stays where it is: a row that moves loses
  /// the focus on its way.
  void come(String row, {bool keeps = false}) {
    _coming = (row, keeps ? control(row).value : null);
    _changed();
  }

  /// Called while the script is built.
  void built() {
    final (String, CaretText?)? coming = _coming;
    _coming = null;
    if (coming != null) _window.afterBuild(() => write(coming.$1, keeps: coming.$2));
  }

  /// Writes on in the text of [row], at its end if no caret is given.
  void write(String row, {CaretText? keeps}) {
    final CaretControl control = this.control(row);
    final int end = control.value?.text.length ?? 0;
    control.select(keeps?.anchor ?? end, caret: keeps?.caret ?? end);
  }

  /// Goes to the row [by] places from [row].
  bool step(String row, int by) {
    final int at = rows.indexWhere(((String, bool) each) => each.$1 == row);
    if (at < 0 || at + by < 0 || at + by >= rows.length) return false;
    _enter(rows[at + by]);
    return true;
  }

  void go(String row) {
    final (String, bool)? found = rows.where(((String, bool) each) => each.$1 == row).firstOrNull;
    found == null ? _window.reveal(row, nearest: true) : _enter(found);
  }

  void _enter((String, bool) row) => row.$2 ? write(row.$1) : _window.focus('${row.$1}-field');

  Object? _namesFor;
  final Map<String, BehaviorNames> _names = <String, BehaviorNames>{};

  /// The names that a text in [block] can use. They are the same object until
  /// a trigger or a variable changes, as every text on the page reads them.
  BehaviorNames namesIn(String block, StepScope steps) {
    final Object now = (JsonPart(steps.document['triggers']), JsonPart(steps.variables), steps.entry, steps.server, identityHashCode(steps.catalog));
    if (now != _namesFor) _names.clear();
    _namesFor = now;
    return _names[block] ??= steps.namesIn(block);
  }
}

/// What other behaviors set, kept for each file while it is the same.
final Expando<KnownNames> _sets = Expando<KnownNames>('flags and quests');

/// One version of the script that is open: the file read as a conversation,
/// where its steps stand, and the ways to change it.
final class ScriptScope {
  ScriptScope(this.file, this.desk);

  final FileContext file;
  final ScriptDesk desk;

  late final JsonMap document = asMap(file.whole.document.json);

  /// Null once the file is no conversation any more, for the moment until the
  /// page has turned to its steps.
  late final Conversation? found = switch (conversationIn(file.document)) {
    ConversationFits(:final Conversation conversation) => conversation,
    ConversationMisfit() => null,
  };
  Conversation get conversation => found!;
  late final Map<String, StepNodes> nodes = stepNodes(document, conversation);
  late final ScriptOutline outline = ScriptOutline.of(conversation);

  /// The names and lists for the settings of actions and checks. The script
  /// has no way to say where a value comes from, so they are written as is.
  late final StepScope steps = StepScope(file, desk.group, plain: true);

  ScriptScope get latest => ScriptScope(file.latest, desk);

  Editor get editor => file.editor;

  late final List<ConversationIssue> issues = checkConversation(conversation, names: _names());

  KnownNames _names() {
    final String namespace = file.id.split(':').first;
    final Set<String> flags = <String>{}, quests = <String>{};
    for (final AnimusDocument each in file.store.workspace?.documents ?? const <AnimusDocument>[]) {
      if (each.kind != DocumentKind.behavior || each.id.split(':').first != namespace) continue;
      final KnownNames names = _sets[each] ??= knownNames(<Object?>[each.json]);
      flags.addAll(names.flags);
      quests.addAll(names.quests);
    }
    final KnownNames own = _sets[file.document] ??= knownNames(<Object?>[document]);
    return KnownNames(flags: flags..addAll(own.flags), quests: quests..addAll(own.quests), checked: true);
  }

  /// The id on the page of the row of a step. It stays while the step is
  /// edited and while others come and go.
  String rowOf(StepAt at) {
    final StepNodes node = nodes[at.key]!;
    return node.place.single ? singleId(node.place) : file.state.lists.of(node.place.path, node.place.read(document))[node.index];
  }

  String optionsPath(StepAt at) => '${nodes[at.key]!.main}.arguments.options';

  String answerRowOf(StepAt at, int index) {
    final String path = optionsPath(at);
    return file.state.lists.of(path, asList(readIn(document, pathSteps(path))))[index];
  }

  /// Gives the rows of this version their ids. Two versions that were not
  /// told apart look as if the line typed in one and the line added in the
  /// other were both new, and the text in use loses the focus.
  void _name() {
    for (final StepNodes node in nodes.values) {
      if (!node.place.single) file.state.lists.of(node.place.path, node.place.read(document));
      final String options = '${node.main}.arguments.options';
      if (readIn(document, pathSteps(options)) case final List<Object?> answers) file.state.lists.of(options, answers);
    }
  }

  /// The settings of [row] stand under it.
  bool opened(String row) => file.state.open['$row settings'] ?? false;
  void open(String row, {required bool open}) => editor.view.change(() => file.state.open['$row settings'] = open);

  /// Changes the conversation as one step of Undo that says [label].
  ///
  /// With [writes] the text of the row that it names takes the focus, with its
  /// caret where it was if it [keeps] that. With [asks] the setting that it
  /// names does, once it is there: a new one that somebody fills in. The
  /// problems of [starts] wait until somebody leaves it.
  void edit(String label, void Function(Conversation c) change, {String? coalesce, String Function(ScriptScope after)? writes, bool keeps = false, String Function(ScriptScope after)? asks, StepAt? starts}) {
    final FileContext now = file.latest.whole;
    final JsonMap json = asMap(now.document.json);
    final Conversation? c = conversationOf(json);
    if (c == null) return;
    // Keys can come faster than the page is drawn.
    ScriptScope(now, desk)._name();
    change(c);
    final JsonMap next = writeConversation(c, json);
    if (readConversation(next) case ConversationMisfit(:final String reason)) {
      editor.toasts.say(reason, tone: WorkTone.warning);
      return;
    }
    if (asks != null) {
      final Conversation after = conversationOf(next)!;
      now.expect(asks(_Planned(now, desk, next, after)));
    }
    now.edit(r'$', next, step: label, coalesce: coalesce);
    if (writes == null && starts == null) return;
    final ScriptScope after = ScriptScope(file.latest, desk);
    if (starts != null) desk.hold(after.rowOf(starts));
    if (writes == null) return;
    final String row = writes(after);
    if (!keeps) desk.hold(row);
    desk.come(row, keeps: keeps);
  }

  /// Takes something out and says what that leaves behind.
  void remove(String label, String done, void Function(Conversation c) change, {bool quiet = false}) {
    final Conversation? before = latest.found;
    if (before == null) return;
    final Set<String> lost = unreachedBlocks(before).toSet();
    edit(label, change);
    final Conversation? after = latest.found;
    if (after == null) return;
    final int left = stepsOf(after, unreachedBlocks(after).where((String name) => !lost.contains(name)));
    if (left > 0) {
      editor.toasts.undoable('$done. ${countOf(left, 'step')} after it ${left == 1 ? 'is' : 'are'} under Not reached');
    } else if (!quiet) {
      editor.toasts.undoable(done);
    }
  }

  /// Leads to the settings of a line whose [part], `sound` or `animation`, a
  /// person is about to choose.
  void showLinePart(StepAt at, String part) {
    final ScriptScope now = latest;
    now.open(now.rowOf(at), open: true);
    editor.reveal.ask(file.kind, file.id, now.linePath(at, part));
  }

  /// The place of a setting of the line at [at], which has none of its own
  /// while it is not set.
  String linePath(StepAt at, String part) {
    final StepNodes node = nodes[at.key]!;
    return switch (part) {
      'delay' when node.wait != null => '${node.wait}.ticks',
      'sound' when node.sound != null => '${node.sound}.arguments.sound',
      'animation' when node.animation != null => '${node.animation}.arguments.animation',
      _ => '${node.main}.$part',
    };
  }

  /// What a row takes to shine when it was asked for.
  Object? lit(String path) => editor.reveal.lit(file.kind, file.id, path);

  /// The place on the page of the trigger that an answer runs.
  static String triggerId(int index) => fieldId('\$.triggers[$index]');
}

/// The script as it will be with an edit that is not made yet.
final class _Planned extends ScriptScope {
  _Planned(super.file, super.desk, this._json, this._conversation);

  final JsonMap _json;
  final Conversation _conversation;

  @override
  JsonMap get document => _json;

  @override
  Conversation get found => _conversation;
}
