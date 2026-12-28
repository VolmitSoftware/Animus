import 'package:arcane_ui/arcane_ui.dart';
import 'package:arcane_ui/workbench.dart';

import '../firm.dart';
import 'pick_list.dart';
import 'pick_popover.dart';

/// One thing that can be picked.
final class Pick<T extends Object> {
  const Pick(this.value, this.name, {this.note, this.detail, this.leading, this.group, this.words = const <String>[], this.disabled = false}) : unset = false;

  /// The pick that leaves the setting out of the file.
  const Pick.unset(this.value, [this.name = 'Not set'])
      : unset = true,
        note = null,
        detail = null,
        leading = null,
        group = null,
        words = const <String>[],
        disabled = false;

  final T value;
  final String name;

  /// A second line, such as why it cannot be picked.
  final String? note;

  /// A few words at the end of the row, such as the folder.
  final String? detail;
  final Widget? leading;

  /// The heading it stands under, or words at the end of its row while
  /// somebody searches. Picks of one group follow each other.
  final String? group;

  /// More words that find it, such as its id.
  final List<String> words;
  final bool disabled;

  /// A field shows it as muted as a placeholder.
  final bool unset;
}

/// Something else than picking, at the end of the list: "New shop", "Show all".
final class PickAct {
  const PickAct(this.label, this.icon, this.onPressed);

  final String label;
  final IconData icon;
  final VoidCallback onPressed;
}

/// The picks whose name, id or other words hold every word of [query]. The one
/// that is called exactly that comes first, then names that begin with it.
List<Pick<T>> findPicks<T extends Object>(List<Pick<T>> picks, String query) {
  final String whole = query.trim().toLowerCase();
  if (whole.isEmpty) return picks;
  final List<String> words = whole.split(RegExp(r'\s+'));
  final List<Pick<T>> same = <Pick<T>>[], starts = <Pick<T>>[], holds = <Pick<T>>[], rest = <Pick<T>>[];
  for (final Pick<T> pick in picks) {
    final String name = pick.name.toLowerCase();
    if (name == whole || '${pick.value}'.toLowerCase() == whole) {
      same.add(pick);
    } else if (name.startsWith(whole)) {
      starts.add(pick);
    } else if (name.contains(whole)) {
      holds.add(pick);
    } else {
      final String all = <String>[name, pick.detail ?? '', pick.group ?? '', ...pick.words].join(' ').toLowerCase();
      if (words.every(all.contains)) rest.add(pick);
    }
  }
  return <Pick<T>>[...same, ...starts, ...holds, ...rest];
}

/// A field that opens a list to pick from: files, people, sounds, blocks.
///
/// It looks like an [ArcaneSelect]. [picks] is only asked for while it is open.
class PickField<T extends Object> extends StatefulWidget {
  const PickField({
    required this.label,
    required this.picks,
    required this.onPicked,
    this.value,
    this.shown,
    this.id,
    this.leading,
    this.placeholder = 'Choose',
    this.onCleared,
    this.clearLabel = 'Clear',
    this.typed,
    this.free = false,
    this.acts,
    this.failed,
    this.onRetry,
    this.loading = false,
    this.nothing = 'Nothing found',
    this.disabled = false,
    this.adds = false,
    this.because,
    super.key,
  });

  /// What is picked, such as `Shop`. A screen reader hears it before the
  /// chosen name, and it is the title of the list on a phone.
  final String label;
  final List<Pick<T>> Function() picks;
  final ValueChanged<T> onPicked;
  final T? value;

  /// What the field shows for [value]; null shows the [placeholder].
  final String? shown;
  final String? id;
  final Widget? leading;
  final String placeholder;

  /// Takes the choice out. Null where one is needed.
  final VoidCallback? onCleared;
  final String clearLabel;

  /// Takes what was typed when nothing in the list is meant: gives the value
  /// for a text, or null while the text is none.
  final T? Function(String text)? typed;

