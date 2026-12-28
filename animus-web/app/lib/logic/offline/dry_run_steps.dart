/// The words of each step.
part of 'dry_run.dart';

/// What an action does whose effect only a server has.
const Map<String, String> serverOnlyCapabilities = <String, String>{
  'animus:command': 'Runs a server command',
  'animus:combat-control': 'Changes combat',
  'animus:build': 'Builds in the world',
  'animus:give-item': 'Gives the player items',
  'animus:take-item': 'Takes items from the player',
  'animus:give-book': 'Gives the player a book',
  'animus:charge': 'Charges the player',
  'animus:teleport': 'Teleports the player',
  'animus:read-inventory': "Reads the player's inventory",
  'animus:ray-trace': 'Finds the block the player looks at',
  'animus:read-block': 'Reads a block',
  'animus:start-quest': 'Starts a quest',
  'animus:advance-quest': 'Advances a quest',
  'animus:complete-quest': 'Completes a quest',
  'animus:quest-objective': 'Counts a quest objective',
};

/// Conditions a server answers; the dry run assumes them.
const Map<String, String> assumedConditions = <String, String>{
  'animus:has-permission': 'the player has a permission',
  'animus:npc-state': 'the NPC is spawned and its health is in range',
  'animus:player-in-range': 'a player is in range',
  'animus:can-fit': "the item fits in the player's inventory",
  'animus:can-afford': 'the player can pay',
  'animus:commands-allowed': 'the server lets this behavior run commands',
  'animus:quest-status': 'the quest has the status',
};

extension _Words on _Machine {
  /// The [scope] of a flag or quest and its name, or in [plain] words whose it
  /// is ("met with this NPC").
  String _named(JsonMap arguments) {
    final String name = asString(arguments['name']) ?? '?', scope = asString(arguments['scope']) ?? 'player';
    if (!plain) return '$name ($scope)';
    return switch (scope) {
      'npc' => '$name of the NPC',
      'global' => '$name for everyone',
      'relationship' => '$name with this NPC',
      _ => name,
    };
  }

  /// A registry id in a step's text; [plain] drops `minecraft:` and reads
  /// underscores as spaces.
  String _item(Object? id) => plain && id is String ? itemName(id).toLowerCase() : '$id';

  /// The [kind] document [id] by name in Simple, by id otherwise.
  String _document(DocumentKind kind, Object? id) => plain && id is String ? names(kind, id) : '${id ?? '?'}';

  /// A key such as a slot name in [plain] words: `main_hand` reads "main hand".
  String _word(Object? key) => plain ? '$key'.replaceAll('_', ' ') : '$key';

  /// A value in a step's text; [plain] shows text without codes or quotes.
  String _value(Object? value) => plain && value is String ? plainName(value) ?? displayValue(value) : displayValue(value);

  /// What runs after a check.
  String _branch(bool result) => plain ? 'the ${result ? 'Yes' : 'No'} steps run' : '${result ? 'then' : 'else'} runs';

  String _place(Object? at) => at is List<double> ? at.map(_number).join(', ') : '?, ?, ?';

  static String _note(BehaviorEvalScope? scope) {
    final List<String> notes = <String>[
      for (final MapEntry<String, Object?> fact in (scope?.factsRead ?? const <String, Object?>{}).entries) '${fact.key} = ${displayValue(fact.value)}',
      for (final String key in scope?.contextMissing ?? const <String>{}) 'context.$key = ""',
    ];
    return notes.isEmpty ? '' : ' Uses sample ${notes.join(', ')}.';
  }

