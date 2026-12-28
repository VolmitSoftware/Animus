import '../../logic/gui/gui_expression.dart';

/// What a form knows about the window, the menu or the hologram around it.
final class GuiScope {
  const GuiScope({this.chest = false, this.names = ExpressionNames.standard, this.lists = const <String>[], this.pages = const <String>[], this.unavailable = const <String, String>{}});

  /// In a chest window. Otherwise in the world, as a menu is.
  final bool chest;

  /// The names that expressions can use.
  final ExpressionNames names;

  /// Named lists of actions of the file, that an action can run.
  final List<String> lists;

  /// Lists of the file whose pages an action can turn.
  final List<String> pages;

  /// Kinds of actions that do nothing here, with the reason.
  final Map<String, String> unavailable;

  /// The same place inside of a list, whose entry has the name [local].
  GuiScope withLocal(String local) => GuiScope(chest: chest, names: names.withLocal(local), lists: lists, pages: pages, unavailable: unavailable);

  String get _all => <String>['$chest', ...names.locals, '|', ...names.animations, '|', ...lists, '|', ...pages, '|', ...unavailable.keys].join('\n');

  @override
  bool operator ==(Object other) => identical(other, this) || other is GuiScope && other._all == _all;

  @override
  int get hashCode => _all.hashCode;
}
