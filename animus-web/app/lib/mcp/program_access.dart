import 'dart:async';

import 'package:arcane_ui/arcane_ui.dart';
import 'package:mcp_link/panel.dart';

import '../config/docs_links.dart';
import '../frame/editor_scope.dart';
import 'animus_mcp.dart';

/// The mark in the footer, and the panel behind it.
class ProgramAccess extends StatelessWidget {
  const ProgramAccess({super.key});

  @override
  Widget build(BuildContext context) {
    final AnimusMcp mcp = EditorScope.of(context).mcp;
    return McpMark(link: mcp.link, guide: Docs.mcp.url, onDownload: () => unawaited(mcp.download()), onCopy: mcp.copy);
  }
}
