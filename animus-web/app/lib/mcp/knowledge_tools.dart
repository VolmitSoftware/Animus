/// What files can hold and what they can name, from the schemas and lists that
/// the forms of the editor use.
library;

import 'package:mcp_link/mcp_link.dart';

import '../logic/gui/gui_catalog.dart' show guiExpressionFunctions, guiExpressionNames, guiOpenNamespaces;
import '../logic/gui/gui_json.dart';
import '../logic/gui/shop_templates.dart';
import '../logic/inspect/behavior_language.dart';
import '../logic/inspect/completion_catalog.dart';
import '../logic/inspect/schema_fields.dart';
import '../logic/minecraft_ids.dart';
import '../logic/offline/new_documents.dart';
import '../logic/suggest/completion_sources.dart';
import '../model/document_kind.dart';
import '../parts/pick/name_picker.dart' show WorldPicker;
import 'edit_tools.dart' show startsOf;
import 'reading_tools.dart' show kindIn;
import 'workspace_files.dart';

final class KnowledgeTools {
  KnowledgeTools(this._files);

  /// The most choices that one field lists.
  static const int _choices = 300;

  final WorkspaceFiles _files;

  CompletionCatalog get _catalog => _files.editor.names.schemas.catalog;

  Future<Json> schema(ToolCall call) async {
    final DocumentKind kind = kindIn(call)!;
    if (call.text('name') case final String name) return _named(name);
    final SchemaView? view = _files.editor.names.schemas.forKind(kind);
    if (view == null) throw Refusal('${kind.label} have no schema. Read one with animus_read to see its fields.');
    final Object? document = switch (call.text('path')) {
      final String path => (await _files.documentAt(path)).json,
      null => null,
    };
    if (document != null && _files.entryAt(call.text('path')!).kind != kind) throw Refusal('${call.text('path')} is no ${kind.wireName}.');
    final String pointer = call.text('at') ?? '';
    final List<JsonStep> steps = stepsTo(document, pointer);
    final JsonMap? found = view.at(steps, document);
    if (found == null) {
      throw Refusal('No field at $pointer. ${call.text('path') == null ? 'Name a file with path where the field depends on a type, or begin' : 'Begin'} one level higher.');
    }
    final Object? value = readIn(document, steps);
    final JsonMap? items = view.child(found, value, 0);
    final JsonMap? others = view.additional(found, value, 'any-key');
    final List<FieldSpec> fields = view.fields(found, value);
    return <String, Object?>{
      'kind': kind.wireName,
      'at': pointer,
      ..._fieldJson(view.field('', found))..remove('key'),
      if (fields.isNotEmpty) 'fields': <Json>[for (final FieldSpec each in fields) _fieldJson(each)],
      if (fields.isNotEmpty) 'otherKeys': others != null || !view.closed(found, value),
      if (items != null) 'items': _inside(view, items, value is List<Object?> ? value.firstOrNull : null),
      if (items == null && others != null) 'values': _inside(view, others, null),
    };
  }

  static Json _inside(SchemaView view, JsonMap schema, Object? value) => <String, Object?>{
        ..._fieldJson(view.field('', schema))..remove('key'),
        if (view.fields(schema, value) case final List<FieldSpec> fields when fields.isNotEmpty) 'fields': <Json>[for (final FieldSpec each in fields) _fieldJson(each)],
      };

  Json _named(String name) {
    final (String, String, List<FieldSpec>)? found = switch (name) {
      _ when _catalog.capabilities.any((CapabilitySpec each) => each.id == name) => switch (_catalog.capabilities.firstWhere((CapabilitySpec each) => each.id == name)) {
          final CapabilitySpec each => (each.kind, each.description, each.arguments),
        },
      _ when _catalog.triggers.containsKey(name) => ('trigger', _catalog.triggers[name]!.description, _catalog.triggers[name]!.fields),
      _ when _catalog.nodes.containsKey(name) => ('step', _catalog.nodes[name]!.description, _catalog.nodes[name]!.fields),
      _ => null,
    };
    if (found == null) throw Refusal('No action, condition, trigger or step $name. animus_catalog lists them.');
    return <String, Object?>{
      'name': name,
      'is': found.$1,
      if (found.$2.isNotEmpty) 'about': found.$2,
      'fields': <Json>[for (final FieldSpec each in found.$3) _fieldJson(each)],
      if (_catalog.capabilities.where((CapabilitySpec each) => each.id == name).firstOrNull case final CapabilitySpec each) ...<String, Object?>{
        if (each.oneOfRequired.isNotEmpty) 'exactlyOneOf': each.oneOfRequired,
        if (each.anyOfRequired.isNotEmpty) 'atLeastOneOf': each.anyOfRequired,
      },
      if (_catalog.triggers[name] case final TriggerSpec trigger when trigger.context.isNotEmpty)
        'context': <String, Object?>{for (final String key in trigger.context) key: trigger.contextTypes[key] ?? 'any'},
    };
  }

