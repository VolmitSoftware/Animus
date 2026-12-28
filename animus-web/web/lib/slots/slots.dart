import 'package:animus_editor/host/slots.dart';
import 'package:arcane_ui/arcane_ui.dart' show SlotRegistry;
import 'package:jaspr/jaspr.dart' show Component;

import '../stage/stage_canvas.dart';
import '../stage/stage_host.dart';
import 'drawing.dart';
import 'picture.dart';
import 'safe_slot.dart';
import 'screen_box.dart';

/// What the browser draws itself in the places that `host/slots.dart` names.
SlotRegistry<Component> browserSlots(StageCanvas canvas) {
  final SlotRegistry<Component> slots = SlotRegistry<Component>()
    ..register(pictureSlot, (PixelPicture picture) => SafeSlot(PictureBox(picture)))
    ..register(drawingSlot, (Drawing drawing) => SafeSlot(DrawingBox(drawing)))
    ..register(screenSlot, (ScreenView view) => SafeSlot(ScreenBox(view)));
  registerStage(slots, canvas);
  return slots;
}
