import 'package:animus_editor/parts/stage/playback.dart';
import 'package:arcane_ui_test/arcane_ui_test.dart';
import 'package:test/test.dart';

import 'support/page.dart';

/// A page whose frames come by hand.
final class _Frames implements PageWindow {
  _Frames(this.taken);

  final void Function(void Function(Duration) frame) taken;

  @override
  VoidCallback everyFrame(ValueChanged<Duration> onFrame) {
    taken(onFrame);
    return () {};
  }

  @override
  Object? noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  late PageDriver driver;
  PageWindow window() => driver.window;

  /// Lets [ticks] pass on the clock of the page, and the frame that starts it.
  void pass(double ticks) => driver.pump(Duration(milliseconds: (ticks * millisecondsPerTick).round() + 17));

  group('playing', () {
    setUp(() => driver = drawPart(const StyledBox()));
    tearDown(() => driver.dispose());

    test('should run a tick in 50 milliseconds and stop at the end', () {
      final Playback playback = Playback(length: 40);
      playback.play(window());
      pass(10);
      expect(playback.tick, closeTo(10, .5));
      expect(playback.playing, isTrue);
      pass(40);
      expect(playback.tick, 40);
      expect(playback.playing, isFalse);
      expect(driver.waitingTimers, 0);
    });

    test('should begin anew when it is played at its end', () {
      final Playback playback = Playback(length: 10)..seek(10);
      playback.play(window());
      expect(playback.tick, 0);
      playback.dispose();
    });

    test('should go on from the start in a loop', () {
      final Playback playback = Playback(length: 10, loops: true);
      playback.play(window());
      pass(23);
      expect(playback.playing, isTrue);
      expect(playback.tick, closeTo(3, .5));
      playback.dispose();
    });

    test('should begin a loop again where it repeats, and count on past its end', () {
      final Playback playback = Playback(length: 10, loops: true, back: 6);
      playback.play(window());
      pass(12);
      expect(playback.tick, closeTo(8, .5));
      expect(playback.run, closeTo(12, .5));
      pass(9);
      expect(playback.run - playback.tick, closeTo(12, 1e-9));
      playback.seek(3);
      expect((playback.run, playback.jumps), (3, 1));
    });

    test('should hold the playhead while the time goes on', () {
      final Playback playback = Playback(length: 100);
      playback.play(window());
      pass(5);
      final double held = playback.tick;
      playback.stall(20);
      pass(10);
      expect(playback.tick, held);
      expect(playback.run, closeTo(held + 10, .5));
      pass(15);
      expect(playback.tick, closeTo(held + 5, .7));
      playback.dispose();
    });

    test('should turn at both ends when it goes back and forth', () {
      final Playback playback = Playback(length: 10, turns: true);
      playback.play(window());
      pass(13);
      expect(playback.tick, closeTo(7, .5));
      expect(playback.backwards, isTrue);
      pass(10);
      expect(playback.tick, closeTo(3, .7));
      expect(playback.backwards, isFalse);
      playback.dispose();
    });

    test('should keep running without a length', () {
      final Playback playback = Playback();
      playback.play(window());
      pass(500);
      expect(playback.tick, closeTo(500, 1));
      playback.dispose();
    });

    test('should slow down and speed up from where it is', () {
      final Playback playback = Playback(length: 100)..speed = .5;
      playback.play(window());
      pass(20);
      expect(playback.tick, closeTo(10, .5));
      playback.speed = 2;
      pass(10);
      expect(playback.tick, closeTo(30, 1.5));
      playback.dispose();
    });

    test('should hold where somebody puts it, inside of its length', () {
      final Playback playback = Playback(length: 20);
      playback.play(window());
      playback.seek(12.5);
      expect(playback.playing, isFalse);
      expect(playback.tick, 12.5);
      playback.seek(90);
      expect(playback.tick, 20);
      playback.seek(-4);
      expect(playback.tick, 0);
    });

    test('should play again with the same seed and roll another one', () {
      final Playback playback = Playback(length: 20, seed: 7)..seek(5);
      playback.again(window());
      expect((playback.tick, playback.seed, playback.playing), (0, 7, true));
      playback.roll(window());
      expect(playback.tick, 0);
      expect(playback.seed, isNot(7));
      expect(playback.playing, isTrue);
      playback.dispose();
    });

    test('should ask for no frames while nobody sees it, and go on from there', () {
      final Playback playback = Playback(length: 100);
      playback.play(window());
      pass(10);
      playback.seen = false;
      expect(driver.waitingTimers, 0);
      final double at = playback.tick;
      pass(40);
      expect((playback.tick, playback.playing), (at, true));
      playback.seen = true;
      pass(10);
      expect(playback.tick, closeTo(at + 10, .5));
      playback.dispose();
    });

    test('should not jump after the page was away for long', () {
      final List<void Function(Duration)> frames = <void Function(Duration)>[];
      final Playback playback = Playback(length: 400);
      playback.play(_Frames(frames.add));
      frames.single(Duration.zero);
      frames.single(const Duration(milliseconds: 50));
      expect(playback.tick, 1);
      frames.single(const Duration(seconds: 90));
      frames.single(const Duration(seconds: 90, milliseconds: 50));
      expect(playback.tick, 2);
      playback.dispose();
    });

    test('should keep its place when the length of what plays changes', () {
      final Playback playback = Playback(length: 40)..seek(30);
      playback.refit(length: 60, loops: true);
      expect((playback.tick, playback.length, playback.loops), (30, 60, true));
      playback.refit(length: 20, loops: true);
      expect(playback.tick, 20);
    });

    test('should open at rest for less motion and moving otherwise', () {
      final Playback still = Playback(length: 20)..open(window(), still: true);
      expect((still.tick, still.playing), (0, false));
      final Playback moving = Playback(length: 20)..open(window(), still: false);
      expect(moving.playing, isTrue);
      moving.dispose();
    });

    test('should tell its followers of every change until they leave', () {
      final Playback playback = Playback(length: 20);
      int heard = 0;
      void listen() => heard++;
      playback.addListener(listen);
      playback.seek(4);
      playback.speed = 2;
      expect(heard, 2);
      playback.removeListener(listen);
      playback.seek(8);
      expect(heard, 2);
    });
  });

