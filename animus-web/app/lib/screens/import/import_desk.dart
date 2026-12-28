import 'dart:async';
import 'dart:typed_data';

import 'package:arcane_ui/arcane_ui.dart' show PageFile, Result;
import 'package:arcane_ui/workbench.dart' show WorkAnswer, WorkQuestion, WorkTone;

import '../../frame/editor_scope.dart';
import '../../host/picked_file.dart';
import '../../logic/citizens/citizens_converter.dart';
import '../../logic/citizens/citizens_review.dart';
import '../../logic/citizens/converted_workspace.dart';
import '../../logic/citizens/denizen_folder.dart';
import '../../logic/conversion.dart';
import '../../logic/data_folder.dart';
import '../../logic/data_folder_export.dart' show serverFolder, zipFiles;
import '../../logic/denizen/denizen_converter.dart';
import '../../logic/import_steps.dart' deferred as importers;
import '../../logic/page/hidden_kinds.dart' show Arrival;
import '../../logic/page/import_plan.dart';
import '../../logic/plural.dart';
import '../../logic/shopkeepers/shopkeepers_converter.dart';
import '../../model/animus_document.dart';
import '../../services/server/server_imports.dart';
import '../../state/editor_store.dart';
import '../../state/live_session.dart';
import '../../state/server_hub.dart';
import '../../state/workspace_repository.dart' show WorkspaceSnapshot;
import '../../state/workspace_route.dart';
import 'import_server.dart';
import 'import_words.dart';

/// Takes an unzipped bundle in on the server.
const String importCommand = '/animus import citizens';

/// A chosen file.
typedef SourceFile = ({String name, Uint8List bytes});

/// The import of files from other plugins: what is chosen, what was made of
/// it, and which step shows. It stays while the page is open, so that a look
/// at a workspace loses nothing.
final class ImportDesk {
  ImportDesk._(this._editor);

  static final Expando<ImportDesk> _desks = Expando<ImportDesk>('import desk');

  static ImportDesk of(Editor editor) => _desks[editor] ??= ImportDesk._(editor);

  final Editor _editor;

  /// Grows with every change here, for the parts that follow the desk.
  int revision = 0;

  ImportSource source = ImportSource.citizens;
  int step = 0;

  /// Somebody chose [source].
  bool chosen = false;

  // What is chosen.
  SourceFile? citizens, shopSave, shopConfig;
  List<SourceFile> traders = const <SourceFile>[];
  List<String> tradersSkipped = const <String>[];
  String? denizenName;
  DenizenFolder? denizen;
  String worlds = '';

  // What was made of it.
  CitizensPreview? _citizens;
  CitizensReview? _citizensReview;
  Map<String, String> _names = const <String, String>{};
  ShopkeepersPreview? _shops;
  bool _linked = false;
  DenizenPreview? _denizen;

  /// What runs, how far it is, and why the last run ended without a result.
  String? busy, failure;
  (int, int)? progress;
  bool _stopped = false;

  /// A conversion that nobody opened yet.
  bool unopened = false;

  late final ServerImport server = ServerImport(_editor.hub, _changed);

  void _changed() {
    revision++;
    _editor.changed();
  }

  void _change(void Function() edit) {
    edit();
    _changed();
  }

  // Steps.

  bool get paired => _editor.hub.servers.isNotEmpty;

  bool ready(ImportSource source) => sourceReady(source, canImport: paired && server.anyAllowed);

  /// The last step that can show.
  int get last {
    if (!ready(source)) return 0;
    if (source.onServer) {
      return switch (server.review?.state ?? 'none') {
        'none' => 1,
        'applied' => 3,
        _ => 2,
      };
    }
    return facts(source) == null ? 1 : 3;
  }

  void goTo(int next) {
    _change(() {
      step = next.clamp(0, last);
      failure = null;
    });
    if (step == 1 && source.onServer) server.connect();
  }

  void choose(ImportSource next) => _change(() {
        source = next;
        chosen = true;
        failure = null;
        server
          ..failure = null
          ..nothing = false;
      });

  // Choosing files.

  static const List<String> yaml = <String>['.yml', '.yaml', 'application/x-yaml', 'text/yaml'];

