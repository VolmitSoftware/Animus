import 'dart:convert';
import 'dart:io';

import 'package:animus_editor/mcp/surface.dart';
import 'package:animus_editor/model/document_kind.dart';
import 'package:mcp_link/mcp_link.dart';
import 'package:test/test.dart';

import '../../../mcp_link/tool/build.dart';

void main() {
  test('should have the version of the package', () {
    final String version = RegExp(r'^version: (\S+)$', multiLine: true).firstMatch(File('pubspec.yaml').readAsStringSync())![1]!;
    expect(animusSurface.version, version);
  });

  test('should put exactly these tools into the program', () {
    final String program = programOf(animusSurface);
    const String start = 'const SURFACE = ';
    final int from = program.indexOf(start) + start.length;
    final Object? held = jsonDecode(program.substring(from, program.indexOf('\n};', from) + 2));
    expect(held, jsonDecode(jsonEncode(animusSurface)));
  });

  test('should know every kind of file', () {
    expect(kindNames, <String>[for (final DocumentKind each in DocumentKind.values) each.wireName]);
  });

  test('should ask for the editing only where something changes', () {
    expect(
      <String>[for (final McpTool tool in animusSurface.tools) if (tool.edits) tool.name],
      <String>['open', 'edit', 'create', 'rename', 'delete', 'undo', 'redo'],
    );
  });
}
