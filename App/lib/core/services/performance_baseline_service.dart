import 'package:flutter/foundation.dart';
import 'package:flutter/scheduler.dart';

class PerformanceBaselineService {
  static bool _initialized = false;
  static DateTime? _appStartedAt;

  static void initialize() {
    if (_initialized) return;
    _initialized = true;
    _appStartedAt = DateTime.now();

    SchedulerBinding.instance.addTimingsCallback((timings) {
      for (final t in timings) {
        final buildMs = t.buildDuration.inMilliseconds;
        final rasterMs = t.rasterDuration.inMilliseconds;
        // Avoid logging every frame in debug (floods logcat); only notable jank.
        if (buildMs + rasterMs < 24) continue;
        debugPrint(
          'PerfFrame build=${buildMs}ms raster=${rasterMs}ms',
        );
      }
    });
  }

  static void markFirstMeaningfulRender(String tag) {
    final started = _appStartedAt;
    if (started == null) return;
    final elapsed = DateTime.now().difference(started).inMilliseconds;
    debugPrint('PerfBaseline $tag first_render=${elapsed}ms');
  }
}
