import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:animus_editor/logic/bbmodel_import.dart';
import 'package:animus_editor/logic/rig_edit.dart';
import 'package:animus_editor/model/document_kind.dart';
import 'package:arcane_ui_test/arcane_ui_test.dart';
import 'package:test/test.dart';

import '../../support/page.dart';
import 'stage_page.dart';

void main() {
  final Uint8List robot = File('test/fixtures/bbmodel/robot.bbmodel').readAsBytesSync();
  final List<String> warnings = importBbmodel(robot, rigId: 'imported:robot').warnings;

  Future<TestPage> import(String name, Uint8List bytes, {double width = 1440}) async {
    final TestPage page = await TestPage.open(files: townOf('rig_editor'), at: '/rig/town:golem', width: width, advanced: true);
    page.driver.desk.picks.add(<PageFile>[PageFile.memory(name, bytes)]);
    await page.openMenu('More for this file');
    await page.pick('Import .bbmodel');
    await page.settle();
    return page;
  }

  for (final double width in <double>[1440, 390]) {
    test('An imported model opens with its notes under Problems, at ${width.round()} px', () async {
      expect(warnings, isNotEmpty);
      final TestPage page = await import('robot.bbmodel', robot, width: width);
      expect(page.address, startsWith('/rig/'));
      expect(page.address, contains('robot'));
      final String id = Uri.decodeComponent(page.address.substring('/rig/'.length));
      expect(bonesOf(page.json(DocumentKind.rig, id)! as JsonMap), isNotEmpty);
      page.driver.tab(RegExp('^Problems')).tap();
      await page.settle();
      for (final String each in warnings) {
        page.driver.text(RegExp(RegExp.escape(each.substring(0, 20)))).mustExist();
      }
      page.driver.mustBeSound();
      await page.close();
    });
  }

  test('A file that is no model says why, and nothing is added', () async {
    final TestPage page = await import('notes.bbmodel', utf8.encode('{"meta": 1'));
    expect(page.address, '/rig/town:golem');
    page.driver.text(RegExp('^Not imported: ')).mustExist();
    await page.close();
  });
}