  /// The line of what [moment] did, or null when it leaves none.
  DryRunStep? _words(BehaviorMoment moment) {
    final JsonMap node = moment.node;
    final Map<String, Object?> values = moment.values;
    final Object? value = values['value'];
    final String note = _note(moment.scope);
    int number(String key) => values[key]! as int;
    final String? text = switch (moment.event) {
      BehaviorEvent.waitUntil => 'Waits ${_ticks(node['ticks'])}.',
      BehaviorEvent.set => 'Sets ${moment.detail} to ${_value(value)}.$note',
      BehaviorEvent.pass => switch (node['type']) {
        'repeat' => 'Repeat ${number('round') + 1} of ${number('count')}.$note',
        'foreach' when values.containsKey('key') => 'Entry ${number('round') + 1} of ${number('count')}: ${values['key']}.$note',
        'foreach' => 'Item ${number('round') + 1} of ${number('count')}: ${node['as']} is ${_value(values['item'])}.$note',
        _ => 'Pass ${number('round') + 1}: ${node['expression']} is true.${values['round'] == 0 ? note : ''}',
      },
      BehaviorEvent.noPass => node['type'] == 'while' ? 'The loop does not run: its expression is false.$note' : 'The loop runs 0 times.$note',
      BehaviorEvent.breaks => 'Leaves the loop.',
      BehaviorEvent.continues => 'Starts the next pass.',
      BehaviorEvent.returns => values.containsKey('value') ? 'Returns ${_value(value)}.$note' : 'Returns.',
      BehaviorEvent.call => _called(node, asMap(values['assigned'])),
      BehaviorEvent.result when node['type'] == 'call' => 'Stores the result in ${values['variable']}: ${_value(value)}.',
      _ => null,
    };
    final BehaviorEvalScope? read = moment.scope;
    if (moment.event == BehaviorEvent.conditionResult && node['expression'] is String && read != null) {
      final bool result = moment.detail! as bool;
      final String expression = asString(node['expression']) ?? '', answer = plain ? (result ? 'yes' : 'no') : '$result';
      return DryRunStep(
        path: moment.path,
        tick: moment.tick,
        depth: moment.depth,
        outcome: read.factsRead.isEmpty ? DryRunOutcome.previewed : DryRunOutcome.assumed,
        assumption: read.factsRead.isEmpty ? null : result,
        text: read.factsRead.isEmpty
            ? 'Checks $expression: $answer, so ${_branch(result)}.'
            : 'Checks $expression, which reads ${read.factsRead.keys.join(', ')} that only a server knows. Assumes $answer; ${_branch(result)}.',
      );
    }
    return text == null ? null : DryRunStep(path: moment.path, tick: moment.tick, depth: moment.depth, outcome: DryRunOutcome.previewed, text: text);
  }

  String _called(JsonMap node, Map<String, Object?> assigned) {
    final String who = <String>[if (node.containsKey('npc')) 'another NPC', if (node.containsKey('player')) 'another player'].join(' and ');
    final String given = <String>[for (final MapEntry<String, Object?> each in assigned.entries) '${each.key} = ${_value(each.value)}'].join(', ');
    return 'Calls routine ${node['routine']}${who.isEmpty ? '' : ' for $who'}${given.isEmpty ? '' : ' with $given'}.';
  }

  // --- conditions -----------------------------------------------------------------

  DryRunStep _checked(BehaviorAsk ask, {required bool result}) {
    final JsonMap arguments = ask.arguments;
    final bool? assumed = _world.assumed;
    DryRunStep step(String text) => DryRunStep(path: ask.path, tick: ask.tick, depth: ask.depth, outcome: assumed == null ? DryRunOutcome.previewed : DryRunOutcome.assumed, assumption: assumed, text: text);
    switch (ask.capability) {
      case 'animus:flag-state':
        final Object? flag = _kept(ask, BehaviorMemory.flags(ask.run.behaviorId));
        final Object expected = arguments['value'] ?? true;
        return step('Checks flag ${_named(arguments)} is ${_value(expected)}: it is ${flag == null ? (plain ? 'not set' : 'unset') : _value(flag)}, so ${_branch(result)}.');
      case 'animus:quest-state':
        final String test = <String>[
          for (final (String key, String sign) in const <(String, String)>[('equals', '='), ('atLeast', '>='), ('atMost', '<=')])
            if (arguments[key] != null) '$sign ${arguments[key]}',
        ].join(' and ');
        return step('Checks quest ${_named(arguments)} $test: the stage is ${_kept(ask, BehaviorMemory.quests(ask.run.behaviorId)) ?? 0}, so ${_branch(result)}.');
    }
    final String about = assumedConditions[ask.capability] ?? '${capabilityWords(ask.capability).toLowerCase()} holds';
    final String detail = switch (ask.capability) {
      'animus:has-permission' => ' (${arguments['permission']})',
      'animus:quest-status' => ' (${arguments['quest']}: ${arguments['status']})',
      'animus:can-afford' => ' (${priceWords(arguments, item: _item)})',
      _ => '',
    };
    final String runs = _branch(result);
    if (assumed == null) return step('Checks that $about$detail: no player started this, so $runs.');
    return step(plain ? 'Assumes $about$detail: ${result ? 'yes' : 'no'}; only a server can tell. ${capital(runs)}.' : 'Assumes $about$detail is $result; only a server can tell. $runs.');
  }

