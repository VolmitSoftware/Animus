/// A page outside a workspace that has nothing to show at its address: an
/// unknown address, or a server that is no longer paired. Its heading names
/// what is missing and one link goes back to the start page.
library;

import 'package:arcane_jaspr/arcane_jaspr.dart';
import 'package:jaspr/dom.dart' as dom;
import 'package:jaspr/jaspr.dart' show Component;

import '../services/browser.dart';
import '../ui/stack.dart';
import 'server/pair_copy.dart' show pairCommand;
import 'shell.dart' show mainId;

class MissingPage extends StatelessWidget {
  const MissingPage({required this.title, this.detail, this.code, super.key});

  /// The unknown address, shown as it was typed.
  const MissingPage.address(String address, {Key? key}) : this(title: 'Page not found', code: address, key: key);

  const MissingPage.unpaired({Key? key}) : this(title: 'Server not paired', detail: 'Run $pairCommand in game and open the link.', key: key);

  final String title;

  /// The one line the reader needs to get the page back.
  final String? detail;

  /// A value shown as typed: the address.
  final String? code;

  @override
  Widget build(BuildContext context) => dom.main_(
        id: mainId,
        classes: 'ui-start',
        attributes: const <String, String>{'tabindex': '-1', 'aria-labelledby': mainHeadingId, 'data-testid': 'missing-page'},
        <Widget>[
          Column(crossAxisAlignment: CrossAxisAlignment.start, spacing: 8, children: <Widget>[
            dom.h1(id: mainHeadingId, classes: 'ui-title', attributes: const <String, String>{'tabindex': '-1'}, <Widget>[Component.text(title)]),
            if (code case final String code) dom.code(classes: 'ui-missing-address', <Widget>[Component.text(code)]),
            if (detail case final String detail) mutedText(detail),
          ]),
          const Row(children: <Widget>[Button.link(label: 'All workspaces', href: '#/')]),
        ],
      );
}
