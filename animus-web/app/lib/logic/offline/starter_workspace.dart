/// The starter workspace: the repository's example packs, embedded at build
/// time by tool/embed_starter_packs.dart, as data-folder files.
library;

import 'dart:convert';
import 'dart:typed_data';

import '../../config/starter_packs.g.dart';

/// Every example-pack file by data-folder path.
Map<String, Uint8List> starterWorkspaceFiles() => <String, Uint8List>{
      for (final MapEntry<String, String> file in starterPackFiles.entries) file.key: Uint8List.fromList(utf8.encode(file.value)),
    };
