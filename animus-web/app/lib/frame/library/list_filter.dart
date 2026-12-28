import 'package:arcane_ui/arcane_ui.dart';
import 'package:arcane_ui/workbench.dart';

import '../../parts/form/choice_field.dart';
import '../../parts/form/on_off.dart';
import '../../parts/pick/pick_field.dart' show Pick, PickField;
import '../../screens/npc/value_chips.dart';
import '../editor_view.dart';

/// One tick under "Show", a choice under a heading of its own, or an order.
typedef FilterOption = ({String id, String label});

/// Further choices of a list, such as Folder or World, by the name that
/// `ListState.choices` has for them.
typedef FilterChoice = ({String id, String label, List<FilterOption> options});

/// The button beside the search of a list, with its order and what it shows.
/// It carries a dot while something is left out.
class ListFilterButton extends StatelessWidget {
  const ListFilterButton({required this.state, required this.onChanged, this.sorts = const <FilterOption>[], this.shows = const <FilterOption>[], this.choices = const <FilterChoice>[], this.tags = const <FilterOption>[], super.key});

  final ListState state;

  /// Runs after [state] was changed.
  final VoidCallback onChanged;

  /// Orders besides that by name. The menu has no Sort without one.
  final List<FilterOption> sorts;
  final List<FilterOption> shows;
  final List<FilterChoice> choices;

  /// Of these any number can be picked.
  final List<FilterOption> tags;

  static const BoxStyle _place = BoxStyle(position: BoxPosition.relative, display: BoxDisplay.inlineFlex, shrink: 0);
  static const BoxStyle _dot = BoxStyle(position: BoxPosition.absolute, top: Length.px(3), right: Length.px(3), catchesPointer: false);

  @override
  Widget build(BuildContext context) => StyledBox(styles: const <BoxStyle>[
        _place
      ], children: <Widget>[
        WorkPopover(
          trigger: Button.ghost(
            size: ButtonSize.iconSm,
            semanticLabel: state.filtered ? 'Filter, on' : 'Filter',
            tooltip: 'Filter',
            child: ArcaneIcon.listFilter(size: IconSize.sm),
          ),
          label: 'Filter',
          width: 300,
          builder: (VoidCallback close) => FilterFields(state: state, onChanged: onChanged, sorts: sorts, shows: shows, choices: choices, tags: tags),
        ),
        if (state.filtered) const StyledBox(styles: <BoxStyle>[_dot], children: <Widget>[WorkMark('Filter is on', tone: WorkTone.accent)]),
      ]);
}

class FilterFields extends StatefulWidget {
  const FilterFields({required this.state, required this.onChanged, required this.sorts, required this.shows, required this.choices, this.tags = const <FilterOption>[], super.key});

  final ListState state;
  final VoidCallback onChanged;
  final List<FilterOption> sorts, shows, tags;
  final List<FilterChoice> choices;

  @override
  State<FilterFields> createState() => _FilterFieldsState();
}

class _FilterFieldsState extends State<FilterFields> {
  void _change(void Function() edit) {
    setState(edit);
    widget.onChanged();
  }

  @override
  Widget build(BuildContext context) {
    final ListState state = widget.state;
    return WorkProperties(children: <Widget>[
      if (widget.sorts.isNotEmpty)
        WorkProperty(
          label: 'Sort',
          control: ChoiceField<String>(
            label: 'Sort',
            value: state.sort ?? '',
            options: <Pick<String>>[const Pick<String>('', 'Name'), for (final FilterOption each in widget.sorts) Pick<String>(each.id, each.label)],
            onChanged: (String id) => _change(() => state.sort = id.isEmpty ? null : id),
          ),
        ),
      for (final FilterOption each in widget.shows)
        WorkProperty(
          label: each.label,
          control: OnOff(
            label: each.label,
            value: state.filters.contains(each.id),
            onChanged: (bool on) => _change(() => on ? state.filters.add(each.id) : state.filters.remove(each.id)),
          ),
        ),
      for (final FilterChoice choice in widget.choices)
        if (choice.options.length > 1)
          WorkProperty(
            label: choice.label,
            control: ChoiceField<String>(
              label: choice.label,
              value: state.choices[choice.id] ?? '',
              options: <Pick<String>>[const Pick<String>('', 'All'), for (final FilterOption each in choice.options) Pick<String>(each.id, each.label)],
              beside: false,
              onChanged: (String id) => _change(() => id.isEmpty ? state.choices.remove(choice.id) : state.choices[choice.id] = id),
            ),
          ),
      if (widget.tags.isNotEmpty || state.tags.isNotEmpty)
        WorkProperty(
          label: 'Tags',
          control: ValueChips(
            label: 'Tags',
            chips: <ValueChip>[for (final String tag in state.tags) ValueChip(tag, onRemove: () => _change(() => state.tags.remove(tag)))],
            add: PickField<String>(
              label: 'Add tag',
              adds: true,
              nothing: 'No tag is called that',
              picks: () => <Pick<String>>[
                for (final FilterOption each in widget.tags)
                  if (!state.tags.contains(each.id)) Pick<String>(each.id, each.label),
              ],
              onPicked: (String tag) => _change(() => state.tags.add(tag)),
            ),
          ),
        ),
    ]);
  }
}
