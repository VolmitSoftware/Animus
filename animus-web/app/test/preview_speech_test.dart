import 'package:animus_editor/logic/gui/gui_json.dart';
import 'package:animus_editor/logic/motion/speech.dart';
import 'package:test/test.dart';

import 'support/preview.dart';

Object? _answer(PreviewCase entry) => switch (entry.input['do']) {
  'line' => <String, Object?>{'line': speechLine(entry.input['speaker']! as String, entry.input['text']! as String)},
  'answers' => <String, Object?>{
    'parts': <Object?>[
      for (final AnswerPart part in answerParts(asList(entry.input['options'])))
        <String, Object?>{'text': part.text, 'answer': part.answer, 'hover': part.hover},
    ],
  },
  'cut' => <String, Object?>{'text': SpeechBubble.said(entry.input['text']! as String, ticks: 1, tick: 0).text},
  _ => <String, Object?>{'over': SpeechBubble.said('x', ticks: entry.integer('ticks'), tick: entry.integer('from')).over(entry.integer('tick'))},
};

void main() {
  test('should write speech, answers and bubbles as the plugin does', () => comparePreview('speech', _answer));
}