  /// The flag or stage a step names, as it stands now.
  Object? _kept(BehaviorAsk ask, String owner) {
    final JsonMap arguments = ask.arguments;
    final BehaviorSubject whose = (npc: asString(arguments['npc']) ?? ask.subject.npc, player: asString(arguments['player']) ?? ask.subject.player);
    return memory.read(BehaviorMemory.key(owner, asString(arguments['scope']) ?? 'player', asString(arguments['name']) ?? '', whose));
  }

  // --- actions --------------------------------------------------------------------

  DryRunStep _foreign(BehaviorAsk ask) => DryRunStep(
    path: ask.path,
    tick: ask.tick,
    depth: ask.depth,
    outcome: DryRunOutcome.serverOnly,
    text: '${nodeSummary(ask.node, names: names)}. A module capability; server only, not run.',
  );

  /// The line of a step that ran; [event] is what it left for the stage.
  DryRunStep _done(BehaviorAsk ask, StageEvent? event) {
    final JsonMap arguments = ask.arguments, values = event?.values ?? const <String, Object?>{};
    DryRunStep step(
      String text, {
      DryRunOutcome outcome = DryRunOutcome.previewed,
      String? speech,
      String? prompt,
      List<DryRunOption> options = const <DryRunOption>[],
      String? dialogue,
      String? animation,
      (double, double, double)? target,
      JsonMap? sample,
    }) => DryRunStep(
      path: ask.path,
      tick: ask.tick,
      depth: ask.depth,
      outcome: outcome,
      text: _of(text, ask),
      speech: speech,
      prompt: prompt,
      options: options,
      dialogue: dialogue,
      animation: animation,
      target: target,
      sample: sample,
    );
    final String near = 'everyone within ${_number(values['radius']) ?? '16'} blocks', heard = <String>[
      if (arguments['atPlayer'] case final String at when at != ask.subject.player) ' at another player',
      if (values.containsKey('radius')) ' to $near' else if (values['player'] != ask.subject.player) ' to another player',
    ].join();
    switch (ask.capability) {
      case 'animus:say':
        final String audience = values.containsKey('radius') ? near : 'the player';
        return step(values['chat'] == true ? 'Says to $audience:' : 'Says over its head:', speech: asString(values['text']));
      case 'animus:message':
        final String to = switch (values['to']) {
          'all' => 'every player',
          'world' => 'everyone in the world',
          'nearby' => near,
          'console' => 'the console',
          _ => 'the player',
        };
        return step('Messages $to:', speech: asString(values['text']));
      case 'animus:actionbar':
        return step('Shows on the action bar:', speech: asString(values['text']));
      case 'animus:title':
        return step('Shows a title:', speech: <String>[?asString(values['title']), ?asString(values['subtitle'])].join(' / '));
      case 'animus:bossbar':
        final String title = _shown(values['title']), id = '${values['id']}';
        final double? progress = asDouble(values['progress']);
        return step(values['remove'] == true ? 'Takes boss bar $id away.' : 'Shows boss bar $id${title.isEmpty ? '' : ': $title'}${progress == null ? '' : ', ${_number(progress * 100)} % full'}.');
      case 'animus:sidebar':
        final List<String> lines = jsonStrings(values['lines']);
        return step(
          values.containsKey('lines') ? 'Shows the sidebar ${_shown(values['title'])}${lines.isEmpty ? '' : ': ${lines.where((String line) => line.trim().isNotEmpty).map(_shown).join(', ')}'}.' : 'Takes the sidebar away.',
        );
      case 'animus:choices':
        final String dialogue = asString(values['id']) ?? '?';
        return step(
          'Asks the player ($dialogue):',
          prompt: asString(values['prompt']),
          dialogue: dialogue,
          options: <DryRunOption>[
            for (final JsonMap option in asList(values['options']).map(asMap))
              if (asString(option['id']) case final String id) DryRunOption(id, asString(option['text']) ?? id),
          ],
        );
      case 'animus:navigate':
        final Object? at = values['at'];
        final String goes = switch (values['mode']) {
          'fly' => 'Flies',
          'swim' => 'Swims',
          _ => 'Walks',
        };
        final String where = values.containsKey('route')
            ? 'Follows route ${_document(DocumentKind.route, values['route'])}'
            : '$goes to ${arguments['anchor'] == null ? _place(at) : 'anchor ${arguments['anchor']}'}';
        return step(
          '$where${values['wait'] == true ? ' and waits to arrive' : ''}.',
          target: at is List<double> ? (at[0], at[1], at[2]) : null,
        );
      case 'animus:stop-navigation':
        return step('Stops walking.');
      case 'animus:play-recording':
        final String how = switch (values['playback']) {
          'once' => ' once',
          'loop' => ' in a loop',
          'pingpong' => ' back and forth',
          _ => '',
        };
        return step('Plays recording ${_document(DocumentKind.recording, values['recording'])}$how${values['wait'] == true ? ' and waits for its end' : ''}.');
      case 'animus:resume-patrol':
        return step('Goes on with its own route or recording.');
      case 'animus:look':
        return step('Turns to look at ${values.containsKey('at') ? _place(values['at']) : 'the player'}.');
      case 'animus:look-close':
        return step(switch (values['lineOfSight']) {
          _ when values['enabled'] == false => 'Stops turning to players.',
          true => 'Turns to players who come near and are in sight.',
          false => 'Turns to players who come near, in sight or not.',
          _ => 'Turns to players who come near.',
        });
      case 'animus:play-sound':
        return step('Plays sound ${plain ? soundName('${values['sound']}').toLowerCase() : values['sound']}$heard.');
      case 'animus:spawn-particle':
        return step('Shows ${_number(values['count'])} ${plain ? particleName('${values['particle']}').toLowerCase() : values['particle']} particles$heard.');
      case 'animus:explode':
        return step(
          <String>[
            'Sets off an explosion of power ${_number(values['power'])}${values.containsKey('at') ? ' at ${_place(values['at'])}' : ''}${values['world'] == null ? '' : ' in ${values['world']}'}',
            if (arguments['fire'] == true) 'with fire',
            if (arguments['breakBlocks'] == true) 'breaking blocks',
          ].join(', '),
        );
      case 'animus:play-animation':
        final String animation = asString(values['animation']) ?? '?';
        return step('Plays animation ${_document(DocumentKind.animation, animation)} on layer ${_number(values['layer'])}.', animation: animation);
      case 'animus:stop-animation':
        return step(values.containsKey('layer') ? 'Stops the animation on layer ${values['layer']}.' : 'Stops its animation and returns to idle.');
      case 'animus:animate':
        return step('Plays the ${_word(values['animation'])} motion.');
      case 'animus:pose':
        return step('Takes the ${values['pose']} pose.');
      case 'animus:set-attribute':
        return step(values.containsKey('value') ? 'Sets its ${_word(values['attribute'])} to ${_number(values['value'])}.' : 'Returns to its defined ${_word(values['attribute'])}.');
      case 'animus:set-equipment':
        final Object? item = values['item'];
        return step(item == null ? 'Clears its ${_word(values['slot'])} slot.' : 'Holds ${_item(item)} in its ${_word(values['slot'])} slot.');
      case 'animus:set-appearance':
        final String change = <String>[if (values['name'] != null) 'name to ${_shown(values['name'])}', if (values['skin'] != null) 'skin'].join(' and ');
        return step(values['reset'] == true ? 'Returns to its defined name and skin.' : 'Changes its $change.');
      case 'animus:set-flag':
        final int? seconds = asInt(arguments['expireSeconds']);
        return step(
          arguments['clear'] == true
              ? 'Clears flag ${_named(arguments)}.'
              : 'Sets flag ${_named(arguments)} to ${_value(arguments['value'] ?? true)}${seconds == null ? '' : ' for ${countOf(seconds, 'second')}'}.',
        );
      case 'animus:set-quest-state':
        final Object? stage = _kept(ask, BehaviorMemory.quests(ask.run.behaviorId));
        return step(
          arguments['random'] == null ? 'Sets quest ${_named(arguments)} to $stage.' : 'Sets quest ${_named(arguments)} to a random stage below ${arguments['random']}; the dry run uses $stage.',
        );
      case 'animus:advance-quest-state':
        return step('Advances quest ${_named(arguments)} to ${_kept(ask, BehaviorMemory.quests(ask.run.behaviorId))}.');
      case 'animus:open-gui':
        final DocumentKind kind = switch (values['kind']) {
          'menu' => DocumentKind.menu,
          'shop' => DocumentKind.shop,
          _ => DocumentKind.inventory,
        };
        return step(_for('Opens the ${values['kind']} GUI ${_document(kind, values['id'])} for the player.', ask));
      case 'animus:open-shop':
        return step(_for('Opens shop ${_document(DocumentKind.shop, values['id'])} for the player.', ask));
    }
    final String goes = switch (values['to']) {
      'npc' => 'to the NPC',
      _ when arguments['anchor'] != null => 'to anchor ${arguments['anchor']}',
      final String player => 'to ${player == ask.subject.player ? 'the player' : 'another player'}',
      _ => 'to ${_place(values['at'])}${values['world'] == null ? '' : ' in ${values['world']}'}',
    };
    final String faces = switch ((_number(values['yaw']), _number(values['pitch']))) {
      (final String yaw, final String? pitch) => ', facing ${<String>[yaw, ?pitch].join(' / ')}',
      (null, final String pitch) => ', facing up or down $pitch',
      _ => '',
    };
    if (ask.capability == 'animus:teleport' && values['target'] == 'npc') return step('Teleports the NPC $goes$faces.');
    final String quest = ': ${_document(DocumentKind.quest, values['quest'])}';
    final String detail = switch (ask.capability) {
      'animus:command' => ': ${_command(arguments)}',
      'animus:combat-control' => ': ${arguments['operation']}${arguments['target'] == null ? '' : ' ${arguments['target']}'}',
      'animus:build' => ': ${_built(values, arguments)}',
      'animus:teleport' => ' $goes$faces',
      'animus:give-item' => ': ${giftWords(arguments, item: _item, amount: asInt(values['amount']))}',
      'animus:take-item' => ': ${values['amount']} ${_item(values['item'])}',
      'animus:give-book' => ': ${_shown(values['title'])} by ${_shown(values['author'])}, ${jsonStrings(values['pages']).map(_shown).join(' / ')}',
      'animus:charge' => ': ${priceWords(arguments, item: _item)}',
      'animus:start-quest' => '$quest${values['force'] == true ? ', past its requirements' : ''}',
      'animus:advance-quest' => '$quest${values['stage'] == null ? '' : ', to stage ${values['stage']}'}',
      'animus:complete-quest' => '$quest${values['rewards'] == false ? ', without its rewards' : ''}',
      'animus:quest-objective' => '$quest, ${values['objective']} by ${values['amount']}',
      'animus:ray-trace' => ' within ${_number(values['range'])} blocks',
      'animus:read-block' => ' at ${locationWords('${values['location']}')}',
      _ => '',
    };
    final String does = _for(serverOnlyCapabilities[ask.capability]!, ask);
    final JsonMap? sample = _world.sample;
    return step(
      sample == null || sample.isEmpty ? '$does$detail. Server only; not run.' : '$does$detail. Server only; Test uses this sample result in ${ask.node['result']}:',
      outcome: DryRunOutcome.serverOnly,
      sample: sample == null || sample.isEmpty ? null : sample,
    );
  }

