import 'dart:async';
import 'dart:math';

import 'package:sensors_plus/sensors_plus.dart';
import '../model/hero_item.dart';

class MotionPicker {
  MotionPicker({
    Stream<UserAccelerometerEvent>? events,
    this.threshold = 12.0,
    this.minInterval = const Duration(milliseconds: 1500),
    Random? random,
  })  : _events = events,
        _random = random ?? Random();

  final Stream<UserAccelerometerEvent>? _events;
  final double threshold;
  final Duration minInterval;
  final Random _random;

  StreamSubscription<UserAccelerometerEvent>? _subscription;
  DateTime? _lastShake;

  void start(List<HeroItem> Function() getCatalog,
      void Function(HeroItem) onShake, void Function(Object) onError) {
    _subscription?.cancel();
    _lastShake = null;

    try {
      final stream = _events ?? userAccelerometerEventStream();
      _subscription = stream.listen(
        (event) {
          final magnitude =
              sqrt(event.x * event.x + event.y * event.y + event.z * event.z);
          if (magnitude < threshold) return;

          final now = DateTime.now();
          if (_lastShake != null && now.difference(_lastShake!) < minInterval) {
            return;
          }

          final catalog = getCatalog();
          if (catalog.isEmpty) return;

          _lastShake = now;
          final picked = catalog[_random.nextInt(catalog.length)];
          onShake(picked);
        },
        onError: (Object error) {
          onError(error);
        },
        cancelOnError: true,
      );
    } catch (error) {
      onError(error);
    }
  }

  Future<void> stop() async {
    await _subscription?.cancel();
    _subscription = null;
  }
}