  static Json _fieldJson(FieldSpec field) => <String, Object?>{
        'key': field.key,
        'type': field.kind == FieldKind.choice ? 'choice' : field.kind.name,
        if (field.required) 'required': true,
        if (field.description case final String about when about.isNotEmpty) 'about': about,
        if (field.options.isNotEmpty) ...<String, Object?>{
          'choices': <Object>[for (final FieldOption each in field.options.take(_choices)) each.value],
          if (field.options.length > _choices) 'choicesInAll': field.options.length,
          if (field.openChoice) 'alsoOther': true,
        },
        field.exclusiveMinimum ? 'above' : 'least': ?field.minimum,
        field.exclusiveMaximum ? 'below' : 'most': ?field.maximum,
        'minLength': ?field.minLength,
        'maxLength': ?field.maxLength,
        'pattern': ?field.pattern,
        'default': ?field.schema['default'],
      };

  Future<Json> catalog(ToolCall call) async {
    await _files.listsRead();
    final CompletionSources names = _files.editor.names.sources;
    final List<Json> all = switch (call.text('kind')!) {
      'items' => _registry(names, RegistryKind.item),
      'blocks' => _registry(names, RegistryKind.block),
      'entities' => _registry(names, RegistryKind.entity),
      'sounds' => _registry(names, RegistryKind.sound),
      'particles' => _registry(names, RegistryKind.particle),
      'enchantments' => _registry(names, RegistryKind.enchantment),
      'effects' => _registry(names, RegistryKind.effect),
      'attributes' => _registry(names, RegistryKind.attribute),
      'worlds' => _ids(WorldPicker.worldsOf(_files.editor)),
      'actions' => _capabilities('action'),
      'conditions' => _capabilities('condition'),
      'triggers' => <Json>[
          for (final TriggerSpec each in _catalog.triggers.values)
            <String, Object?>{'id': each.event, 'about': each.description, 'for': each.reach, if (each.context.isNotEmpty) 'context': each.context},
        ],
      'steps' => <Json>[for (final NodeSpec each in _catalog.nodes.values) <String, Object?>{'id': each.type, 'about': each.description}],
      'functions' => _functions(_catalog.expressions),
      'variables' => <Json>[
          for (final MapEntry<String, List<String>> root in _catalog.expressions.facts.entries)
            for (final String fact in root.value) <String, Object?>{'id': '${root.key}.$fact', 'type': ?_catalog.expressions.factTypes[root.key]?[fact]},
        ],
      'text' => _text(names),
      'templates' => <Json>[
          for (final DocumentKind kind in creatableKinds)
            for (final Enum each in startsOf(kind)) <String, Object?>{'id': each.name, 'kind': kind.wireName, 'name': _label(each), if (_usual.contains(each)) 'usual': true},
        ],
      'flags' => _ids(names.flags),
      'commands' => _ids(names.commands),
      _ => _ids(names.papi),
    };
    final String query = call.text('query')?.trim().toLowerCase() ?? '';
    return <String, Object?>{
      ...paged(<Json>[
        for (final Json each in all)
          if (query.isEmpty || each.values.any((Object? value) => '$value'.toLowerCase().contains(query))) each,
      ], call.arguments),
      if (all.isEmpty && _files.editor.names.failed) 'note': 'The lists of the game did not download. Ask the person to reload the page.',
      if (all.isEmpty && !_files.editor.names.failed && !names.paired) 'note': 'Only a paired server has these.',
    };
  }

  static const Set<Enum> _usual = <Enum>{BehaviorTemplate.greeter, ShopTemplate.blank, RigStarter.figure, AnimationStarter.bob};

  static String _label(Enum start) => switch (start) {
        final BehaviorTemplate each => each.label,
        final ShopTemplate each => each.label,
        final RigStarter each => each.label,
        final AnimationStarter each => each.label,
        _ => start.name,
      };

  static List<Json> _ids(List<String> ids) => <Json>[for (final String each in ids) <String, Object?>{'id': each}];

  static List<Json> _registry(CompletionSources names, RegistryKind kind) => _ids(<String>[for (final String each in names.registry(kind)) withNamespace(each)]);

  List<Json> _capabilities(String kind) => <Json>[
        for (final CapabilitySpec each in _catalog.capabilities)
          if (each.kind == kind)
            <String, Object?>{
              'id': each.id,
              'about': each.description,
              'for': each.reach,
              if (each.privileged) 'needsPermission': true,
              // Without a server the list cannot tell.
              if (!each.available && _files.editor.names.schemas.live) 'notHere': each.reason,
            },
      ];

  static List<Json> _functions(ExpressionLanguage language) => <Json>[
        for (final String name in <String>{...language.functions, ...language.standardFunctions})
          switch (language.functionDocs[name]) {
            final FunctionDoc doc => <String, Object?>{'id': name, 'call': doc.call, 'returns': doc.returns, 'about': doc.about},
            null => <String, Object?>{'id': name},
          },
      ];

  /// What holograms, menus and names can show between their words.
  List<Json> _text(CompletionSources names) => <Json>[
        for (final MapEntry<String, String> each in guiExpressionNames.entries) <String, Object?>{'id': each.key, 'about': each.value},
        for (final String each in guiOpenNamespaces) <String, Object?>{'id': '${each}name', 'about': 'A value that is handed in'},
        for (final String each in guiExpressionFunctions) <String, Object?>{'id': '$each()', 'is': 'function'},
        for (final String each in names.ids(DocumentKind.textAnimation)) <String, Object?>{'id': '|animation.$each|', 'is': 'text animation'},
      ];
}