  static Future<SourceFile> _content(PageFile file) async => (name: file.name, bytes: await file.content());

  /// Runs [take] on what is picked in [window]. A file that cannot be read
  /// says why, and what was chosen before stays.
  Future<void> _picked(Future<Result<List<PageFile>>> window, Future<void> Function(List<PageFile> files) take) async {
    final List<PageFile>? files = (await window).value;
    if (files != null && files.isNotEmpty) await _read(() => take(files));
  }

  Future<void> _read(Future<void> Function() take) async {
    _change(() => failure = null);
    try {
      await take();
    } on FileUnreadable catch (unread) {
      _change(() => failure = '$unread');
    } finally {
      if (busy == 'Reading') {
        _change(() {
          busy = null;
          progress = null;
        });
      }
    }
  }

  Future<void> pickCitizens() => _picked(_editor.computer.pick(accept: yaml), (List<PageFile> files) async => setCitizens(await _content(files.first)));

  void setCitizens(SourceFile? file) => _change(() {
        citizens = file;
        failure = null;
        // Links and scripts were checked against the save that is gone.
        _citizens = null;
        _citizensReview = null;
        _shops = null;
        _denizen = null;
        _facts.clear();
      });

  Future<void> pickShops({required bool config}) => _picked(_editor.computer.pick(accept: yaml), (List<PageFile> files) async => setShops(await _content(files.first), config: config));

  void setShops(SourceFile? file, {required bool config}) => _change(() {
        config ? shopConfig = file : shopSave = file;
        failure = null;
        _shops = null;
        _facts.remove(ImportSource.shopkeepers);
      });

  Future<void> pickTraders() => _picked(_editor.computer.pick(accept: const <String>['.yml', '.yaml', '.dat'], several: true), _setTraders);

  Future<void> _setTraders(List<PageFile> files) async {
    final List<SourceFile> found = <SourceFile>[
      for (final PageFile file in files)
        if (dtlTradersName(file.name) case final String name) (name: name, bytes: await file.content()),
    ];
    _change(() {
      traders = found;
      tradersSkipped = <String>[
        for (final PageFile file in files)
          if (dtlTradersName(file.name) == null) file.name,
      ];
      server.failure = null;
    });
  }

  Future<void> pickDenizen() => _picked(_editor.computer.pickFolder(), _setDenizen);

  Future<void> _setDenizen(List<PageFile> files) async {
    final Map<String, String> texts = <String, String>{};
    _stopped = false;
    _change(() => busy = 'Reading');
    for (final (int at, PageFile file) in files.indexed) {
      if (at % 20 == 0) _change(() => progress = (at, files.length));
      if (_stopped) break;
      texts[file.path] = RegExp(r'\.(dsc|yml|dat)$').hasMatch(file.path) ? await file.text() : '';
    }
    if (_stopped) return;
    _change(() {
      final String first = files.first.path;
      denizenName = first.contains('/') ? first.substring(0, first.indexOf('/')) : first;
      denizen = denizenFolderOf(texts);
      _denizen = null;
      _facts.remove(ImportSource.denizen);
      failure = denizen!.empty ? 'No Denizen scripts or flags in that folder. Choose plugins/Denizen.' : null;
    });
  }

  /// Files that were dropped on the page, each to the place that its name
  /// says.
  Future<void> take(List<PageFile> files) async {
    if (busy != null || server.busy != null || files.isEmpty) return;
    if (files.any((PageFile each) => each.path.endsWith('.dsc') || each.path.contains('scripts/'))) {
      choose(ImportSource.denizen);
      await _read(() => _setDenizen(files));
    } else if (source == ImportSource.dtlTraders && !(files.length == 1 && files.first.name == 'saves.yml')) {
      await _read(() => _setTraders(files));
    } else if (files.where(_isSave).toList() case final List<PageFile> saves when saves.isNotEmpty) {
      await _read(() => _setSaves(saves));
    } else {
      return _editor.toasts.say('${files.length == 1 ? '${files.first.name} is' : 'These files are'} not known here', tone: WorkTone.warning);
    }
    final String? why = failure;
    goTo(1);
    _change(() => failure = why);
  }

  static bool _isSave(PageFile file) => const <String>{'saves.yml', 'save.yml', 'config.yml'}.contains(file.name);

