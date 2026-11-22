/// Compatibility shim: pedometer wiring now lives in [step_counter_service.dart].
library;

export 'step_counter_service.dart'
    show hardwareStepCount, isPedometerSupported, pedometerStepCounts;
