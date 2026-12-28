/// A pairing's permissions in plain words, and the command that asks for
/// them. Pure Dart.
library;

/// Each permission (`scope` in the protocol) as the editor names it, in the
/// order of the schema.
const Map<String, String> scopeWords = <String, String>{
  'read': 'See files',
  'validate': 'Check changes',
  'preview': 'Preview in game',
  'apply:npcs': 'Edit NPCs',
  'apply:behaviors': 'Edit behaviors',
  'apply:gui': 'Edit shops and GUIs',
  'apply:rigs': 'Edit rigs',
  'apply:commands': 'Run commands',
  'import': 'Import',
  'spawn': 'Spawn and despawn',
  'terrain': 'See terrain',
};

/// A permission in words; an unknown one as it is.
String scopeWord(String scope) => scopeWords[scope] ?? scope;

/// The permissions in words, in the order of [scopeWords], unknown ones last.
List<String> scopeSentences(Iterable<String> scopes) => <String>[for (final String scope in _ordered(scopes)) scopeWord(scope)];

List<String> _ordered(Iterable<String> scopes) {
  final Set<String> given = scopes.toSet();
  return <String>[
    for (final String scope in scopeWords.keys)
      if (given.contains(scope)) scope,
    for (final String scope in given)
      if (!scopeWords.containsKey(scope)) scope,
  ];
}

/// The command that makes a pairing link: with the [scopes] it should have
/// where they differ from what a server grants by itself, and the [folders]
/// it is limited to.
String pairCommand({Iterable<String> scopes = const <String>[], Iterable<String>? folders}) {
  final List<String> asked = _ordered(scopes);
  final bool usual = asked.isEmpty || asked.length == scopeWords.length - 1 && !asked.contains('apply:commands') && asked.every(scopeWords.containsKey);
  return <String>[
    '/animus editor pair',
    if (!usual) 'scopes=${asked.join(',')}',
    if (folders != null && folders.isNotEmpty) 'folders=${folders.join(',')}',
  ].join(' ');
}