  Future<void> _setSaves(List<PageFile> files) async {
    for (final PageFile file in files) {
      final bool config = file.name == 'config.yml';
      final SourceFile read = await _content(file);
      if (file.name == 'saves.yml') {
        setCitizens(read);
      } else {
        if (source != ImportSource.server) choose(ImportSource.shopkeepers);
        setShops(read, config: config);
      }
    }
  }

  void setWorlds(String next) => _change(() => worlds = next);

  /// Why the world mappings cannot be read, or null.
  String? get worldsProblem {
    try {
      parseWorldMappings(worlds);
      return null;
    } on CitizensImportException catch (refused) {
      return refused.message;
    }
  }

  // Converting.

  /// The files that a server source sends, in the order that the server
  /// needs them.
  List<ImportUpload> get uploads => <ImportUpload>[
        if (citizens != null) ImportUpload(ImportFile.citizens, citizens!.bytes),
        if (source == ImportSource.dtlTraders)
          for (final SourceFile file in traders) ImportUpload(ImportFile.dtltraders, file.bytes, name: file.name),
        if (source == ImportSource.server && shopSave != null) ImportUpload(ImportFile.shopkeepers, shopSave!.bytes),
        if (source == ImportSource.server && shopConfig != null) ImportUpload(ImportFile.shopkeepersConfig, shopConfig!.bytes),
      ];

  List<String> get uploadProblems => <String>[
        if (source.onServer)
          for (final ImportUpload upload in uploads)
            if (uploadProblem(upload, server.path) case final String problem) problem,
      ];

  /// Why Convert cannot run yet, or null.
  String? get waitsFor =>
      convertBlocked(source, citizens: citizens != null, shopSave: shopSave != null, traders: traders.length, denizen: denizen != null && !denizen!.empty, online: server.online, problems: uploadProblems) ??
      (source.onServer && !server.allowed ? 'This pairing cannot import. Pair again.' : null) ??
      (source != ImportSource.shopkeepers && source != ImportSource.denizen ? worldsProblem : null);

  void stop() => _stopped = true;

  Future<void> convert() async {
    if (waitsFor != null || busy != null || server.busy != null) return;
    if (source.onServer) {
      if (await server.convert(uploads, parseWorldMappings(worlds), advanced: _editor.advanced)) goTo(2);
      return;
    }
    _stopped = false;
    _change(() {
      busy = 'Converting';
      progress = null;
      failure = null;
      _facts.remove(source);
    });
    // The page draws the busy state before the file is read in one piece.
    await Future<void>.delayed(const Duration(milliseconds: 16));
    String? refused;
    bool done = false;
    try {
      done = await _convert();
    } on CitizensImportException catch (failed) {
      refused = conversionProblem('Citizens saves.yml', failed.message);
    } on ShopkeepersImportException catch (failed) {
      refused = conversionProblem('Shopkeepers save.yml', failed.message);
    } on DenizenImportException catch (failed) {
      refused = conversionProblem('Denizen folder', failed.message);
    } on DeferredLoadException {
      refused = 'The converter could not be loaded. Reload the page and try again.';
    } on Object {
      refused = conversionProblem(
        switch (source) {
          ImportSource.shopkeepers => 'Shopkeepers save.yml',
          ImportSource.denizen => 'Denizen folder',
          _ => 'Citizens saves.yml',
        },
        source == ImportSource.denizen ? 'The converter could not read the scripts' : 'The converter could not read the file',
      );
    }
    _change(() {
      busy = null;
      progress = null;
      failure = refused;
      if (done) unopened = true;
    });
    if (done) goTo(2);
  }

  Future<bool> _convert() async {
    await importers.loadLibrary();
    switch (source) {
      case ImportSource.citizens:
        final CitizensPreview? preview = await _slices(importers.citizens(citizens!.bytes, parseWorldMappings(worlds)));
        if (preview == null) return false;
        _citizens = preview;
        _citizensReview = CitizensReview.of(preview);
        _names = citizensNames(preview);
      case ImportSource.shopkeepers:
        final ShopkeepersPreview? preview = await _slices(importers.shopkeepers(shopSave!.bytes, config: shopConfig?.bytes, citizens: citizens?.bytes));
        if (preview == null) return false;
        _shops = preview;
        _linked = citizens != null;
      case ImportSource.denizen:
        final DenizenPreview? preview = await _slices(importers.denizen(denizen!.input, citizens: citizens?.bytes));
        if (preview == null) return false;
        _denizen = preview;
      case ImportSource.dtlTraders || ImportSource.server:
        return false;
    }
    return true;
  }

