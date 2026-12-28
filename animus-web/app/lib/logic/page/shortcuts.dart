/// Every key the editor listens to. The frame answers those with an action;
/// the others belong to the part they are listed under.
library;

/// What a key does anywhere on the page.
enum PageKey {
  search('Mod+K', 'Search', also: <String>['/']),
  shortcuts('?', 'Shortcuts'),
  undo('Mod+Z', 'Undo'),
  redo('Mod+Shift+Z', 'Redo', also: <String>['Mod+Y']),
  save('Mod+S', 'Apply or save'),
  newFile('N', 'New file'),
  npcs('B', 'NPCs'),
  sideColumn('[', 'Show or hide the list'),
  dock(']', 'Show or hide the preview');

  const PageKey(this.keys, this.label, {this.also = const <String>[]});

  /// As `WorkShortcut` reads them: `Mod` is Cmd on a Mac and Ctrl elsewhere.
  final String keys;
  final String label;

  /// Other keys that do the same.
  final List<String> also;
}

/// Keys that work in one part of the editor: how they are pressed, and what
/// they do there.
typedef PartKey = (List<String> keys, String label);

/// The headings of the list, each with the keys of that part.
const Map<String, List<PartKey>> partKeys = <String, List<PartKey>>{
  'Lists and trees': <PartKey>[
    (<String>['Up', 'Down'], 'Move'),
    (<String>['Left', 'Right'], 'Close or open'),
    (<String>['Home', 'End'], 'First or last'),
    (<String>['Enter'], 'Open'),
    (<String>['F2'], 'Rename'),
    (<String>['Alt+Up', 'Alt+Down'], 'Move the row'),
    (<String>['Delete'], 'Remove'),
  ],
  'Several NPCs': <PartKey>[
    (<String>['Space'], 'Pick or drop one'),
    (<String>['Shift+Up', 'Shift+Down'], 'Pick a range'),
    (<String>['Mod+A'], 'Pick all'),
    (<String>['Escape'], 'Pick none'),
  ],
  'Text fields': <PartKey>[
    (<String>['Ctrl+Space'], 'Suggestions'),
    (<String>['Tab'], 'Take the suggestion'),
    (<String>['Escape'], 'Close the suggestions'),
  ],
  'Numbers': <PartKey>[
    (<String>['Up', 'Down'], 'One step'),
    (<String>['Shift+Up', 'Shift+Down'], 'Ten steps'),
    (<String>['Alt+Up', 'Alt+Down'], 'A tenth of a step'),
  ],
  'Conversation': <PartKey>[
    (<String>['Enter'], 'Add a line or an answer'),
    (<String>['Backspace'], 'Remove an empty line'),
    (<String>['Alt+Up', 'Alt+Down'], 'Move the step'),
    (<String>['Mod+D'], 'Duplicate'),
    (<String>['Mod+Enter'], 'Add what follows an answer'),
  ],
  'Steps of a behavior': <PartKey>[
    (<String>['Mod+C'], 'Copy the step'),
    (<String>['Mod+V'], 'Paste after the step'),
    (<String>['Mod+D'], 'Duplicate'),
  ],
  'Test': <PartKey>[
    (<String>['Mod+Enter'], 'Run'),
    (<String>['1', '8'], 'First to eighth answer'),
  ],
  'Maps and points': <PartKey>[
    (<String>['A'], 'Add a point'),
    (<String>['Up', 'Down', 'Left', 'Right'], 'Move the point'),
    (<String>['Delete'], 'Remove the point'),
  ],
  'Recording': <PartKey>[
    (<String>['Space'], 'Play or pause'),
    (<String>['Left', 'Right'], 'One tick'),
    (<String>['Shift+Left', 'Shift+Right'], 'One second'),
    (<String>['Home', 'End'], 'Start or end'),
  ],
  'Slots': <PartKey>[
    (<String>['Up', 'Down', 'Left', 'Right'], 'Move between slots'),
    (<String>['Delete'], 'Empty the slot'),
  ],
  'Timeline': <PartKey>[
    (<String>['Space'], 'Play or pause'),
    (<String>['Left', 'Right'], 'Move the keyframe'),
    (<String>['Delete'], 'Remove the keyframe'),
  ],
  '3D picture': <PartKey>[
    (<String>['Up', 'Down', 'Left', 'Right'], 'Turn'),
    (<String>['Shift+Up', 'Shift+Down', 'Shift+Left', 'Shift+Right'], 'Move'),
    (<String>['+', '-'], 'Zoom'),
    (<String>['0'], 'Reset the view'),
  ],
  'Town': <PartKey>[
    (<String>['W', 'A', 'S', 'D'], 'Walk'),
    (<String>['W', 'W'], 'Sprint'),
    (<String>['Space'], 'Jump'),
    (<String>['Shift'], 'Sneak'),
    (<String>['Enter'], 'Click the NPC ahead'),
    (<String>['1', '8'], 'First to eighth answer'),
  ],
};
