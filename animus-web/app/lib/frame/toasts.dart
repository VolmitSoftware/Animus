import 'dart:async';
import 'dart:math' as math;

import 'package:arcane_ui/arcane_ui.dart';
import 'package:arcane_ui/workbench.dart';

import '../parts/firm.dart';
import 'editor_actions.dart' show contentId;
import 'editor_scope.dart';

/// Parts with buttons at the lower edge of the work. A toast stands above
/// them.
const String codeBarId = 'code-bar', characterBarId = 'character-bar', timelineId = 'timeline';
const List<String> _bars = <String>[codeBarId, characterBarId, timelineId];

/// A short answer to what somebody has just done.
final class Toast {
  const Toast(this.text, {required this.tone, this.act, this.onAct, this.onGone, this.overDrawer = false});

  final String text;
  final WorkTone tone;
  final String? act;
  final void Function()? onAct;

  /// Runs when it went and nobody took [act].
  final void Function()? onGone;

  /// It answers something in a drawer, which lies over the work.
  final bool overDrawer;
}

/// The answers, one at a time. What still needs an act is a reminder
/// instead.
final class Toasts {
  Toasts({required this.undo, required this.edits, required this.inDrawer, required this.changed});

  /// Takes the last change back, for [undoable].
  final void Function() undo;

  /// How many edits were asked for so far.
  final int Function() edits;

  /// Whether a drawer lies over the work.
  final bool Function() inDrawer;
  final void Function() changed;

  Toast? _shown;
  Timer? _end;
  int? _saidAt;

  Toast? get shown => _shown;

  /// Shows [text] for four seconds, or for eight with an [act] or a problem.
  /// It stands without a full stop. [onGone] runs once it went without its act.
  void say(String text, {WorkTone tone = WorkTone.neutral, String? act, void Function()? onAct, void Function()? onGone}) {
    final Toast? before = _shown;
    final Toast toast = _shown = Toast(
      text.endsWith('.') ? text.substring(0, text.length - 1) : text,
      tone: tone,
      act: onAct == null ? null : act,
      onAct: onAct == null
          ? null
          : () {
              _take();
              onAct();
            },
      onGone: onGone,
      overDrawer: inDrawer(),
    );
    // Some speak right before the edit they are about.
    _saidAt = null;
    scheduleMicrotask(() {
      if (identical(toast, _shown)) _saidAt = edits();
    });
    _run();
    changed();
    before?.onGone?.call();
  }

  /// Says what went or changed, with the way back.
  void undoable(String text) => say(text, act: 'Undo', onAct: undo);

  void _run() {
    _end?.cancel();
    if (_shown case final Toast toast) _end = Timer(Duration(seconds: toast.act != null || toast.tone == WorkTone.problem ? 8 : 4), dismiss);
  }

  /// It stays while the pointer or the focus rests on it.
  void hold(bool held) => held ? _end?.cancel() : _run();

  /// An answer is old with the next edit: its Undo would take back another
  /// one.
  void look() {
    if (_saidAt != null && _saidAt != edits()) dismiss();
  }

  void dismiss() => _take()?.onGone?.call();

  Toast? _take() {
    _end?.cancel();
    final Toast? toast = _shown;
    if (toast == null) return null;
    _shown = null;
    changed();
    return toast;
  }

  void dispose() => _end?.cancel();
}

/// Draws the answer at the lower edge of the work, above a bar that is fixed
/// there.
class ToastView extends StatefulWidget {
  const ToastView({super.key});

  @override
  State<ToastView> createState() => _ToastViewState();
}

class _ToastViewState extends State<ToastView> {
  final List<VoidCallback> _stops = <VoidCallback>[];
  bool _over = false, _inside = false;

  @override
  void didChangeDependencies() {
    final PageWindow window = PageWindow.of(context);
    _stop();
    _stops.addAll(<VoidCallback>[
      for (final String id in const <String>[contentId, ..._bars]) window.onSize(id, _moved),
      window.onResize(_moved),
    ]);
  }

  void _moved() {
    if (mounted && EditorScope.of(context).toasts.shown != null) setState(() {});
  }

  void _stop() {
    for (final VoidCallback stop in _stops) {
      stop();
    }
    _stops.clear();
  }

  @override
  void dispose() => _stop();

  void _hold({bool? over, bool? inside}) {
    final bool before = _over || _inside;
    _over = over ?? _over;
    _inside = inside ?? _inside;
    final bool held = _over || _inside;
    if (held != before) EditorScope.of(context).toasts.hold(held);
  }

