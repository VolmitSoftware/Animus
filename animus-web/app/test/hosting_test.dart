import 'dart:convert';
import 'dart:io';

import 'package:test/test.dart';

final Map<String, Object?> _hosting =
    (jsonDecode(File('../firebase.json').readAsStringSync()) as Map<String, Object?>)['hosting']! as Map<String, Object?>;

/// The paths a rule covers: one file, everything below a folder, or the files
/// that begin alike.
bool _covers(String source, String path) => source.endsWith('*') ? path.startsWith(source.replaceAll('*', '')) : source == path;

/// `(source, value)` of every rule that sets [header], without the one for all paths.
List<(String, String)> _rules(String header) => <(String, String)>[
      for (final Object? rule in _hosting['headers']! as List<Object?>)
        if (rule case {'source': final String source, 'headers': final List<Object?> headers})
          for (final Object? entry in headers)
            if (entry case {'key': final String key, 'value': final String value} when key == header) (source, value),
    ];

void main() {
  test('should give every file of the page exactly one cache rule', () {
    final Directory page = Directory('../web/web');
    final List<String> paths = <String>[
      '/',
      '/main.client.dart.js',
      '/main.client.dart.js_1.part.js',
      '/packages/arcane_ui_jaspr/fonts/lucide.woff2',
      '/assets/mc/26.4.1/pack.json',
      for (final FileSystemEntity file in page.listSync(recursive: true))
        if (file is File && !file.path.endsWith('.dart') && !file.path.contains('/.')) file.path.substring(page.path.length),
    ];
    final List<(String, String)> rules = _rules('Cache-Control');
    for (final String path in paths) {
      expect(rules.where(((String, String) rule) => _covers(rule.$1, path)), hasLength(1), reason: path);
    }
  });

  test('should allow only scripts and a base address of the site itself', () {
    final (String source, String policy) = _rules('Content-Security-Policy').single;
    expect(source, '**');
    expect(policy, contains("script-src 'self';"));
    expect(policy, endsWith("base-uri 'self'"));
    final String page = File('../web/web/index.html').readAsStringSync();
    expect(RegExp(r'<script(?![^>]*\ssrc=)').hasMatch(page), isFalse, reason: 'the policy blocks inline scripts');
  });
}