  /// [line] for the NPC that the step names, when that is another one.
  static String _of(String line, BehaviorAsk ask) {
    final Object? named = ask.arguments['npc'];
    return named == null || named == ask.subject.npc || !line.endsWith('.') ? line : '${line.substring(0, line.length - 1)} for another NPC.';
  }

  /// [line] for the player whom the step names, when that is another one.
  static String _for(String line, BehaviorAsk ask) {
    final Object? named = ask.arguments['player'];
    if (named == null || named == ask.subject.player) return line;
    return line.contains('the player') ? line.replaceFirst('the player', 'another player') : '$line for another player';
  }

  String _command(JsonMap arguments) {
    final List<String> given = <String>[if (arguments['asOperator'] == true) 'operator rights', ...jsonStrings(arguments['permissions'])];
    final int ticks = asInt(arguments['permissionTicks']) ?? 0;
    return '/${arguments['command']}${arguments['as'] == 'player' ? ' as the player' : ''}${given.isEmpty ? '' : ' with ${given.join(' and ')}'}${ticks == 0 ? '' : ' for ${_ticks(ticks)}'}';
  }

  String _built(JsonMap values, JsonMap arguments) {
    final String options = optionWords(arguments, named: const <String>{'operation', 'schematic', 'x', 'y', 'z', 'location'});
    return <String>[
      <String>['${values['operation']}', ?asString(values['schematic']), if (values.containsKey('at')) 'at ${_place(values['at'])}'].join(' '),
      if (options.isNotEmpty) options,
    ].join(', ');
  }

  /// Text of a bar or board without its codes.
  static String _shown(Object? text) => plainName(asString(text) ?? '') ?? '';
}
