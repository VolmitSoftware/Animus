/// What a step gives, takes or asks for, in words.
library;

import '../../model/document_summary.dart' show plainName;
import '../gui/gui_json.dart';
import '../plural.dart';
import '../words.dart';
import 'behavior_words.dart' show argumentLabel;

typedef ItemWords = String Function(String id);

/// "5 money, 2 levels, 3 emerald". [item] names an item by its id.
String priceWords(JsonMap cost, {required ItemWords item}) {
  final double money = asDouble(cost['money']) ?? 0;
  final int levels = asInt(cost['levels']) ?? 0;
  final List<Object?> items = asList(cost['items']);
  return <String>[
    if (money > 0) '${numberText(money)} money',
    if (levels > 0) countOf(levels, 'level'),
    for (final JsonMap each in items.map(asMap))
      '${each['amount'] ?? 1} ${switch (each['item']) {
        final String id => item(id),
        final Object? stack => <String>[item('${asMap(stack)['id']}'), ?asString(asMap(stack)['components'])].join(' '),
      }}',
    if (items.isNotEmpty)
      ...switch (cost['match']) {
        'legacy' => const <String>['hidden data aside'],
        'material' => const <String>['of any name and data'],
        _ => const <String>[],
      },
  ].join(', ');
}

/// "2 bread named Loaf, sharpness 2, lore Warm". [given] has the item in its
/// own fields or as a stack.
String giftWords(JsonMap given, {required ItemWords item, int? amount}) {
  final JsonMap stack = asMap(given['stack']), goods = stack.isEmpty ? given : stack;
  final String id = asString(goods['item']) ?? '', name = plainName(goods['name']) ?? '';
  if (id.isEmpty) return '';
  return <String>[
    '${amount ?? asInt(given['amount']) ?? asInt(goods['amount']) ?? 1} ${item(id)}${name.isEmpty ? '' : ' named $name'}',
    for (final MapEntry<String, Object?> each in asMap(goods['enchantments']).entries) '${item(each.key)} ${each.value}',
    if (jsonStrings(goods['lore']) case final List<String> lore when lore.isNotEmpty) 'lore ${lore.map(plainName).nonNulls.join(' / ')}',
    if (goods.containsKey('data')) 'with its own data',
  ].join(', ');
}

/// "rotation 90, ignore air on", for the [arguments] but [named].
String optionWords(JsonMap arguments, {required Set<String> named}) => <String>[
  for (final MapEntry<String, Object?> each in arguments.entries)
    if (!named.contains(each.key))
      '${argumentLabel(each.key).toLowerCase()} ${switch (each.value) {
        true => 'on',
        false => 'off',
        final Object? value => value,
      }}',
].join(', ');
