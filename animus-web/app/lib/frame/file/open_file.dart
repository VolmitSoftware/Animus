import '../../logic/change_sets.dart' show DraftState;
import '../../logic/page/setting_index.dart';
import '../../model/animus_document.dart';
import '../../state/editor_store.dart' show StoreLibrary;
import '../../state/library.dart';
import '../../state/workspace_route.dart';
import '../editor_scope.dart';
import '../editor_view.dart';
import '../same.dart';
import 'file_editor.dart';
import 'file_report.dart';

/// The open file for the header, the form, the dock and the footer. All of
/// them get the same [FileContext] until something in it moves.
final class OpenFile {
  /// [of] gives the file for a place beside the middle of the page.
  OpenFile(this._editor, {this._of});

  final Editor _editor;
  final DocumentRoute? Function()? _of;

  DocumentRoute? get _route => _of == null ? _editor.file : _of();

  Object? _inputs;
  FileContext? _kept;

  /// Null while no file is open, and while its text is not here.
  FileContext? get context {
    final DocumentRoute? route = _route;
    if (route == null) return null;
    final AnimusDocument? document = _editor.store.shown(route.kind, route.documentId);
    if (document == null) return null;
    final FileReport report = _editor.reports.of(document);
    final FileState state = _editor.view.fileState('${route.kind.wireName}:${route.documentId}');
    final bool advanced = _editor.advanced || state.showsAdvanced;
    final Object inputs = (identityHashCode(document), identityHashCode(report), advanced, _editor.phone, state.find, state.onlySet, _tabOf(route), identityHashCode(_editor.names.schemas));
    if (inputs == _inputs) return _kept;
    _inputs = inputs;
    final FileEditor editor = _editor.editorOf(route.kind);
    final FoundSettings? found = _found(editor, state, document);
    final FileContext plain = FileContext(editor: _editor, document: document, report: report, settings: editor.settings, advanced: advanced, phone: _editor.phone, found: found);
    final FileTab? tab = _pick(formTabs(plain), _tabOf(route));
    return _kept = tab == null ? plain : plain.onTab(tab);
  }

  /// The address names a file that is not there, or that is deleted here. One
  /// that is still on its way is not absent.
  bool get isAbsent {
    final DocumentRoute? route = _route;
    if (route == null || _editor.store.shown(route.kind, route.documentId) != null) return false;
    final LibraryEntry? entry = _editor.store.libraryEntry(route.kind, route.documentId);
    return entry == null ? _editor.session?.catalogLoaded ?? true : entry.draft == DraftState.deleted || _editor.session == null;
  }

  /// What Find a setting asks for, or null while it rests.
  FoundSettings? _found(FileEditor editor, FileState state, AnimusDocument document) {
    if (editor.settings.isEmpty || (state.find.trim().isEmpty && !state.onlySet)) return null;
    final List<SettingEntry> named = state.find.trim().isEmpty ? editor.settings : findSettings(editor.settings, state.find);
    return FoundSettings(state.onlySet ? <SettingEntry>[for (final SettingEntry each in named) if (isSet(each, document.json)) each] : named, onlySet: state.onlySet);
  }

  /// `?view=conversation` of old links is a tab of a behavior.
  String? _tabOf(DocumentRoute route) =>
      route.tab ?? (route.view == ViewMode.conversation ? 'conversation' : (_editor.phone ? null : _editor.view.fileTabs[route.kind]));

  static FileTab? _pick(List<FileTab> tabs, String? slug) => tabs.where((FileTab each) => each.slug == slug).firstOrNull ?? tabs.firstOrNull;
}

/// The tabs of the form that show now: Advanced ones too when the mode or
/// "Show" on the file asks for them.
List<FileTab> formTabs(FileContext file) => <FileTab>[
      for (final FileTab tab in file.editor.editorOf(file.kind).tabs(file))
        if (!tab.advanced || file.advanced) tab,
    ];

/// The tabs of the dock with Problems at the end.
List<DockTab> dockTabs(FileContext file) => <DockTab>[...file.editor.editorOf(file.kind).dock(file), problemsTab];

/// Why tabs of the dock rest. Another file can change it: an NPC that starts
/// to walk the open route.
Same dockRests(FileContext file) => Same(<Object?>[for (final DockTab tab in file.editor.editorOf(file.kind).dock(file)) tab.disabledBecause]);

/// What the row of tabs over a file shows on a phone: the form and the dock
/// in one row.
typedef PhoneTab = ({FileTab? form, DockTab? dock});

List<PhoneTab> phoneTabs(FileContext file) {
  final List<DockTab> dock = dockTabs(file);
  final List<PhoneTab> form = <PhoneTab>[for (final FileTab tab in formTabs(file)) (form: tab, dock: null)];
  return <PhoneTab>[
    for (final DockTab tab in dock) if (tab.leads) (form: null, dock: tab),
    ...form,
    for (final DockTab tab in dock) if (!tab.leads) (form: null, dock: tab),
  ];
}

/// The dock tab a phone shows in the middle, or null while it shows a form.
String? phoneDock(FileContext file) {
  final DocumentRoute? route = file.editor.file;
  if (!file.phone || route == null) return null;
  final List<PhoneTab> tabs = phoneTabs(file);
  final PhoneTab? named = tabs.where((PhoneTab tab) => (tab.form?.slug ?? tab.dock!.id) == _asked(route)).firstOrNull;
  return (named ?? tabs.first).dock?.id;
}

/// `?view=preview` of old links is the first tab of the dock.
String? _asked(DocumentRoute route) => route.view == ViewMode.preview && route.tab == null ? 'preview' : route.tab;

/// The dock tab that shows beside a file.
DockTab dockTabOf(FileContext file) {
  final List<DockTab> tabs = dockTabs(file);
  final String? picked = file.editor.view.dockTabs[file.kind];
  return tabs.where((DockTab tab) => tab.id == picked && tab.disabledBecause == null).firstOrNull ?? tabs.firstWhere((DockTab tab) => tab.disabledBecause == null, orElse: () => tabs.first);
}

/// The tab that holds the row for [path], else the first one.
FileTab? tabAt(FileContext file, String path) {
  final String? slug = entryAt(file.settings, path)?.tab;
  final List<FileTab> tabs = formTabs(file);
  return tabs.where((FileTab tab) => tab.slug == slug).firstOrNull ?? tabs.firstOrNull;
}
