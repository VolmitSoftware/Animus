import 'package:arcane_ui/arcane_ui.dart' hide contrastRatio;

import '../logic/gui/gui_text.dart';
import '../logic/gui/text_contrast.dart' show contrastRatio, sceneOutline;
import '../mc/npc/mc_text.dart';
import 'game_colors.dart';

/// A text as players read it: codes and tags become colors and styles, and
/// `{{ }}` shows a sample.
class GameText extends StatelessWidget {
  const GameText(this.text, {this.item = false, this.sample = true, this.color = mcDefaultTextColor, this.on = GameColors.backdrop, this.size, this.oneLine = false, this.asInGame = false, super.key}) : runs = null;

  /// Text that was read before, such as one row of a hologram.
  const GameText.runs(List<McTextRun> this.runs, {this.on = GameColors.backdrop, this.size, this.oneLine = false, super.key})
      : text = '',
        asInGame = false,
        item = false,
        sample = true,
        color = mcDefaultTextColor;

  final String text;
  final List<McTextRun>? runs;

  /// Read as the name of an item, which is slanted until a code says else.
  final bool item;

  /// Fills `{{ }}` with sample values.
  final bool sample;

  /// The color of text without one, as 0xRRGGBB.
  final int color;

  /// The ground it stands on, which it draws itself. Transparent for a text
  /// on a ground that is there already, such as a window.
  final Color on;
  final double? size;

  /// Ends with dots where the row that it stands in has no more room.
  final bool oneLine;

  /// Leaves a color that does not read here as it is, for a picture of the
  /// text beside a form that has it in letters.
  final bool asInGame;

  static const BoxStyle _box = BoxStyle(display: BoxDisplay.inlineBlock, maxWidth: Length.full, padding: Insets.symmetric(horizontal: Length.px(6), vertical: Length.px(2)), corners: BoxCorners.all(Length.px(4)), wordBreaking: WordBreaking.breakWord, whiteSpace: WhiteSpace.preWrap);

  static const BoxStyle _bare = BoxStyle(textShadows: <Shade>[]);
  static const BoxStyle _short = BoxStyle(whiteSpace: WhiteSpace.pre, overflowX: BoxOverflow.hidden, ellipsis: true, minWidth: Length.zero);

  /// An outline makes letters readable, and a bracket or a » only thick.
  static final RegExp _letters = RegExp(r'[\p{L}\p{N}]', unicode: true);

  static final Map<(McTextRun, int), BoxStyle> _styles = <(McTextRun, int), BoxStyle>{};

  /// A color of the game that does not read on [ground] gets an outline.
  static BoxStyle _styleOf(McTextRun run, int ground) {
    final McTextRun look = McTextRun('', color: run.color, bold: run.bold, italic: run.italic, underlined: run.underlined, strikethrough: run.strikethrough);
    if (_styles.length > 2000) _styles.clear();
    return _styles[(look, ground)] ??= BoxStyle(
      color: GameColors.ofRun(run.color),
      weight: run.bold ? 700 : null,
      slant: run.italic ? FontStyle.italic : null,
      decoration: run.underlined ? TextDecoration.underline : (run.strikethrough ? TextDecoration.lineThrough : null),
      textShadows: contrastRatio(run.color, ground) >= 4.5 ? null : GameColors.outline(GameColors.ofRun(sceneOutline(run.color)), 1),
    );
  }

  @override
  Widget build(BuildContext context) {
    final int ground = GameColors.rgbOf(on.alpha == 0 ? GameColors.window : on);
    final List<McTextRun> read = runs ?? guiTextRuns(text, defaultColor: color, sample: sample, item: item);
    return StyledBox(
      tag: BoxTag.span,
      styles: <BoxStyle>[_box, if (oneLine) _short, if (on.alpha != 0) BoxStyle(background: on), if (size case final double size) BoxStyle(fontSize: Length.px(size))],
      children: <Widget>[
        for (final McTextRun run in read) StyledBox.text(run.obfuscated ? mcObfuscate(run.text) : run.text, tag: BoxTag.span, styles: <BoxStyle>[_styleOf(run, ground), if (asInGame || !run.text.contains(_letters)) _bare]),
      ],
    );
  }
}