  /// Runs [steps] in parts of a few frames, so that the page can draw and
  /// somebody can stop it. Null when they did.
  Future<T?> _slices<T extends Object>(Iterable<ConversionStep<T>> steps) async {
    final Stopwatch watch = Stopwatch()..start();
    for (final ConversionStep<T> step in steps) {
      if (step.result != null) return step.result;
      if (watch.elapsedMilliseconds < 30) continue;
      _change(() => progress = (step.done, step.total));
      await Future<void>.delayed(Duration.zero);
      if (_stopped) return null;
      watch.reset();
    }
    return null;
  }

  // What it made.

  final Map<ImportSource, (bool, ImportFacts)> _facts = <ImportSource, (bool, ImportFacts)>{};

  /// What the conversion of [source] made in this browser, or null.
  ImportFacts? facts(ImportSource source) {
    final bool advanced = _editor.advanced;
    final (bool, ImportFacts)? kept = _facts[source];
    if (kept != null && kept.$1 == advanced) return kept.$2;
    final ImportFacts? made = switch (source) {
      ImportSource.citizens => _citizensReview == null ? null : citizensFacts(_citizensReview!, _names, advanced: advanced),
      ImportSource.shopkeepers => _shops == null ? null : shopkeepersFacts(_shops!, linked: _linked),
      ImportSource.denizen => _denizen == null ? null : denizenFacts(denizen!, _denizen!),
      _ => null,
    };
    if (made != null) _facts[source] = (advanced, made);
    return made;
  }

  /// The sources that were converted in this browser so far.
  List<(ImportSource, ImportFacts)> get converted => <(ImportSource, ImportFacts)>[
        for (final ImportSource each in ImportSource.values)
          if (facts(each) case final ImportFacts made) (each, made),
      ];

  /// Every line that needs a look, with the source when there are several.
  List<String> get warnings => resultWarnings(<(String, List<String>)>[for (final (ImportSource from, ImportFacts made) in converted) (from.label, <String>[...made.repairs, ...made.notConverted, ...made.warnings])]);

  String get workspaceName => convertedWorkspaceName(citizens: _citizens != null, shops: _shops != null, denizen: _denizen != null);

  Map<String, Uint8List> get _files => convertedWorkspaceFiles(citizens: _citizens, shops: _shops, denizen: _denizen);

  void _opened() {
    unopened = false;
    chosen = false;
    step = 0;
    citizens = shopSave = shopConfig = null;
    traders = const <SourceFile>[];
    tradersSkipped = const <String>[];
    denizen = null;
    denizenName = null;
    worlds = '';
    _citizens = null;
    _citizensReview = null;
    _shops = null;
    _denizen = null;
    _facts.clear();
    _editor.view.openImport = null;
  }

  Future<void> _open(String label, Future<void> Function() work) async {
    if (busy != null) return;
    _change(() => busy = label);
    try {
      await work();
    } on Object catch (failed) {
      _editor.toasts.say('Not opened: $failed', tone: WorkTone.problem);
    }
    _change(() => busy = null);
  }

  /// Makes a workspace of everything that was converted and opens it, or the
  /// page that sends it to a server.
  Future<void> openWorkspace({bool sends = false}) => _open('Opening', () async {
        final WorkspaceSnapshot made = await _editor.store.openFiles(workspaceName, _files);
        _opened();
        _editor.actions.opened(made, Arrival.imported);
        if (sends) _editor.go(SyncRoute(made.id));
      });

