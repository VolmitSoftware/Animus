import 'dart:async';

import 'package:arcane_ui/arcane_ui.dart';

import '../../logic/item_mentions.dart';
import '../../logic/page/editor_mode.dart';
import '../../logic/page/hidden_kinds.dart';
import '../../logic/page/library_groups.dart';
import '../../logic/page/kind_words.dart' show kindNoun;
import '../../logic/page/search_items.dart';
import '../../logic/page/setting_index.dart';
import '../../logic/page/shortcuts.dart';
import '../../logic/page/start_rows.dart';
import '../../logic/plural.dart';
import '../../logic/words.dart';
import '../../model/animus_document.dart';
import '../../model/document_kind.dart';
import '../../parts/file_icon.dart';
import '../../parts/pick/file_picker.dart' show isConversation;
import '../../state/editor_store.dart';
import '../../state/library.dart';
import '../../state/server_hub.dart';
import '../../state/workspace_route.dart';
import '../editor_actions.dart';
import '../editor_scope.dart';
import '../editor_view.dart';
import '../file/file_editor.dart';
import '../library/library_specs.dart';
import '../library/list_spec.dart';

/// Everything that Search can find, read once each time it opens.
final class SearchSources {
  SearchSources(this._editor);

  final Editor _editor;

  EditorActions get _actions => _editor.actions;
  EditorStore get _store => _editor.store;

  late final List<SearchItem> all = <SearchItem>[
    if (_editor.inWorkspace) ...<SearchItem>[..._files(), ..._settings()],
    ..._commands(),
  ];

  /// What shows before anything is typed: the files opened last, those with
  /// problems, and what is done most.
  late final List<SearchItem> start = <SearchItem>[
    if (_editor.inWorkspace) ...<SearchItem>[
      for (final String key in _editor.view.recent)
        if (_byKey[key] case final SearchItem item when !_isOpen(key)) item,
      ?_problems(),
    ],
    for (final SearchItem each in all)
      if (_common.contains(each.label)) each,
  ];

  static const Set<String> _common = <String>{'New file', 'Apply changes', 'Go to Overview', 'Import', 'Pair a server', 'Open folder', 'Switch to Advanced', 'Keyboard shortcuts'};

  final Map<String, SearchItem> _byKey = <String, SearchItem>{};

  bool _isOpen(String key) => _editor.place == Place.file && _editor.file?.kind.wireName == key.split(':').first && _editor.file?.documentId == key.substring(key.indexOf(':') + 1);

  // Files.

  List<SearchItem> _files() => <SearchItem>[
        for (final DocumentKind kind in listedKinds)
          for (final LibraryEntry entry in _store.library(kind)) _byKey[entry.key] = _file(entry),
      ];

  SearchItem _file(LibraryEntry entry) {
    final AnimusDocument? document = _store.document(entry.kind, entry.id);
    final bool talk = entry.kind == DocumentKind.behavior && isConversation(_editor, entry);
    final String noun = talk ? 'conversation' : kindNoun(entry.kind);
    final String fact = entry.kind == DocumentKind.npc ? _folder(entry.id) : _fact(entry, conversations: talk);
    final String kind = capital(noun);
    return SearchItem(
      SearchPart.files,
      entry.name,
      () => _actions.open(entry.kind, entry.id),
      note: fact.isEmpty ? kind : '$kind, $fact',
      keywords: <String>[entry.id, entry.kind.wireName, 'open'],
      content: document == null ? const <String>[] : _items[document] ??= itemSearchTerms(itemMentions(document.json)),
      about: entry,
    );
  }

  static final Expando<List<String>> _items = Expando<List<String>>('items of a file');

  static String _folder(String id) => id.contains('/') ? id.substring(0, id.lastIndexOf('/')) : '';

  String _fact(LibraryEntry entry, {required bool conversations}) {
    final ListSpec? spec = specOf((kind: entry.kind, conversations: conversations));
    return spec == null ? '' : spec.note(_editor, entry);
  }