  /// Whether any text is a value of its own, such as a world, so what was typed
  /// stands before the finds. An id that has to exist stands after them.
  final bool free;

  /// What else can be done, with the text that was searched for.
  final List<PickAct> Function(String query)? acts;

  /// Why the list is short, with a way to read it again.
  final String? failed;
  final VoidCallback? onRetry;
  final bool loading;
  final String nothing;
  final bool disabled;

  /// Adds the choice to something, so the button names the act and keeps no
  /// value: "Add behavior".
  final bool adds;

  /// Why nothing can be added now.
  final String? because;

  @override
  State<PickField<T>> createState() => _PickFieldState<T>();
}

class _PickFieldState<T extends Object> extends State<PickField<T>> {
  static const BoxStyle _line = BoxStyle(display: BoxDisplay.flex, align: BoxAlign.center, columnGap: Length.px(2), minWidth: Length.zero);
  static const BoxStyle _grow = BoxStyle(display: BoxDisplay.grid, grow: 1, basis: Length.zero, minWidth: Length.zero, corners: BoxCorners.all(Length.px(4)));
  // The insets of a button are wider than those of a select.
  static const BoxStyle _face = BoxStyle(display: BoxDisplay.flex, align: BoxAlign.center, columnGap: Length.px(6), grow: 1, minWidth: Length.zero, margin: Insets.only(left: Length.px(-2), right: Length.px(-4)));
  static const BoxStyle _name = BoxStyle(grow: 1, minWidth: Length.zero, display: BoxDisplay.block, textAlign: TextAlign.start, whiteSpace: WhiteSpace.nowrap, overflowX: BoxOverflow.hidden, ellipsis: true, fontSize: Length.px(13), weight: 400, on: <BoxOn>[BoxOn(BoxWhen.coarsePointer, BoxStyle(fontSize: Length.px(16)))]);

  late final String _own = 'pick-field-${_fields++}';
  String get _id => widget.id ?? _own;

  Button _trigger(BuildContext context) {
    final PickField<T> w = widget;
    if (w.adds) return Button(id: _id, label: w.label, icon: ArcaneIcon.plus(size: IconSize.sm), variant: ButtonVariant.outline, size: ButtonSize.sm, disabled: w.disabled || w.because != null, tooltip: w.because);
    final WorkColors c = WorkColors.of(context);
    return Button(
      id: _id,
      variant: ButtonVariant.outline,
      fullWidth: true,
      disabled: w.disabled,
      semanticLabel: '${w.label}, ${w.shown ?? w.placeholder}',
      child: StyledBox(
        tag: BoxTag.span,
        // A tooltip opens again when the list closes, and takes the Escape that is meant for the dialog.
        title: w.shown,
        styles: const <BoxStyle>[_face],
        children: <Widget>[
          if (w.leading case final Widget leading) Firm(leading),
          StyledBox.text(w.shown ?? w.placeholder, styles: <BoxStyle>[_name, if (w.shown == null) BoxStyle(color: c.muted)]),
          Firm(Icon.catalogue(ArcaneIcon.chevronDown, size: IconSize.sm, tint: c.muted)),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final PickField<T> w = widget;
    final Widget field = PickPopover(
      trigger: _trigger(context),
      field: _id,
      label: w.label,
      builder: (VoidCallback close) => PickList<T>(w, close),
    );
    if (w.adds) return field;
    return StyledBox(
      styles: const <BoxStyle>[_line],
      children: <Widget>[
        StyledBox(styles: <BoxStyle>[_grow, BoxStyle(background: WorkColors.of(context).editor)], children: <Widget>[field]),
        if (w.onCleared case final VoidCallback clear when w.shown != null && !w.disabled)
          IconButton(icon: ArcaneIcon.x(size: IconSize.sm), tooltip: '${w.clearLabel} ${w.label}', size: ButtonSize.iconSm, onPressed: clear),
      ],
    );
  }
}

int _fields = 0;
