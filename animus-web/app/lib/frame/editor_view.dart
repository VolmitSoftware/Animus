import 'package:arcane_ui/workbench.dart';

import '../logic/page/editor_mode.dart';
import '../logic/page/recent.dart';
import '../logic/theme_choice.dart';
import '../model/animus_document.dart';
import '../model/document_kind.dart';
import '../services/server/server_profiles.dart' show KeyValueStore;
import 'file/list_ids.dart';

/// What the side column shows.
enum SideTab {
  npcs('NPCs'),
  library('Library'),
  server('Server');

  const SideTab(this.label);

  final String label;
}

enum ThemeChoice {
  system('Match system'),
  light('Light'),
  dark('Dark');

  const ThemeChoice(this.label);

  final String label;
}

/// One list of the Library: a kind, or the conversations among the behaviors.
typedef LibraryList = ({DocumentKind kind, bool conversations});

/// What the New dialog starts with.
final class NewFile {
  const NewFile({this.kind, this.conversation = false, this.folder, this.name, this.copyOf, this.onCreated});

  final DocumentKind? kind;
  final bool conversation;
  final String? folder, name;

  /// The file that is duplicated.
  final AnimusDocument? copyOf;

  /// Takes the new file in place of opening it, such as a picker does.
  final void Function(DocumentKind kind, String id)? onCreated;
}

/// How one list stands. It stays while the workspace is open.
final class ListState {
  String query = '';
  String? sort;
  final Set<String> filters = <String>{};

  /// The chosen value of each further choice, such as `folder` or `body`.
  final Map<String, String> choices = <String, String>{};

  /// An NPC shows with any of them.
  final Set<String> tags = <String>{};
  final Set<String> closedFolders = <String>{};
  final WorkListPlace place = WorkListPlace();

  bool get filtered => filters.isNotEmpty || choices.isNotEmpty || tags.isNotEmpty;

  void clear() {
    query = '';
    filters.clear();
    choices.clear();
    tags.clear();
  }

  /// Everything a list has to follow, for the inputs of a part.
  Object get stamp => Object.hash(query, sort, Object.hashAllUnordered(filters), Object.hashAllUnordered(choices.entries.map((MapEntry<String, String> each) => Object.hash(each.key, each.value))), Object.hashAllUnordered(tags), Object.hashAllUnordered(closedFolders));
}

/// How one file stands: its groups, the search over it, what it shows of
/// Advanced. It stays while the page is open.
final class FileState {
  /// Groups and rows that somebody opened or closed, by id.
  final Map<String, bool> open = <String, bool>{};
  String find = '';

  /// Only the settings that have a value.
  bool onlySet = false;

  /// Simple shows the advanced settings of this file.
  bool showsAdvanced = false;

  /// Pages of long lists, by the path of the list.
  final Map<String, int> pages = <String, int>{};

  /// How far each tab was scrolled, by its slug.
  final Map<String, double> scrolled = <String, double>{};

  final ListIds lists = ListIds();

  /// The path of the setting whose row has the focus.
  String? focused;
}

/// How the editor looks for the person in front of it: mode, theme, panes,
/// open tabs and filters. Only what the storage keys name outlives the page.
final class EditorView {
  EditorView(this._settings, this._changed)
      : mode = parseMode(_settings.read(modeStorageKey)),
        theme = switch (_settings.read(themeKey)) {
          'light' => ThemeChoice.light,
          'dark' => ThemeChoice.dark,
          _ => ThemeChoice.system,
        };

  final KeyValueStore _settings;
  final void Function() _changed;

  EditorMode mode;
  ThemeChoice theme;
  bool get advanced => mode == EditorMode.advanced;

  SideTab side = SideTab.npcs;

  /// The list that the Library shows, or null for its kinds.
  LibraryList? list;
  bool sideOpen = true, dockOpen = true;

  /// The panes where they lie over the page.
  bool sideDrawer = false, dockDrawer = false;

  /// The dock tab and the form tab somebody picked, by kind.
  final Map<DocumentKind, String> dockTabs = <DocumentKind, String>{}, fileTabs = <DocumentKind, String>{};

  /// What the next apply says about itself in the history of the server.
  String changeNote = '';

  /// The NPCs picked in the list. From two on the middle shows them together.
  Set<String> picked = <String>{};

  /// A phone shows the picked NPCs in place of their list.
  bool showsPicked = false;
  NewFile? newFile;

  /// The list of the NPCs takes the focus as soon as it shows.
  bool focusesCast = false;
  bool searching = false, shortcuts = false;

  /// Reminders put aside for this visit.
  final Set<String> putAside = <String>{};

  /// Opens a conversion that waits; null when none does.
  void Function()? openImport;

  /// Why the last picked folder or zip opened nothing.
  String? nothingOpened;

  /// How many files of a picked folder or zip were read so far; null while
  /// none is opened.
  int? reading;

  final Map<String, ListState> _lists = <String, ListState>{};
  final Map<String, FileState> _files = <String, FileState>{};
  String? _workspaceId;

  /// `kind:id` of the files opened last, the newest first.
  List<String> recent = const <String>[];

  /// The state of the list [id], such as `npc` or `shop`.
  ListState listState(String id) => _lists[id] ??= ListState();

  /// The state of the file with [key], which is its `kind:id`.
  FileState fileState(String key) => _files[key] ??= FileState();

  /// Changes something here and tells everyone who reads it.
  void change(void Function() edit) {
    edit();
    _changed();
  }

  void setMode(EditorMode next) => change(() {
        mode = next;
        _settings.write(modeStorageKey, next.name);
      });

  void setTheme(ThemeChoice next) => change(() {
        theme = next;
        next == ThemeChoice.system ? _settings.remove(themeKey) : _settings.write(themeKey, next.name);
      });

  /// Another workspace starts with lists and files of its own.
  void enter(String? workspaceId) {
    if (workspaceId == _workspaceId) return;
    _workspaceId = workspaceId;
    _lists.clear();
    _files.clear();
    side = SideTab.npcs;
    list = null;
    changeNote = '';
    picked = <String>{};
    showsPicked = false;
    recent = workspaceId == null ? const <String>[] : decodeRecent(_settings.read(recentStorageKey(workspaceId)));
  }

  void remember(String key) {
    final String? workspaceId = _workspaceId;
    if (workspaceId == null || recent.firstOrNull == key) return;
    recent = pushRecent(recent, key);
    _settings.write(recentStorageKey(workspaceId), encodeRecent(recent));
  }
}
