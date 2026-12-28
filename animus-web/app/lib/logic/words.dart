/// [text] with a capital first letter.
String capital(String text) => text.isEmpty ? text : '${text[0].toUpperCase()}${text.substring(1)}';

/// "Leash range" inside of "change leash range", with "UUID" as it is.
String inSentence(String label) => label.length > 1 && label[1] == label[1].toUpperCase() && label[1] != ' ' ? label : label[0].toLowerCase() + label.substring(1);

/// "Entry" for "Entries". Null for a word that is no plural.
String? singular(String words) {
  if (words.endsWith('ies')) return '${words.substring(0, words.length - 3)}y';
  if (RegExp(r'(x|ch|sh|ss)es$').hasMatch(words)) return words.substring(0, words.length - 2);
  return words.endsWith('s') && !words.endsWith('ss') ? words.substring(0, words.length - 1) : null;
}

/// What plays does after its end. Recordings, animations, routes and texts
/// say it alike.
const Map<String, String> playbackWords = <String, String>{'once': 'Once', 'loop': 'Loop', 'pingpong': backAndForth, 'hold': 'Hold last frame'};
const String backAndForth = 'Back and forth';

/// "3" for 3.0 and "2.5" for 2.5.
String numberText(num value) => value == value.roundToDouble() && value.abs() < 1e15 ? '${value.toInt()}' : '$value';

/// One sentence stands without a point under a field, more of them keep theirs.
String withoutPoint(String text) => text.endsWith('.') && !text.substring(0, text.length - 1).contains('. ') ? text.substring(0, text.length - 1) : text;
