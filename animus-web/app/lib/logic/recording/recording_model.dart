/// Performance recordings (`recordings/<id>.json`), read for display: the
/// frames as poses in world space, the events, and a summary. The Java
/// `RecordingDocument` defines the format and stays authoritative, so this reader is lenient and skips what it cannot
/// read instead of refusing the file.
library;

import 'dart:convert';
import 'dart:math' as math;

import '../gui/gui_json.dart';
import '../minecraft_ids.dart';
import '../motion/place.dart';

/// Server ticks per second.
const int recordingTicksPerSecond = 20;

/// The playback tick after [elapsedMilliseconds] of wall time at [speed]
/// recorded ticks per server tick, held at [durationTicks]. Playback adds the
/// time since its last update, so late or skipped timer callbacks under load
/// do not slow it down.
double advanceRecordingTick(double tick, double elapsedMilliseconds, double speed, int durationTicks) =>
    math.min(tick + math.max(0, elapsedMilliseconds) * recordingTicksPerSecond / 1000 * speed, durationTicks.toDouble());

/// The `flags` bits of a frame, in bit order.
const List<(int, String)> recordingFlags = <(int, String)>[
  (1, 'on ground'),
  (2, 'sneaking'),
  (4, 'sprinting'),
  (8, 'swimming'),
  (16, 'gliding'),
  (32, 'jumping'),
];

/// The names of the bits set in [flags].
List<String> recordingFlagNames(int flags) => <String>[
      for (final (int bit, String name) in recordingFlags)
        if (flags & bit != 0) name,
    ];

/// Where the recording started.
class RecordingOrigin {
  const RecordingOrigin(this.x, this.y, this.z, this.yaw, this.pitch);

  final double x;
  final double y;
  final double z;
  final double yaw;
  final double pitch;
}

/// One frame: `[tick, dx, dy, dz, yaw, pitch, flags]`, position relative to
/// the origin.
class RecordingFrame {
  const RecordingFrame(this.tick, this.dx, this.dy, this.dz, this.yaw, this.pitch, this.flags);

  final int tick;
  final double dx;
  final double dy;
  final double dz;
  final double yaw;
  final double pitch;
  final int flags;

  static RecordingFrame? fromJson(Object? value) {
    final List<Object?> list = asList(value);
    if (list.length != 7 || list.any((Object? item) => item is! num)) return null;
    final int? tick = asInt(list[0]);
    final int? flags = asInt(list[6]);
    if (tick == null || flags == null) return null;
    double at(int index) => (list[index]! as num).toDouble();
    // The server reads places in hundredths of a block and angles in half degrees.
    double place(int index) => (at(index) * 100 + .5).floorToDouble() / 100;
    double angle(int index) => (at(index) * 2 + .5).floorToDouble() / 2;
    return RecordingFrame(tick, place(1), place(2), place(3), angle(4), angle(5), flags);
  }
}

/// One event: `swing`, `equipment` or `use`, with its fields.
class RecordingEvent {
  const RecordingEvent(this.tick, this.type, this.json);

  final int tick;
  final String type;
  final JsonMap json;

  String? get slot => asString(json['slot']);

  /// The equipment item id, or null for an emptied slot.
  String? get item => _id(asMap(json['item'])['id']);
  String? get block => _id(json['block']);

  static String? _id(Object? written) => written is String ? normalizeMinecraftId(written) : null;
}

/// A pose in world space at one tick.
class RecordingPose {
  const RecordingPose(this.x, this.y, this.z, this.yaw, this.pitch, this.flags);

  final double x;
  final double y;
  final double z;
  final double yaw;
  final double pitch;
  final int flags;

  /// The way to [other]: straight, the short way round, and with these flags.
  RecordingPose toward(RecordingPose other, double part) {
    double between(double from, double to) => from + (to - from) * part;
    return RecordingPose(
      between(x, other.x),
      between(y, other.y),
      between(z, other.z),
      wrapDegrees(yaw + _turn(yaw, other.yaw) * part),
      between(pitch, other.pitch),
      flags,
    );
  }

  static double _turn(double from, double to) {
    final double turn = (to - from).remainder(360);
    return turn > 180
        ? turn - 360
        : turn < -180
        ? turn + 360
        : turn;
  }
}

class Recording {
  const Recording({
    required this.world,
    required this.recordedBy,
    required this.origin,
    required this.sampleTicks,
    required this.durationTicks,
    required this.revision,
    required this.frames,
    required this.events,
    this.speed = 1,
  });

  final String? world;
  final String? recordedBy;
  final RecordingOrigin origin;
  final int? sampleTicks;
  final int durationTicks;
  final int? revision;

  /// Recorded ticks in one tick of the game.
  final double speed;

  /// Readable frames in file order; unreadable ones are left out.
  final List<RecordingFrame> frames;
  final List<RecordingEvent> events;

