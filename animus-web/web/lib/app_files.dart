import 'dart:js_interop';
import 'dart:typed_data';

import 'package:animus_editor/host/app_files.dart';
import 'package:web/web.dart' as web;

/// Null when the site does not have the file.
@JS('appFile')
external JSPromise<JSUint8Array?> _file(JSString path);

/// Files next to the page. They come over the network, or through script tags
/// when the page was opened from disk (`web/app_files.js`).
class BrowserFiles extends AppFiles {
  const BrowserFiles();

  static bool get fromDisk => web.window.location.protocol == 'file:';

  @override
  Future<Uint8List> read(String path) async {
    final JSUint8Array? bytes;
    try {
      bytes = await _file(path.toJS).toDart;
    } on Object {
      throw AppFileFailure(path, missing: false);
    }
    if (bytes == null) throw AppFileFailure(path, missing: true);
    return bytes.toDart;
  }
}
