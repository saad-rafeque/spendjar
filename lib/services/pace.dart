import 'dart:ui' show FrameTiming;

import 'package:flutter/foundation.dart' show ValueNotifier, debugPrint;
import 'package:flutter/scheduler.dart';
import 'package:flutter/widgets.dart' show WidgetsBinding;

import 'native.dart';

/// Keeps the app smooth on slow phones. It times the frames the app draws and,
/// when a phone keeps missing its screen's rhythm, eases off in two steps:
/// first 60 frames a second instead of 90 or 120, since an even 60 looks better
/// than an uneven 120; then the simple look, see [simple]. Fast phones never
/// notice it. Starts afresh each time the app does.
class Pace {
  Pace({required this.hz, required this.slowTo});

  /// The frames a second the screen is showing.
  double hz;

  /// Asks the phone for a slower screen.
  final void Function(double hz) slowTo;

  /// True once the phone needs the simple look: no blur, and a scene that stands still.
  final simple = ValueNotifier(false);

  static final app = Pace(hz: 60, slowTo: (hz) => Native.setFrameRate(hz).catchError((Object e) => debugPrint('frame rate not set: $e')));

  static const _window = 120;
  int _seen = 0, _late = 0, _bad = 0, _skip = 60;

  /// Starts watching.
  void watch() {
    hz = WidgetsBinding.instance.platformDispatcher.implicitView?.display.refreshRate ?? 60;
    SchedulerBinding.instance.addTimingsCallback(_onTimings);
  }

  void _onTimings(List<FrameTiming> frames) {
    for (final f in frames) {
      add(f.buildDuration > f.rasterDuration ? f.buildDuration : f.rasterDuration);
    }
    if (simple.value) SchedulerBinding.instance.removeTimingsCallback(_onTimings);
  }

  /// One frame whose slowest part took [work].
  void add(Duration work) {
    // The first frames after opening or a change are always slow.
    if (simple.value || _skip-- > 0) return;
    _seen++;
    if (work.inMicroseconds > 1e6 / hz) _late++;
    if (_seen < _window) return;
    // Twice in a row, so one busy moment changes nothing.
    _bad = _late > _window * 0.3 ? _bad + 1 : 0;
    _seen = _late = 0;
    if (_bad < 2) return;
    _bad = 0;
    _skip = 60;
    if (hz > 61) {
      slowTo(hz = 60);
    } else {
      simple.value = true;
    }
    debugPrint('slow phone: ${simple.value ? 'simple look' : '60 frames a second'}');
  }
}
