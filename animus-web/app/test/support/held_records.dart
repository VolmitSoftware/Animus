import 'dart:async';

import 'package:animus_editor/state/workspace_records.dart';

/// Records whose writes wait until [let] lets one through.
class HeldRecords implements WorkspaceRecords {
  HeldRecords(this.of);

  final WorkspaceRecords of;
  final List<Completer<void>> _held = <Completer<void>>[];

  void let() => _held.removeAt(0).complete();

  void letAll() {
    while (_held.isNotEmpty) {
      let();
    }
  }

  @override
  Future<void> write(String id, int expected, RecordWrite write) async {
    final Completer<void> gate = Completer<void>();
    _held.add(gate);
    await gate.future;
    await of.write(id, expected, write);
  }

  @override
  Future<List<Map<String, Object?>>> headers() => of.headers();
  @override
  Future<StoredWorkspace?> read(String id) => of.read(id);
  @override
  Future<StoredWorkspace?> readSome(String id, Iterable<String> keys, {bool resources = false}) => of.readSome(id, keys, resources: resources);
  @override
  Future<void> remove(String id) => of.remove(id);
  @override
  Future<List<Map<String, Object?>>> history(String id, HistoryStack stack) => of.history(id, stack);
  @override
  Future<void> pushHistory(String id, HistoryStack stack, Map<String, Object?> step, int limit) => of.pushHistory(id, stack, step, limit);
  @override
  Future<void> replaceTop(String id, HistoryStack stack, Map<String, Object?> step) => of.replaceTop(id, stack, step);
  @override
  Future<void> popHistory(String id, HistoryStack stack) => of.popHistory(id, stack);
  @override
  Future<void> clearHistory(String id, HistoryStack stack) => of.clearHistory(id, stack);
}