  /// Puts everything that was converted into the open workspace. Files with
  /// the same id are replaced, and one Undo brings them back.
  Future<void> intoWorkspace() => _open('Adding', () async {
        final EditorStore store = _editor.store;
        final DataFolderResult read = openDataFolder(_files, store.schemas);
        final List<DocumentRef> there = <DocumentRef>[
          for (final AnimusDocument each in read.documents)
            if (store.libraryEntry(each.kind, each.id) != null) DocumentRef(each.kind, each.id),
        ];
        // A file of the server can only be replaced once it is here.
        final Set<String> missing = there.isEmpty ? const <String>{} : <String>{...?(await _editor.session?.ensureLoaded(there))?.failed};
        final List<AnimusDocument> files = <AnimusDocument>[
          for (final AnimusDocument each in read.documents)
            if (!missing.contains(DocumentRef(each.kind, each.id).key)) each,
        ];
        await store.commit(
          documents: <DocumentChange>[for (final AnimusDocument each in files) DocumentChange(each.kind, each.id, each.source, path: each.path)],
          resources: read.resources,
          label: 'import from ${joinWords(<String>[for (final (ImportSource from, ImportFacts _) in converted) from.label])}',
        );
        final int replaced = there.length - missing.length;
        final String id = store.workspace!.id;
        _opened();
        _editor.go(WorkspaceRoute(id));
        _editor.toasts.undoable(<String>['Imported ${countOf(files.length, 'file')}', if (replaced > 0) '$replaced replaced', if (missing.isNotEmpty) '${missing.length} left out'].join(', '));
      });

  Future<void> export() async {
    final String name = '${workspaceName.toLowerCase().replaceAll(RegExp('[^a-z0-9]+'), '-')}.zip';
    final Map<String, Uint8List> files = _files;
    await _editor.computer.save(name, zipFiles(<String, Uint8List>{
      for (final MapEntry<String, Uint8List> file in files.entries)
        if (locateDocument(file.key) != null) file.key: file.value,
    }), type: 'application/zip');
    _editor.toasts.say('Saved $name. Unzip over $serverFolder', tone: WorkTone.success);
  }

  /// The converted files of one source with their reports, for a server that
  /// is not paired.
  Future<void> bundle(ImportSource source) async {
    final (String id, Uint8List zip) = switch (source) {
      ImportSource.shopkeepers => (_shops!.id, shopkeepersBundleZip(_shops!)),
      ImportSource.denizen => (_denizen!.id, denizenBundleZip(_denizen!)),
      _ => (_citizens!.id, citizensBundleZip(_citizens!)),
    };
    final String name = 'animus-${source.name}-import-${id.substring(0, 12)}.zip';
    await _editor.computer.save(name, zip, type: 'application/zip');
    _editor.toasts.say('Saved $name. Unzip into $serverFolder', tone: WorkTone.success, act: 'Copy command', onAct: () => unawaited(_editor.actions.copyText(importCommand, 'Copied $importCommand')));
  }

  Future<void> copyWarnings() => _editor.actions.copyText(warnings.join('\n'), 'Copied ${countOf(warnings.length, 'warning')}');

  // The server.

  /// Asks what the last import of the server was, and shows it.
  Future<void> check() async {
    if (await server.check()) goTo(server.review?.state == 'applied' ? 3 : 2);
  }

  Future<void> install() async {
    final ImportReview? review = server.review;
    if (review == null) return;
    final WorkAnswer answer = await _editor.questions.ask(WorkQuestion(
      'Install this import on ${server.server?.name ?? 'the server'}?',
      text: '${serverCountsLine(review)}. The NPCs spawn as they were.${review.commandNamespaces.isEmpty ? '' : ' Commands from ${joinWords(review.commandNamespaces)} are allowed.'}',
      main: 'Install',
    ));
    if (answer == WorkAnswer.main && await server.install()) goTo(3);
  }

  Future<void> undoOnServer() async {
    final WorkAnswer answer = await _editor.questions.ask(const WorkQuestion('Undo this import on the server?', text: 'Its NPCs, shops and behaviors are removed.', main: 'Undo on the server', destructive: true));
    if (answer == WorkAnswer.main && await server.undo()) goTo(2);
  }

  /// Changes what the server is told about the import.
  void editServer(void Function() edit) => _change(edit);

  void openServer() {
    final String? id = server.server?.id;
    if (id != null) _editor.actions.openWorkspace(ServerHub.workspaceIdOf(id));
  }
}