  /// Null when [json] is not an object.
  static Recording? parse(Object? json) {
    if (json is! Map<String, Object?>) return null;
    final JsonMap origin = asMap(json['origin']);
    final List<RecordingFrame> frames = <RecordingFrame>[
      for (final Object? frame in asList(json['frames']))
        if (RecordingFrame.fromJson(frame) case final RecordingFrame read) read,
    ];
    final List<RecordingEvent> events = <RecordingEvent>[
      for (final Object? event in asList(json['events']))
        if (asInt(asMap(event)['tick']) case final int tick) RecordingEvent(tick, asString(asMap(event)['type']) ?? 'unknown', asMap(event)),
    ];
    return Recording(
      world: asString(json['world']),
      recordedBy: asString(json['recordedBy']),
      origin: RecordingOrigin(
        asDouble(origin['x']) ?? 0,
        asDouble(origin['y']) ?? 0,
        asDouble(origin['z']) ?? 0,
        asDouble(origin['yaw']) ?? 0,
        asDouble(origin['pitch']) ?? 0,
      ),
      sampleTicks: asInt(json['sampleTicks']),
      durationTicks: asInt(json['durationTicks']) ?? (frames.isEmpty ? 0 : frames.last.tick),
      revision: asInt(json['revision']),
      frames: frames,
      events: events,
      speed: asDouble(json['speed']) ?? 1,
    );
  }

  RecordingPose _pose(RecordingFrame frame, double yaw) =>
      RecordingPose(origin.x + frame.dx, origin.y + frame.dy, origin.z + frame.dz, yaw, frame.pitch, frame.flags);

  /// The pose at [tick], interpolated between the frames around it as
  /// playback does: position and pitch linearly, yaw the short way round,
  /// flags from the earlier frame. Clamped to the first and last frame.
  RecordingPose poseAt(num tick) {
    if (frames.isEmpty) return RecordingPose(origin.x, origin.y, origin.z, origin.yaw, origin.pitch, 0);
    if (tick <= frames.first.tick) return _pose(frames.first, wrapDegrees(frames.first.yaw));
    if (tick >= frames.last.tick) return _pose(frames.last, wrapDegrees(frames.last.yaw));
    int low = 0, high = frames.length - 2;
    while (low < high) {
      final int middle = (low + high + 1) ~/ 2;
      if (frames[middle].tick <= tick) {
        low = middle;
      } else {
        high = middle - 1;
      }
    }
    final RecordingFrame a = frames[low], b = frames[low + 1];
    final int span = b.tick - a.tick;
    return _pose(a, a.yaw).toward(_pose(b, b.yaw), span <= 0 ? 0 : (tick - a.tick) / span);
  }

  /// Frames whose flags differ from the frame before them.
  List<RecordingFrame> flagChanges() => <RecordingFrame>[
        for (int index = 1; index < frames.length; index++)
          if (frames[index].flags != frames[index - 1].flags) frames[index],
      ];

  /// The x and z extent of every frame in world space: min x, min z, max x,
  /// max z. The origin alone when there are no frames.
  (double, double, double, double) bounds() {
    if (frames.isEmpty) return (origin.x, origin.z, origin.x, origin.z);
    double minX = double.infinity, minZ = double.infinity, maxX = -double.infinity, maxZ = -double.infinity;
    for (final RecordingFrame frame in frames) {
      final double x = origin.x + frame.dx, z = origin.z + frame.dz;
      minX = math.min(minX, x);
      maxX = math.max(maxX, x);
      minZ = math.min(minZ, z);
      maxZ = math.max(maxZ, z);
    }
    return (minX, minZ, maxX, maxZ);
  }
}

/// What the list and the facts show for one recording.
class RecordingSummary {
  const RecordingSummary({
    required this.durationTicks,
    required this.frames,
    required this.events,
    required this.eventsByType,
    required this.bytes,
    required this.world,
  });

  factory RecordingSummary.of(Recording recording, String source) {
    final Map<String, int> byType = <String, int>{};
    for (final RecordingEvent event in recording.events) {
      byType[event.type] = (byType[event.type] ?? 0) + 1;
    }
    final List<String> types = byType.keys.toList()..sort();
    return RecordingSummary(
      durationTicks: recording.durationTicks,
      frames: recording.frames.length,
      events: recording.events.length,
      eventsByType: <String, int>{for (final String type in types) type: byType[type]!},
      bytes: utf8.encode(source).length,
      world: recording.world,
    );
  }

  final int durationTicks;
  final int frames;
  final int events;

  /// Event counts by type, sorted by type.
  final Map<String, int> eventsByType;

  /// The file's size in UTF-8 bytes.
  final int bytes;
  final String? world;

  double get seconds => durationTicks / recordingTicksPerSecond;
}

/// `900 B`, `2.0 KiB`, `1.5 MiB`.
String formatRecordingSize(int bytes) {
  if (bytes < 1024) return '$bytes B';
  if (bytes < 1024 * 1024) return '${(bytes / 1024).toStringAsFixed(1)} KiB';
  return '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MiB';
}
