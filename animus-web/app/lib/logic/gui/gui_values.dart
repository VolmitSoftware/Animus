/// What one viewer's conditions, texts and lists read in a window, a hologram
/// or a menu. Without [GuiValues.assumes] everything answers as the plugin does.
library;

import 'gui_expr.dart';
import 'gui_expression.dart';

final class GuiValues {
  const GuiValues(this.scope, {this.assumes = false, this.animated, this.decided});

  /// The sample viewer of the editor: what only the server knows counts as met,
  /// so its component is drawn.
  GuiValues.sample({Map<String, Object?> extra = const <String, Object?>{}, String Function(String raw)? animated})
    : this(GuiSampleScope(extra: extra), assumes: true, animated: animated);

  final PExprScope scope;
  final bool assumes;

  /// Names that [scope] has all of. What fails on them is not assumed.
  final RegExp? decided;

  /// Puts the frame of now in place of each `|animation.<id>|`.
  final String Function(String raw)? animated;

  /// The value of [source]; null when it fails.
  Object? value(String source) => sampleValue(source, scope: scope);

  /// A `show` or `when`.
  bool holds(Object? condition) => switch (condition) {
    null => true,
    final bool flag => flag,
    final String source => guiFlag(value(source)) ?? assumed(source),
    _ => assumes,
  };

  /// What counts for a [source] that has no answer here.
  bool assumed(String source) => assumes && !(decided?.hasMatch(source) ?? false);

  String text(String raw) => renderTemplate(animated == null ? raw : animated!(raw), scope: scope);

  /// The entries of a list; null when [source] fails or is no list.
  List<Object?>? list(String source) => switch (value(source)) {
    final List<Object?> entries => entries,
    _ => null,
  };

  /// The same values with [name] standing for [local], as a list's entry.
  GuiValues withLocal(String name, Object? local) => GuiValues(_Local(scope, name, local), assumes: assumes, animated: animated, decided: decided);
}

final class _Local implements PExprScope {
  const _Local(this.base, this.name, this.value);

  final PExprScope base;
  final String name;
  final Object? value;

  @override
  Object? variable(String dottedName) => dottedName == name ? value : base.variable(dottedName);

  @override
  Object? call(String name, List<Object?> args) => base.call(name, args);
}