  group('the row', () {
    void draw(Playback playback, {double width = 1440}) {
      driver = drawPart(PlayRow(playback, id: 'play'), width: width);
      addTearDown(playback.dispose);
      addTearDown(driver.dispose);
    }

    test('should play, pause and say where it is', () {
      final Playback playback = Playback(length: 40, marks: const <PlayMark>[PlayMark(12, 'Wave', PlayTone.event)]);
      draw(playback);
      driver.text('0 / 40 ticks').mustExist();
      driver.button('Play').tap();
      pass(12);
      driver.button('Pause').tap();
      expect(playback.playing, isFalse);
      driver.text('12 / 40 ticks').mustExist();
      expect(driver.role('slider', 'Time').value, '12 of 40 ticks, Wave');
      driver.mustBeSound();
    });

    test('should move by the keys while the time line has the focus', () {
      final Playback playback = Playback(length: 100)..seek(50);
      draw(playback);
      final PageFind line = driver.role('slider', 'Time')..focus();
      for (final (String key, double expected) in <(String, double)>[
        ('ArrowRight', 51),
        ('ArrowLeft', 50),
        ('Shift+ArrowRight', 70),
        ('Shift+ArrowLeft', 50),
        ('End', 100),
        ('Home', 0),
      ]) {
        line.press(key);
        expect(playback.tick, expected, reason: key);
      }
      line.press('Space');
      expect(playback.playing, isTrue);
      line.press('Space');
      expect(playback.playing, isFalse);
    });

    test('should go to a whole tick under the pointer', () {
      final Playback playback = Playback(length: 40);
      draw(playback);
      final PageFind line = driver.role('slider', 'Time')..place(const BoxArea(100, 0, 414, 44));
      line.drag(103, 0);
      expect(playback.tick, playback.tick.roundToDouble());
      expect(playback.tick, greaterThan(20));
    });

    test('should offer the speeds and start again', () {
      final Playback playback = Playback(length: 40)..seek(30);
      draw(playback);
      driver.button('Speed, 1x').tap();
      driver.role('menuitemradio', '0.25x').tap();
      expect(playback.speed, .25);
      driver.button('Speed, 0.25x').mustExist();
      driver.button('Again').tap();
      expect(playback.tick, 0);
      expect(playback.playing, isTrue);
      driver.button('New roll').mustBeGone();
    });

    test('should roll anew only for what used the seed', () {
      final Playback playback = Playback(length: 40, rolls: true);
      draw(playback);
      final int seed = playback.seed;
      driver.button('New roll').tap();
      expect(playback.seed, isNot(seed));
    });

    test('should have no time line without a length', () {
      final Playback playback = Playback();
      draw(playback);
      driver.role('slider').mustBeGone();
      driver.button('Play').mustExist();
      driver.button('Speed, 1x').mustExist();
      driver.button('Again').mustExist();
    });

    test('should leave the unit out on a phone', () {
      draw(Playback(length: 40), width: 390);
      driver.text('0 / 40').mustExist();
      driver.mustBeSound();
    });
  });
}
