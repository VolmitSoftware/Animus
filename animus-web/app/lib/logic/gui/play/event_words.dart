import '../../../model/document_kind.dart';
import '../../inspect/behavior_words.dart' show soundName;
import '../../inspect/named_ids.dart';
import '../../offline/stage_event.dart';
import '../../plural.dart';
import '../../words.dart';
import '../gui_json.dart';

/// What happened as one line of the log: what kind it is, and in words.
/// [spoken] are words of the game with their colours, as a player reads them.
typedef EventWords = ({String label, String words, bool spoken});

String _points(Object? at) => asList(at).map((Object? axis) => numberText(asDouble(axis) ?? 0)).join(', ');
String _count(JsonMap values) => '${values['amount']} ${idName('${values['item']}')}';

/// Null for what the picture shows by itself.
EventWords? eventWords(StageEvent event, String Function(DocumentKind kind, String id) nameOf) {
  final JsonMap values = event.values;
  EventWords line(String label, String words, {bool spoken = false}) => (label: label, words: words, spoken: spoken);
  String text(String key) => asString(values[key]) ?? '';
  return switch (event.kind) {
    'message' => line(
      switch (values['to']) {
        'all' => 'Everyone',
        'world' => 'World',
        'nearby' => 'Nearby',
        'console' => 'Console',
        _ => 'Message',
      },
      text('text'),
      spoken: true,
    ),
    'title' => line('Title', <String>[text('title'), if (text('subtitle').isNotEmpty) text('subtitle')].join('&r  '), spoken: true),
    'actionbar' => line('Action bar', text('text'), spoken: true),
    'bossbar' => values['remove'] == true ? line('Boss bar', '${values['id']} removed') : line('Boss bar', text('title'), spoken: true),
    'play-sound' => line(
      'Sound',
      <String>[
        soundName(text('sound')),
        if (values['volume'] case final num volume when volume != 1) 'volume ${numberText(volume)}',
        if (values['pitch'] case final num pitch when pitch != 1) 'pitch ${numberText(pitch)}',
      ].join(', '),
    ),
    'spawn-particle' => line('Particles', '${values['count']} ${particleName(text('particle'))}'),
    'effect' => line('Effect', '${idName(text('effect'))} ${(asInt(values['amplifier']) ?? 0) + 1}, ${countOf(asInt(values['ticks']) ?? 0, 'tick')}'),
    'command' => line('Command', '/${text('command')}'),
    'teleport' => line('Teleport', <String>[_points(values['at']), if (values['world'] is String) text('world')].join(', ')),
    'give-item' => line('Gets', '${_count(values)}${values['dropped'] == null ? '' : ', ${values['dropped']} dropped'}'),
    'take-item' => line('Pays', _count(values)),
    'money' => line(values['op'] == 'deposit' ? 'Gets' : 'Pays', '${numberText(asDouble(values['amount']) ?? 0)} money'),
    'dropped' => line('Dropped', countOf(asInt(values['amount']) ?? 0, 'item')),
    'refused' => line('Stopped', switch (values['of']) {
      'give' => 'no room for ${_count(values)}',
      'take' => 'needs ${_count(values)}',
      _ => 'needs ${numberText(asDouble(values['amount']) ?? 0)} money',
    }),
    'missing' => line('Not here', nameOf(values['kind'] == DocumentKind.shop.name ? DocumentKind.shop : DocumentKind.inventory, text('id'))),
    'close' => line('Closed', ''),
    _ => null,
  };
}
