import 'dart:convert';
import 'dart:io';

import 'package:animus_editor/logic/gui/gui_catalog.dart';
import 'package:animus_editor/logic/gui/gui_json.dart';
import 'package:animus_editor/logic/gui/gui_layout.dart';
import 'package:animus_editor/logic/gui/gui_templates.dart';
import 'package:animus_editor/logic/gui/gui_validation.dart';
import 'package:animus_editor/logic/shared_schemas.dart';
import 'package:animus_editor/model/animus_document.dart';
import 'package:animus_editor/model/document_kind.dart';
import 'package:test/test.dart';

import 'fixtures.dart';

/// schema/fixtures/gui/editor-defaults.json: what the GUI editors write when
/// something is created, which core's GuiDefaultsContractTest parses.
const String _fixture = 'gui/editor-defaults.json';

const JsonMap _addedKey = <String, Object?>{
  'type': 'decoration',
  'icon': <String, Object?>{'type': 'item', 'item': 'minecraft:stone'},
};

JsonMap _entry(String name, DocumentKind kind, String id, JsonMap document) =>
    <String, Object?>{'name': name, 'kind': kind.wireName, 'id': id, 'document': document};

JsonMap _inventory() => newDocument(DocumentKind.inventory, 'examples:menu');

List<JsonMap> _documents() {
  final JsonMap unmasked = _inventory()..remove('mask');
  return <JsonMap>[
    for (final DocumentKind kind in <DocumentKind>[DocumentKind.inventory, DocumentKind.menu, DocumentKind.hologram, DocumentKind.textAnimation, DocumentKind.shop])
      _entry('new ${kind.wireName}', kind, 'examples:new', newDocument(kind, 'examples:new')),
    _entry('chest components', DocumentKind.inventory, 'examples:components', <String, Object?>{
      ..._inventory(),
      'slots': <String, Object?>{
        for (int index = 0; index < chestComponentTypes.length; index++) '${9 + index}': convertComponent(_addedKey, chestComponentTypes[index], chest: true),
      },
    }),
    _entry('chest actions', DocumentKind.inventory, 'examples:actions', <String, Object?>{
      ..._inventory(),
      'slots': <String, Object?>{
        '13': <String, Object?>{
          'type': 'button',
          'icon': <String, Object?>{'type': 'item', 'item': 'minecraft:stone'},
          'actions': <Object?>[for (final String type in <String>[...GuiActionLists.instance.supported, ...GuiActionLists.instance.animus]) newAction(type)],
        },
      },
      'actions': <String, Object?>{
        'main': <Object?>[newAction('close')],
      },
    }),
    for (final JsonMap base in <JsonMap>[_inventory(), unmasked])
      _entry('chest variant${base.containsKey('mask') ? '' : ' without a mask'}', DocumentKind.inventory, 'examples:variants', <String, Object?>{
        ...base,
        'variants': <Object?>[
          <String, Object?>{
            'id': 'variant1',
            'priority': 0,
            'when': 'viewer.level > 10',
            'presentation': <String, Object?>{
              for (final String field in const <String>['title', 'mask', 'keys', 'slots']) field: variantFieldStart(base, field),
            },
          },
        ],
      }),
    _entry('menu components', DocumentKind.menu, 'examples:components', <String, Object?>{
      ...newDocument(DocumentKind.menu, 'examples:components'),
      'components': <Object?>[
        for (final String type in menuComponentTypes) newMenuComponent(type, '${type}1'),
        for (final String type in menuComponentTypes)
          <String, Object?>{
            'id': '${type}2',
            'offset': <double>[0, 0, 0],
            'data': convertComponent(<String, Object?>{'type': 'decoration', 'icon': <String, Object?>{'type': 'text', 'text': '&fText'}}, type, chest: false),
          },
      ],
    }),
  ];
}

String _render() => prettyJson(<String, Object?>{
      'description': 'Documents and parts the GUI editors create, written by animus-web/app/test/gui_defaults_contract_test.dart '
          '(ANIMUS_WRITE_FIXTURES=1 dart test test/gui_defaults_contract_test.dart). Each must load in core.',
      'documents': _documents(),
    });

void main() {
  final File file = File('${schemaDirectory.path}/fixtures/$_fixture');

  test('should match the checked-in editor defaults fixture', () {
    final String rendered = _render();
    if (Platform.environment['ANIMUS_WRITE_FIXTURES'] == '1') file.writeAsStringSync(rendered);
    expect(file.readAsStringSync(), rendered, reason: 'ANIMUS_WRITE_FIXTURES=1 dart test test/gui_defaults_contract_test.dart');
  });

  test('should pass the schema and the GUI checks for every default', () {
    for (final JsonMap entry in _documents()) {
      final DocumentKind kind = DocumentKind.parse(entry['kind']! as String)!;
      final Object? document = jsonDecode(jsonEncode(entry['document']));
      final List<Diagnostic> errors = <Diagnostic>[
        ...SharedSchemas.embedded.validate(kind, document),
        ...validateGui(kind, document, id: entry['id']! as String),
      ].where((Diagnostic d) => d.severity == DiagnosticSeverity.error).toList();
      expect(errors, isEmpty, reason: '${entry['name']}: $errors');
    }
  });

  test('should write expectedValue as a string on both surfaces', () {
    expect(convertComponent(_addedKey, 'toggle', chest: true)['expectedValue'], 'true');
    expect(convertComponent(_addedKey, 'toggle', chest: false)['expectedValue'], 'true');
  });

  test('should start a replaced mask one window row per row', () {
    expect(variantFieldStart(<String, Object?>{'resolution': '9x2'}, 'mask'), <String>['         ', '         ']);
    expect(variantFieldStart(<String, Object?>{'resolution': '3x3', 'mask': <Object?>['AB', 'ABCD']}, 'mask'), <String>['AB ', 'ABC', '   ']);
    expect(variantFieldStart(<String, Object?>{'title': '&8Menu'}, 'title'), '&8Menu');
  });
}
