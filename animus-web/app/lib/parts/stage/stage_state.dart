import 'dart:async';

import 'package:arcane_ui/arcane_ui.dart';
import 'package:arcane_ui/workbench.dart';

import '../../services/model_pack.dart';
import 'stage_controller.dart';

/// Why a stage shows nothing.
enum StageState { ready, loading, noWebGl, lost, missing, offline }

StageState stageStateOf(StageController stage) => switch ((stage.fault, stage.models)) {
      (StageFault.noWebGl, _) => StageState.noWebGl,
      (StageFault.lost, _) => StageState.lost,
      (null, ModelPack(failure: ModelPackFailure.missing)) => StageState.missing,
      (null, ModelPack(failure: ModelPackFailure.network)) => StageState.offline,
      (null, ModelPack(loading: true)) => StageState.loading,
      _ => StageState.ready,
    };

/// Stands over the picture while there is none, with the way out of it.
class StageCover extends StatelessWidget {
  const StageCover(this.stage, this.state, {this.still, super.key});

  final StageController stage;
  final StageState state;

  /// What a browser without 3D shows instead, such as the face or the item.
  final Widget? still;

  static const BoxStyle _box = BoxStyle(position: BoxPosition.absolute, top: Length.zero, right: Length.zero, bottom: Length.zero, left: Length.zero, display: BoxDisplay.flex, direction: FlexDirection.column, align: BoxAlign.center, justify: BoxAlign.center, rowGap: Length.px(12), layer: 3);
  static const BoxStyle _line = BoxStyle(display: BoxDisplay.flex, align: BoxAlign.center, columnGap: Length.px(4));

  void _retry() => unawaited(stage.models?.retry().then<void>((ModelPackData _) {}, onError: (Object _) {}));

  @override
  Widget build(BuildContext context) {
    final WorkColors c = WorkColors.of(context);
    return StyledBox(
      styles: <BoxStyle>[_box, BoxStyle(background: c.inset)],
      children: switch (state) {
        StageState.ready => const <Widget>[],
        StageState.loading => const <Widget>[WorkLoading('Loading the 3D models')],
        StageState.noWebGl => <Widget>[
            ?still,
            StyledBox(styles: const <BoxStyle>[
              _line
            ], children: <Widget>[
              StyledBox.text('This browser cannot draw 3D', styles: <BoxStyle>[BoxStyle(color: c.muted)]),
              const WorkTip('Turn on hardware acceleration in the settings of the browser and start it again.'),
            ]),
          ],
        StageState.lost => <Widget>[
            WorkEmpty.failed(title: 'The 3D view stopped', actions: <Widget>[Button.outline(label: 'Show again', size: ButtonSize.sm, onPressed: stage.showAgain)]),
          ],
        StageState.missing => <Widget>[
            WorkEmpty.failed(title: 'The 3D models are missing from this site', actions: <Widget>[Button.outline(label: 'Retry', size: ButtonSize.sm, onPressed: _retry)]),
          ],
        StageState.offline => <Widget>[
            WorkEmpty.failed(title: 'The 3D models did not download', actions: <Widget>[Button.outline(label: 'Retry', size: ButtonSize.sm, onPressed: _retry)]),
          ],
      },
    );
  }
}
