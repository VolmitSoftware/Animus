/// Help beside a label: a square (i) button named "More info" (it often sits
/// inside a heading, whose name would otherwise repeat the label) and
/// described by the tip. A click, tap, Enter or Space opens the tip (one or
/// two sentences and a Docs link); hover and focus do not. It stays open
/// until Escape, a second press, a press elsewhere or focus leaving it, and
/// its Docs link exists only while it is open. Built on shadcn's hover card,
/// so the tip is a neutral popover surface.
library;

import 'dart:js_interop';

import 'package:arcane_jaspr/arcane_jaspr.dart';
import 'package:jaspr/dom.dart' as dom;
import 'package:jaspr/jaspr.dart' show Component, InheritedComponent;
import 'package:web/web.dart' as web;

import '../config/docs_links.dart';
import '../logic/help_text.dart';

/// The wiki page a tip without its own link points at: the page of the
/// document kind being edited.
class DocsScope extends InheritedComponent {
  const DocsScope({required this.link, required super.child, super.key});

  final DocLink link;

  static DocLink of(BuildContext context) => context.dependOnInheritedComponentOfExactType<DocsScope>()?.link ?? Docs.editor;

  @override
  bool updateShouldNotify(DocsScope oldComponent) => oldComponent.link.url != link.url;
}

int _nextTipId = 0;

class InfoButton extends StatefulWidget {
  const InfoButton({required this.tip, this.docs, super.key});

  /// One or two short sentences; longer text is cut to two.
  final String tip;

  /// The wiki heading; null uses the surrounding [DocsScope].
  final DocLink? docs;

  @override
  State<InfoButton> createState() => _InfoButtonState();
}

class _InfoButtonState extends State<InfoButton> {
  final String _id = 'animus-tip-${_nextTipId++}';
  bool _open = false;

  web.Element? get _wrap => web.document.getElementById('$_id-wrap');

  bool _inside(web.EventTarget? target) {
    final web.Element? wrap = _wrap;
    return wrap != null && target != null && target.isA<web.Node>() && wrap.contains(target as web.Node);
  }

  void _click() => _setOpen(!_open);

  void _setOpen(bool open, {bool refocus = false}) {
    if (open == _open) return;
    if (refocus && _inside(web.document.activeElement)) {
      (_wrap?.querySelector('[data-animus-info]') as web.HTMLElement?)?.focus();
    }
    _listen(open);
    if (mounted) setState(() => _open = open);
  }

  /// Escape, a press outside the tip and its button, and focus leaving them
  /// close it. Escape is caught on the window before the hover card's own
  /// handler.
  JSFunction? _escape;
  JSFunction? _press;

  void _listen(bool on) {
    final JSFunction? escape = _escape, press = _press;
    if (escape != null) web.window.removeEventListener('keydown', escape, web.EventListenerOptions(capture: true));
    if (press != null) web.document.removeEventListener('pointerdown', press, web.EventListenerOptions(capture: true));
    _escape = null;
    _press = null;
    if (!on) return;
    final JSFunction nextEscape = ((web.KeyboardEvent event) {
      if (event.key != 'Escape' || !_open) return;
      event.preventDefault();
      event.stopPropagation();
      _setOpen(false, refocus: true);
    }).toJS;
    final JSFunction nextPress = ((web.Event event) {
      if (!_inside(event.target)) _setOpen(false);
    }).toJS;
    _escape = nextEscape;
    _press = nextPress;
    web.window.addEventListener('keydown', nextEscape, web.AddEventListenerOptions(capture: true));
    web.document.addEventListener('pointerdown', nextPress, web.AddEventListenerOptions(capture: true));
  }

  void _focusOut(web.Event event) {
    final web.EventTarget? next = (event as web.FocusEvent).relatedTarget;
    if (_open && next != null && !_inside(next)) _setOpen(false);
  }

  @override
  void dispose() {
    _listen(false);
    super.dispose();
  }

  /// A form rebuilds every tip on each keystroke; one whose text and page
  /// did not change keeps what it drew.
  @override
  bool shouldRebuild(InfoButton newComponent) => newComponent.tip != component.tip || newComponent.docs?.url != component.docs?.url;

  @override
  Widget build(BuildContext context) {
    final String url = (component.docs ?? DocsScope.of(context)).url;
    // The text describes the button whether the tip shows or not; the rest
    // of the body is built only while it is open.
    final Widget text = dom.span(id: '$_id-text', <Widget>[Component.text(tipText(component.tip))]);
    return dom.span(
      id: '$_id-wrap',
      classes: 'animus-info${_open ? ' is-open' : ''}',
      events: <String, void Function(web.Event)>{'focusout': _focusOut},
      // The library's 32 px icon button takes no more room than its 16 px
      // glyph: its box meets the label, the glyph 8 px after it, never
      // making a heading taller.
      styles: _snug,
      <Widget>[
        // Only the button opens and closes the tip: the hover card's own
        // requests from hover, focus and leaving are ignored.
        ArcaneHoverCard(
          id: _id,
          isOpen: _open,
          onOpenChange: (bool _) {},
          closeDelay: 150,
          position: FloatingPosition.bottomStart,
          showArrow: false,
          offset: 6,
          maxWidth: 288,
          trigger: Button.ghost(
            icon: ArcaneIcon.info(size: IconSize.sm),
            size: ButtonSize.iconSm,
            attributes: <String, String>{'data-animus-info': '', 'aria-label': 'More info', 'aria-describedby': '$_id-text', 'aria-expanded': '$_open'},
            onPressed: _click,
          ),
          content: dom.div(classes: 'animus-info-tip', <Widget>[
            if (_open)
              // Labels round the button may not wrap; the tip's text does.
              Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, spacing: 8, style: const ArcaneStyleData(whiteSpace: WhiteSpace.normal), children: <Widget>[
                text,
                Button.link(label: 'Docs', href: url, size: ButtonSize.sm, attributes: const <String, String>{'target': '_blank', 'rel': 'noopener'}),
              ])
            else
              text,
          ]),
        ),
      ],
    );
  }
}

/// [label] followed by its (i) button, or [label] alone without a tip.
const dom.Styles _snug = dom.Styles(raw: <String, String>{'margin': '-0.5rem'});

class TipLabel extends StatelessWidget {
  const TipLabel({required this.label, this.tip, this.docs, super.key});

  final Widget label;
  final String? tip;
  final DocLink? docs;

  @override
  Widget build(BuildContext context) {
    final String? tip = this.tip;
    if (tip == null || tip.trim().isEmpty) return label;
    return dom.span(classes: 'animus-tip-label', <Widget>[label, InfoButton(tip: tip, docs: docs)]);
  }
}