  static const BoxStyle _place = BoxStyle(
    position: BoxPosition.fixed,
    layer: 60,
    display: BoxDisplay.flex,
    justify: BoxAlign.center,
    padding: Insets.symmetric(horizontal: Length.px(8)),
    catchesPointer: false,
  );
  static const BoxStyle _box = BoxStyle(
    display: BoxDisplay.flex,
    align: BoxAlign.center,
    columnGap: Length.px(8),
    minWidth: Length.zero,
    maxWidth: Length.px(520),
    minHeight: Length.px(38),
    padding: Insets.only(left: Length.px(12), right: Length.px(5), top: Length.px(4), bottom: Length.px(4)),
    corners: BoxCorners.all(Length.px(5)),
    catchesPointer: true,
    animation: BoxAnimation(<BoxFrame>[BoxFrame(0, BoxStyle(opacity: 0)), BoxFrame(1, BoxStyle(opacity: 1))], duration: WorkMotion.quick, curve: WorkMotion.curve),
    on: <BoxOn>[BoxOn(BoxWhen.reducedMotion, BoxStyle(animation: BoxAnimation.none))],
  );
  static const BoxStyle _words = BoxStyle(minWidth: Length.zero, padding: Insets.symmetric(vertical: Length.px(3)), wordBreaking: WordBreaking.breakWord);

  @override
  Widget build(BuildContext context) => Watch<(Toast?,)>(
        read: (Editor editor) {
          final Toast? toast = editor.toasts.shown;
          return (toast != null && editor.drawerOpen && !toast.overDrawer ? null : toast,);
        },
        also: _spot(),
        builder: (BuildContext context, Editor editor, (Toast?,) now) => StyledBox(
          // The regions stand on the page before their words come.
          semantics: BoxSemantics(role: now.$1?.tone == WorkTone.problem ? BoxRole.alert : BoxRole.status),
          children: <Widget>[if (now.$1 case final Toast toast) _toast(context, editor, toast)],
        ),
      );

  /// Left, right and bottom of the place, from the edges of the window.
  (double, double, double) _spot() {
    final PageWindow window = PageWindow.of(context);
    final BoxArea? work = window.areaOf(contentId);
    if (work == null) return (0, 0, WorkSize.footer + 10);
    double edge = work.bottom;
    for (final String id in _bars) {
      final BoxArea? bar = window.areaOf(id);
      // On a phone the character scrolls with the page.
      if (bar != null && bar.height > 0 && bar.bottom >= work.bottom - 2 && bar.top > work.top) edge = math.min(edge, bar.top);
    }
    return (work.left, window.width - work.right, window.height - edge + 10);
  }

  Widget _toast(BuildContext context, Editor editor, Toast toast) {
    final WorkColors c = WorkColors.of(context);
    final (double left, double right, double bottom) = _spot();
    final IconData? sign = switch (toast.tone) {
      WorkTone.success => ArcaneIcon.circleCheck,
      WorkTone.warning => ArcaneIcon.triangleAlert,
      WorkTone.problem => ArcaneIcon.circleX,
      WorkTone.neutral || WorkTone.accent => null,
    };
    return StyledBox(
      key: ValueKey<Object>(toast),
      id: 'toast',
      styles: const <BoxStyle>[_place],
      moving: BoxStyle(left: Length.px(left), right: Length.px(right), bottom: Length.px(bottom)),
      children: <Widget>[
        StyledBox(
          onHover: (bool over) => _hold(over: over),
          onFocus: (bool inside) => _hold(inside: inside),
          styles: <BoxStyle>[_box, BoxStyle(background: c.panel, border: BoxLines.all(BoxLine(1, c.border)))],
          children: <Widget>[
            if (sign != null) Firm(Icon.catalogue(sign, size: IconSize.sm, tint: c.inkOf(toast.tone))),
            StyledBox.text(toast.text, styles: const <BoxStyle>[_words]),
            if (toast.act case final String act) Button.outline(label: act, size: ButtonSize.sm, onPressed: toast.onAct),
            IconButton(icon: ArcaneIcon.x(size: IconSize.sm), semanticLabel: 'Dismiss alert', tooltip: 'Dismiss', size: ButtonSize.iconSm, onPressed: editor.toasts.dismiss),
          ],
        ),
      ],
    );
  }
}
