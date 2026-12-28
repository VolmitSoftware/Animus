import '../../logic/gui/gui_json.dart';
import '../../logic/gui/gui_text.dart' show guiPlainText;
import '../../logic/inspect/named_ids.dart' show idName;
import '../../logic/plural.dart';
import '../../model/document_kind.dart';

/// The kinds of actions by what they do.
const Map<String, String> actionLabels = <String, String>{
  'command': 'Run a command',
  'sound': 'Play a sound',
  'message': 'Send a message',
  'title': 'Show a title',
  'actionbar': 'Show an action bar',
  'close': 'Close',
  'navigate': 'Navigate',
  'inventory': 'Open a chest GUI',
  'setSession': 'Set a session value',
  'give': 'Give items',
  'take': 'Take items',
  'economy': 'Money',
  'delay': 'Wait',
  'sequence': 'Timed sequence',
  'if': 'If',
  'switch': 'Switch',
  'chance': 'Chance',
  'cooldown': 'Cooldown',
  'stop': 'Stop',
  'call': 'Call a named list',
  'teleport': 'Teleport',
  'bossbar': 'Show a boss bar',
  'broadcast': 'Broadcast',
  'effect': 'Potion effect',
  'particle': 'Particles',
  'parallel': 'Run side by side',
  'repeat': 'Repeat',
  'animus:open-shop': 'Open a shop',
};

/// The headings that the kinds stand under where one is picked.
const Map<String, List<String>> actionGroups = <String, List<String>>{
  'Say and show': <String>['message', 'title', 'actionbar', 'bossbar', 'broadcast', 'sound', 'particle'],
  'Open and close': <String>['inventory', 'animus:open-shop', 'navigate', 'close'],
  'For the player': <String>['give', 'take', 'economy', 'effect', 'teleport', 'command', 'setSession'],
  'In what order': <String>['delay', 'sequence', 'if', 'switch', 'chance', 'cooldown', 'repeat', 'parallel', 'call', 'stop'],
};

String actionLabel(String type) => actionLabels[type] ?? type;

/// The clicks that an action can wait for.
const Map<String, String> triggerLabels = <String, String>{'any': 'Any click', 'left_click': 'Left click', 'right_click': 'Right click', 'shift_left_click': 'Shift and left click', 'shift_right_click': 'Shift and right click'};

const Map<(String, String), Map<String, String>> _choices = <(String, String), Map<String, String>>{
  ('command', 'source'): <String, String>{'server': 'The server', 'player': 'The player'},
  ('navigate', 'mode'): <String, String>{'page': 'Turn the page', 'push': 'Open on top', 'replace': 'Open in its place', 'back': 'Go back', 'home': 'Go to the first', 'close': 'Close'},
  ('economy', 'op'): <String, String>{'withdraw': 'Take money', 'deposit': 'Give money', 'has': 'Needs money'},
  ('broadcast', 'scope'): <String, String>{'server': 'Everyone', 'world': 'Same world', 'radius': 'Nearby'},
  ('particle', 'at'): <String, String>{'viewer': 'The player', 'location': 'The menu or hologram'},
};

/// A value of a choice as a person says it.
String choiceLabel(String type, String field, String value) => field == 'trigger' ? triggerLabels[value] ?? value : _choices[(type, field)]?[value] ?? humanizeKey(value);

/// What each choice does while it is not set.
const Map<(String, String), String> _standards = <(String, String), String>{
  ('command', 'source'): 'The server',
  ('navigate', 'mode'): 'Open on top',
  ('broadcast', 'scope'): 'Everyone',
  ('actionbar', 'priority'): 'Default',
};

String unsetChoice(String type, String field) => field == 'trigger' ? triggerLabels['any']! : _standards[(type, field)] ?? 'Default';

