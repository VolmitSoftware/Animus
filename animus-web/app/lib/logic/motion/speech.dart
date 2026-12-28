/// How the words of an NPC and the answers to them look, as `DialogueFormat`
/// and `SpeechBubble` on the server.
library;

import 'dart:math' as math;

import '../gui/gui_json.dart';
import '../gui/gui_text.dart';

const String _pink = '&#FF5FA8', _lightPink = '&#FFB3D6', _deepPink = '&#E0408C';
const List<String> _palette = <String>[_pink, _lightPink, '&f', _deepPink, '&7'];
const Set<String> _agrees = <String>{'yes', 'accept', 'agree', 'ok', 'okay', 'sure', 'confirm', 'hire', 'buy', 'deal'};
const Set<String> _declines = <String>{
  'no', 'pass', 'cancel', 'decline', 'leave', 'later', 'goodbye', 'bye', 'refuse', 'not-now', 'close', 'nevermind', 'never-mind', 'no-thanks', //
};

/// The chat line of [speaker] saying [text], section-coded.
String speechLine(String speaker, String text) =>
    '§r${guiFormatted(speaker) ? guiColorize(speaker) : guiColorize(_pink) + guiColorize(speaker)}§8 » §f${guiColorize(text)}';

/// A piece of the line of answers, section-coded. [answer] is the id it gives
/// when pressed, null for the space between two.
typedef AnswerPart = ({String text, String? answer, String? hover});

/// The line of [options] of a `choices` step.
List<AnswerPart> answerParts(List<Object?> options) => <AnswerPart>[
  (text: '  ', answer: null, hover: null),
  for (final (int index, Object? option) in options.indexed) ...<AnswerPart>[
    if (index > 0) (text: '§r  ', answer: null, hover: null),
    _answer(asMap(option), index, options.length),
  ],
];

AnswerPart _answer(JsonMap option, int index, int count) {
  final String id = asString(option['id']) ?? '', text = asString(option['text']) ?? '', colour = _colour(option, id.toLowerCase(), index, count);
  final String style = switch (option['style']) {
    'bold' => '§l',
    'italic' => '§o',
    'underlined' => '§n',
    _ => '',
  };
  final String? hover = asString(option['hover']);
  return (
    text: '§8[ $colour$style${guiColorize(text)} §8]',
    answer: id,
    hover: hover == null ? '$colour§l${guiUnstyled(text)}\n§7Click to choose this answer' : guiColorize(hover),
  );
}

/// The colour an answer has: its own, red for the one that ends the talk, green
/// for the one that agrees, else one of the palette in turn.
String _colour(JsonMap option, String id, int index, int count) =>
    guiColourCode(asString(option['color']) ?? '') ??
    (count > 1 && _declines.contains(id)
        ? '§c'
        : _agrees.contains(id)
        ? '§a'
        : guiColorize(_palette[index % _palette.length]));

/// What an NPC says over its head and the tick it stops on. A new one takes the
/// place of the one shown.
final class SpeechBubble {
  const SpeechBubble._(this.text, this.until);

  /// [text] from [tick] on for [ticks], at least one; only its start fits.
  factory SpeechBubble.said(String text, {required int ticks, required int tick}) =>
      SpeechBubble._(text.length > _longest ? text.substring(0, _longest) : text, tick + math.max(1, ticks));

  static const int _longest = 256;

  final String text;
  final int until;

  bool over(int tick) => until <= tick;
}
