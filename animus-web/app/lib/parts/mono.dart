import 'package:arcane_ui/arcane_ui.dart';
import 'package:arcane_ui/workbench.dart';

final Expando<BoxStyle> _kept = Expando<BoxStyle>('mono');

/// The letters of ids, addresses and paths.
BoxStyle monoOf(WorkColors c) => _kept[c] ??= BoxStyle(fonts: <String>[c.theme.typefaces.mono, 'ui-monospace', 'Menlo', 'monospace'], fontSize: const Length.px(11.5));
