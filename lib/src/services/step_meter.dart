/// Compatibility shim: step counting lives in [step_counter_service.dart].
library;

export 'step_counter_service.dart'
    show
        ActivityRecognitionPermissionRequester,
        StepCountSource,
        StepCounterService,
        StepMeter,
        hardwareStepCount,
        isPedometerSupported,
        pedometerStepCounts,
        requestActivityRecognitionPermission;
