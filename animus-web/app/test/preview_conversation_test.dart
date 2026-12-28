import 'dart:convert';

import 'package:animus_editor/logic/conversation/conversation_edit.dart';
import 'package:animus_editor/logic/conversation/conversation_json.dart';
import 'package:animus_editor/logic/conversation/conversation_model.dart';
import 'package:animus_editor/logic/gui/gui_json.dart';
import 'package:test/test.dart';

import 'support/preview.dart';

Object? _answer(PreviewCase entry) {
  final JsonMap input = entry.input;
  switch (input['do']) {
    case 'identifier':
      return identifierFrom(input['text']! as String, fallback: input['otherwise']! as String, length: entry.integer('length'));
    case 'freeId':
      return freeId(input['base']! as String, jsonStrings(input['taken']), length: entry.integer('length'));
  }
  final JsonMap behavior = asMap(input['behavior']);
  switch (readConversation(behavior)) {
    case ConversationMisfit(:final String path):
      return <String, Object?>{'misfit': path};
    case ConversationFits(conversation: final Conversation talk):
      final String written = jsonEncode(writeConversation(talk, behavior));
      return <String, Object?>{
        'entry': talk.entry,
        'start': javaConstant(talk.start.kind.name),
        if (talk.start.kind == ConversationStartKind.proximity) 'radius': talk.start.radius,
        'blocks': talk.blocks.keys.toList(),
        'dialogues': talk.dialogues.toList(),
        'triggers': talk.triggerIds.toList(),
        'routines': talk.routineNames.toList(),
        'unreached': unreachedBlocks(talk),
        if (written != jsonEncode(behavior)) 'written': written,
      };
  }
}

void main() {
  test('should read, write and name a conversation as the plugin does', () => comparePreview('conversation', _answer));
}
