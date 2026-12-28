import 'package:animus_editor/state/workspace_records.dart';
import 'package:test/test.dart';

import 'support/held_records.dart';
import 'support/memory_host.dart';
import 'support/page.dart';

void main() {
  test('should stop saying Saving when edits were made while one was written', () async {
    late final HeldRecords records;
    final TestPage page = await TestPage.open(at: '/npc/examples%2Fgreeter', hostOf: (String address, WorkspaceRecords made) => MemoryHost(address: address, records: records = HeldRecords(made), folder: siteFolder));
    addTearDown(page.close);

    page.driver.field('Name').edit('One');
    await page.settle();
    page.driver.text('Saving').mustExist();
    page.driver.field('Name').edit('One and two');
    await page.settle();

    records.let();
    await page.settle();
    records.let();
    await page.settle();
    page.driver.text('Saved in this browser').mustExist();
  });
}