  SearchItem? _problems() {
    final int count = _store.libraryAttention().where((LibraryEntry each) => each.problems > 0).length;
    return count == 0 ? null : SearchItem(SearchPart.actions, '${countOf(count, 'file')} ${count == 1 ? 'has' : 'have'} problems', _actions.overview, about: ArcaneIcon.triangleAlert);
  }

  // Settings.

  /// The settings of the open file, and those of the NPC that was open last.
  List<SearchItem> _settings() {
    final DocumentRoute? open = _editor.place == Place.file ? _editor.file : null;
    final List<(DocumentKind, String)> files = <(DocumentKind, String)>[
      if (open != null) (open.kind, open.documentId),
      if (open?.kind != DocumentKind.npc)
        if (_lastNpc case final String npc) (DocumentKind.npc, npc),
    ];
    return <SearchItem>[
      for (final (DocumentKind kind, String id) in files) ..._settingsOf(kind, id, named: open == null || kind != open.kind || id != open.documentId),
    ];
  }

  String? get _lastNpc {
    for (final String key in _editor.view.recent) {
      if (key.startsWith('npc:') && _store.libraryEntry(DocumentKind.npc, key.substring(4)) != null) return key.substring(4);
    }
    return _store.library(DocumentKind.npc).firstOrNull?.id;
  }

  Iterable<SearchItem> _settingsOf(DocumentKind kind, String id, {required bool named}) sync* {
    final FileEditor editor = _editor.editorOf(kind);
    if (editor.settings.isEmpty) return;
    final AnimusDocument? document = _store.document(kind, id);
    final Map<String, String> tabs = <String, String>{
      if (document != null)
        for (final FileTab tab in editor.tabs(FileContext(editor: _editor, document: document, report: _editor.reports.of(document), settings: editor.settings, advanced: true))) tab.slug: tab.label,
    };
    final String? owner = named ? _actions.nameOf(kind, id) : null;
    for (final SettingEntry entry in editor.settings) {
      // A group is often called as its tab or as its only setting.
      final Set<String> place = <String>{?tabs[entry.tab], entry.group}..remove(entry.label);
      yield SearchItem(
        SearchPart.settings,
        entry.label,
        () => _actions.openAt(kind, id, placeOf(entry, document?.json)),
        note: place.join(', '),
        owner: owner,
        keywords: <String>[...entry.words, entry.path],
        about: ArcaneIcon.slidersHorizontal,
      );
    }
  }

  // Actions.

