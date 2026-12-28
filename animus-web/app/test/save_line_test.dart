import 'package:animus_editor/logic/page/save_line.dart';
import 'package:arcane_ui/workbench.dart' show WorkTone;
import 'package:test/test.dart';

void main() {
  test('should say what the browser keeps', () {
    expect(browserSaveLine(unsaved: false, saving: false).text, 'Saved in this browser');
    expect(browserSaveLine(unsaved: false, saving: true), const SaveLine('Saving', busy: true));
    expect(browserSaveLine(unsaved: false, saving: false, stored: true).text, 'Saved');
    expect(browserSaveLine(unsaved: true, saving: true).tone, WorkTone.problem);
  });

  test('should say what waits, runs and went through on a server', () {
    expect(serverSaveLine(changes: 0).text, 'Everything applied');
    expect(serverSaveLine(changes: 1).text, '1 file not applied');
    expect(serverSaveLine(changes: 3).text, '3 files not applied');
    expect(serverSaveLine(changes: 3, work: 'Applying 3 files'), const SaveLine('Applying 3 files', busy: true));
    expect(serverSaveLine(changes: 0, applied: 3).text, 'Applied 3 files');
    expect(serverSaveLine(changes: 1, undone: 2).text, 'Undid 2 files');
    expect(serverSaveLine(changes: 0, read: 120, reading: 340).text, 'Reading 120 of 340');
    expect(serverSaveLine(changes: 0, read: 340, reading: 340).text, 'Everything applied');
    expect(serverSaveLine(changes: 2, unsaved: true).text, 'Not saved');
  });

  test('should name everything that stops Apply', () {
    expect(applyBlockedReason(problems: 0, serverChanged: 0), isNull);
    expect(applyBlockedReason(problems: 2, serverChanged: 0), 'Fix 2 files before Apply.');
    expect(applyBlockedReason(problems: 1, serverChanged: 3), 'Fix 1 file and compare 3 files before Apply.');
    expect(applyBlockedReason(problems: 0, serverChanged: 1), '1 file changed on the server. Compare it before Apply.');
    expect(applyBlockedReason(problems: 1, serverChanged: 0, commands: 2), 'Fix 1 file before Apply. 2 files need the permission Run commands.');
  });

  test('should tell the time of the end of a preview', () {
    expect(previewLine(null), 'Preview in game');
    expect(previewLine(DateTime(2026, 1, 4, 14, 20, 9)), 'Preview in game until 14:20');
  });
}