/// The labels of fields whose key does not say it.
const Map<(String, String), String> _fields = <(String, String), String>{
  ('command', 'source'): 'Run by',
  ('sound', 'source'): 'Volume slider',
  ('actionbar', 'slots'): 'Place',
  ('navigate', 'mode'): 'How',
  ('navigate', 'target'): 'Where to',
  ('inventory', 'id'): 'Chest GUI',
  ('inventory', 'args'): 'Arguments',
  ('setSession', 'var'): 'Name',
  ('give', 'dropIfFull'): 'Drop when full',
  ('take', 'denyMessage'): 'Message without them',
  ('economy', 'op'): 'What',
  ('economy', 'denyMessage'): 'Message without it',
  ('delay', 'ticks'): 'Wait',
  ('chance', 'percent'): 'Chance',
  ('cooldown', 'key'): 'Name',
  ('cooldown', 'ticks'): 'Lasts',
  ('call', 'action'): 'List',
  ('bossbar', 'id'): 'Name',
  ('bossbar', 'ticks'): 'Lasts',
  ('effect', 'ticks'): 'Lasts',
  ('title', 'fadeInTicks'): 'Fade in',
  ('title', 'stayTicks'): 'Stays',
  ('title', 'fadeOutTicks'): 'Fade out',
  ('actionbar', 'ticks'): 'Lasts',
  ('particle', 'offset'): 'Spread',
  ('repeat', 'everyTicks'): 'Every',
  ('repeat', 'while'): 'As long as',
  ('switch', 'on'): 'Value',
  ('broadcast', 'scope'): 'To',
  ('animus:open-shop', 'shop'): 'Shop',
};

String fieldLabel(String type, String field) => switch (field) {
      'when' => type == 'if' ? 'Condition' : 'Only when',
      'cooldownTicks' => 'Cooldown',
      'then' => 'Then',
      'else' => 'Else',
      'default' => 'Otherwise',
      _ => _fields[(type, field)] ?? humanizeKey(field),
    };

/// What an action does in one line, beside the name of its kind. Null for a
/// kind whose name says it all.
String? actionWords(JsonMap action, String Function(DocumentKind kind, String id) nameOf) {
  final String type = asString(action['type']) ?? '';
  String? text(String key) {
    final Object? value = action[key];
    final String words = value is String ? value : (value == null ? '' : '$value');
    return words.trim().isEmpty ? null : words;
  }

  String? plain(String key) => switch (text(key)) {
        final String words => _short(guiPlainText(words)),
        null => null,
      };
  String ticks(String key) => text(key) == null ? '' : '${text(key)} ticks';
  int count(String key) => switch (action[key]) {
        final JsonList list => list.length,
        final JsonMap map => map.length,
        _ => 0,
      };
  final String? words = switch (type) {
    'command' => text('command') == null ? null : '/${_short(text('command')!)}',
    'sound' || 'effect' || 'particle' => text(type) == null ? null : idName(text(type)!),
    'message' || 'broadcast' => plain('message'),
    'title' || 'bossbar' => plain('title'),
    'actionbar' => plain('text'),
    'navigate' => <String>[if (text('mode') case final String mode) choiceLabel(type, 'mode', mode), ?text('target')].join(', '),
    'inventory' => text('id') == null ? null : nameOf(DocumentKind.inventory, text('id')!),
    'animus:open-shop' => text('shop') == null ? null : nameOf(DocumentKind.shop, text('shop')!),
    'setSession' => <String>[?text('var'), ?text('value')].join(' = '),
    'give' || 'take' => _items(action),
    'economy' => <String>[choiceLabel(type, 'op', text('op') ?? ''), ?text('amount')].join(' '),
    'delay' => ticks('ticks'),
    'sequence' => countOf(count('steps'), 'step'),
    'if' => text('when') == null ? null : _short(text('when')!),
    'switch' => <String>[?text('on'), countOf(count('cases'), 'case')].join(', '),
    'chance' => text('percent') == null ? null : '${text('percent')} %',
    'cooldown' => ticks('ticks'),
    'call' => text('action'),
    'teleport' => <String>[?text('world'), ?text('x'), ?text('y'), ?text('z')].join(' '),
    'parallel' => countOf(count('branches'), 'branch', plural: 'branches'),
    'repeat' => text('times') == null ? null : '${text('times')} times',
    _ => null,
  };
  return words == null || words.isEmpty ? null : words;
}

String? _items(JsonMap action) {
  final JsonMap icon = asMap(action['item']);
  final String? item = asString(icon['item']);
  if (item == null || item.isEmpty) return null;
  final String amount = '${action['amount'] ?? icon['count'] ?? 1}';
  return '${item.contains('{{') ? item : idName(item)}${amount == '1' ? '' : ' x$amount'}';
}

String _short(String text) {
  final String line = text.split('\n').first.trim();
  return line.length > 80 ? '${line.substring(0, 79)}...' : line;
}

/// What an action does not take, and what is dropped with it.
String droppedWords(List<String> dropped) => dropped.map((String each) => '"${fieldLabel('', each)}"').join(' and ');