  List<SearchItem> _commands() {
    final bool inside = _editor.inWorkspace, advanced = _editor.advanced;
    final bool server = inside && ServerHub.isServerWorkspace(_store.workspace!.id);
    return <SearchItem>[
      if (inside) ...<SearchItem>[
        _act('Go to NPCs', ArcaneIcon.users, _actions.focusCast, keys: PageKey.npcs.keys),
        for (final (String _, List<LibraryRowKind> rows) in libraryGroups)
          for (final LibraryRowKind row in rows)
            if (kindShown(row.kind, _editor.view.mode)) _act('Go to ${libraryLabel(row)}', kindIcon(row.kind, conversation: row.conversations), () => _list(row)),
        _act('Go to Server', ArcaneIcon.server, _actions.showServer, words: const <String>['review', 'compare', 'conflicts', 'apply']),
        _act('Go to Overview', ArcaneIcon.layoutDashboard, _actions.overview, words: const <String>['problems', 'plugins', 'connection']),
        _act('New file', ArcaneIcon.plus, _actions.newFile, keys: PageKey.newFile.keys, words: const <String>['create', 'add']),
        if (_store.canUndo) _act('Undo: ${capital(_store.undoLabel ?? '')}', ArcaneIcon.undo2, () => unawaited(_actions.undo()), keys: PageKey.undo.keys, words: const <String>['revert']),
        if (_store.canRedo) _act('Redo: ${capital(_store.redoLabel ?? '')}', ArcaneIcon.redo2, () => unawaited(_actions.redo()), keys: PageKey.redo.keys),
        if (server && _editor.session!.drafts.isNotEmpty) _act('Apply changes', ArcaneIcon.upload, () => unawaited(_actions.apply()), keys: PageKey.save.keys, words: const <String>['save', 'upload', 'send']),
        _act('Export zip', ArcaneIcon.download, () => unawaited(_actions.exportZip()), words: const <String>['download', 'backup']),
        if (advanced) ...<SearchItem>[
          _act('Export Gloss bundle', ArcaneIcon.fileOutput, () => unawaited(_actions.exportGloss()), words: const <String>['download']),
          _act('Import Gloss bundle', ArcaneIcon.fileInput, () => unawaited(_actions.importGloss())),
          _act('Import .bbmodel', ArcaneIcon.box, () => unawaited(_actions.importModel()), words: const <String>['blockbench', 'model', 'rig']),
        ],
      ],
      for (final ContinueRow row in continueRows(_editor.hub.servers, _store.workspaces))
        if (!row.orphan && !(inside && (row.workspace?.id ?? ServerHub.workspaceIdOf(row.server!.id)) == _store.workspace!.id))
          _act('Switch to ${row.name}', row.isServer ? ArcaneIcon.server : ArcaneIcon.folder, () => row.isServer ? _actions.openServer(row.server!) : _actions.openWorkspace(row.workspace!.id), words: const <String>['open', 'workspace']),
      _act('All workspaces', ArcaneIcon.house, () => _editor.go(const HomeRoute()), words: const <String>['home', 'start']),
      _act('Pair a server', ArcaneIcon.link, () => _editor.go(const PairRoute()), words: const <String>['connect']),
      _act('Import', ArcaneIcon.fileInput, () => _editor.go(CitizensRoute(workspaceId: inside ? _store.workspace!.id : null)), words: const <String>['citizens', 'shopkeepers', 'denizen', 'plugins']),
      _act('Open folder', ArcaneIcon.folderOpen, () => unawaited(_actions.openFolder()), words: const <String>['plugins/animus']),
      _act('Open zip', ArcaneIcon.archive, () => unawaited(_actions.openZip())),
      _act(advanced ? 'Switch to Simple' : 'Switch to Advanced', ArcaneIcon.slidersHorizontal, () => _editor.view.setMode(advanced ? EditorMode.simple : EditorMode.advanced), words: const <String>['mode', 'simple', 'advanced', 'settings']),
      for (final ThemeChoice each in ThemeChoice.values)
        if (each != _editor.view.theme)
          _act(each == ThemeChoice.system ? 'Match the theme of the system' : '${each.label} theme', each == ThemeChoice.dark ? ArcaneIcon.moon : ArcaneIcon.sun, () => _editor.view.setTheme(each), words: const <String>['theme', 'colors', 'settings']),
      _act('Keyboard shortcuts', ArcaneIcon.keyboard, () => _editor.view.change(() => _editor.view.shortcuts = true), keys: PageKey.shortcuts.keys, words: const <String>['keys', 'help', 'settings']),
    ];
  }

  SearchItem _act(String label, IconData icon, void Function() run, {String? keys, List<String> words = const <String>[]}) => SearchItem(SearchPart.actions, label, run, keys: keys, keywords: words, about: icon);

  /// The presets and the server behaviors are one file each, which opens.
  void _list(LibraryRowKind row) {
    if (singleFiles.contains(row.kind)) {
      if (_store.library(row.kind).firstOrNull case final LibraryEntry entry) {
        _actions.open(entry.kind, entry.id);
        return;
      }
    }
    _actions.showSide(SideTab.library, list: singleFiles.contains(row.kind) ? null : row);
  }
}
