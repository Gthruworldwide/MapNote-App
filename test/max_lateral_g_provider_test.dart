import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';

import 'package:routenote/src/providers/app_providers.dart';
import 'package:routenote/src/services/motion_profiler.dart';

class _FixedEvents extends DrivingEventsNotifier {
  _FixedEvents(this.events);

  final List<DrivingEvent> events;

  @override
  List<DrivingEvent> build() => List<DrivingEvent>.unmodifiable(events);
}

DrivingEvent _event(DrivingEventType type, double peak) => DrivingEvent(
  type: type,
  peakMps2: peak,
  startedAt: DateTime(2026, 11, 22, 9),
  duration: const Duration(seconds: 1),
);

void main() {
  test('Max Lat G counts only cornering, not a bigger braking peak', () {
    final ProviderContainer container = ProviderContainer(
      overrides: <Override>[
        drivingEventsProvider.overrideWith(
          () => _FixedEvents(<DrivingEvent>[
            // A 2 G brake is dramatic, but it is longitudinal, not lateral.
            _event(DrivingEventType.harshBraking, 19.62),
            _event(DrivingEventType.pothole, 12),
            _event(DrivingEventType.sharpTurn, 4.905),
          ]),
        ),
      ],
    );
    addTearDown(container.dispose);

    expect(container.read(maxLateralGForceProvider), closeTo(0.5, 1e-9));
  });

  test('Max Lat G is zero without a corner', () {
    final ProviderContainer container = ProviderContainer(
      overrides: <Override>[
        drivingEventsProvider.overrideWith(
          () => _FixedEvents(<DrivingEvent>[
            _event(DrivingEventType.harshAcceleration, 9.81),
            _event(DrivingEventType.speedBump, 9.81),
          ]),
        ),
      ],
    );
    addTearDown(container.dispose);

    expect(container.read(maxLateralGForceProvider), 0);
  });
}
