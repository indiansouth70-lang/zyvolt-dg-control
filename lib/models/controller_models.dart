enum ControlMode { auto, manual, off }

enum EngineState { offline, standby, cranking, running, cooldown, fault }

enum LoadSource { none, mains, dg }

class ControllerTelemetry {
  final bool connected;
  final String deviceName;
  final int rssi;
  final ControlMode mode;
  final EngineState engineState;
  final LoadSource loadSource;
  final int mainsVoltage;
  final int dgVoltage;
  final bool mainsPresent;
  final bool dgPresent;
  final int faultCode;
  final String? faultName;
  final int runMinutes;
  final int serviceUsedMinutes;
  final int serviceIntervalHours;
  final double? frequencyHz;
  final double? batteryVoltage;

  const ControllerTelemetry({
    required this.connected,
    required this.deviceName,
    required this.rssi,
    required this.mode,
    required this.engineState,
    required this.loadSource,
    required this.mainsVoltage,
    required this.dgVoltage,
    required this.mainsPresent,
    required this.dgPresent,
    required this.faultCode,
    required this.faultName,
    required this.runMinutes,
    required this.serviceUsedMinutes,
    required this.serviceIntervalHours,
    this.frequencyHz,
    this.batteryVoltage,
  });

  factory ControllerTelemetry.offline({String deviceName = 'No Controller'}) {
    return ControllerTelemetry(
      connected: false,
      deviceName: deviceName,
      rssi: -99,
      mode: ControlMode.manual,
      engineState: EngineState.offline,
      loadSource: LoadSource.none,
      mainsVoltage: 0,
      dgVoltage: 0,
      mainsPresent: false,
      dgPresent: false,
      faultCode: 0,
      faultName: null,
      runMinutes: 0,
      serviceUsedMinutes: 0,
      serviceIntervalHours: 250,
      frequencyHz: null,
      batteryVoltage: null,
    );
  }

  bool get hasLiveAc =>
      (loadSource == LoadSource.dg && dgVoltage > 50) ||
      (loadSource == LoadSource.mains && mainsVoltage > 50) ||
      dgVoltage > 50 ||
      mainsVoltage > 50;

  int get primaryVoltage {
    if (loadSource == LoadSource.dg || engineState == EngineState.running) {
      return dgVoltage;
    }
    if (loadSource == LoadSource.mains || mainsPresent) {
      return mainsVoltage;
    }
    return dgVoltage > 0 ? dgVoltage : mainsVoltage;
  }

  String get acStatusLabel {
    if (!connected || !hasLiveAc) {
      return frequencyHz != null ? '${frequencyHz!.toStringAsFixed(1)} Hz · Idle' : 'Idle';
    }
    if (frequencyHz != null && frequencyHz! > 0) {
      return '${frequencyHz!.toStringAsFixed(1)} Hz · Live';
    }
    return 'AC Live';
  }

  String get loadBannerLabel {
    if (!connected) return 'Disconnected';
    if (faultCode != 0 && faultName != null && faultName!.isNotEmpty) {
      return faultName!;
    }
    if (mode == ControlMode.off) return 'System Off';
    if (loadSource == LoadSource.dg) return 'DG On Load';
    if (loadSource == LoadSource.mains) return 'Mains On Load';
    if (engineState == EngineState.cranking) return 'Cranking DG';
    if (engineState == EngineState.cooldown) return 'Cooling Down';
    if (engineState == EngineState.running) return 'DG Running';
    return 'No Load';
  }

  String get engineLabel {
    switch (engineState) {
      case EngineState.running:
        return 'Running';
      case EngineState.cranking:
        return 'Cranking';
      case EngineState.cooldown:
        return 'Cooldown';
      case EngineState.fault:
        return 'Fault';
      case EngineState.standby:
        return 'Standby';
      case EngineState.offline:
        return 'Offline';
    }
  }

  String get runtimeFormatted {
    final hours = runMinutes ~/ 60;
    final mins = runMinutes % 60;
    return '${hours}h ${mins.toString().padLeft(2, '0')}m';
  }

  int get serviceRemainingHours {
    final totalAllowedMins = serviceIntervalHours * 60;
    final remMins = (totalAllowedMins - serviceUsedMinutes).clamp(0, 999999);
    return (remMins / 60).ceil();
  }

  bool get isServiceDue => serviceRemainingHours <= 10;

  ControllerTelemetry copyWith({
    bool? connected,
    String? deviceName,
    int? rssi,
    ControlMode? mode,
    EngineState? engineState,
    LoadSource? loadSource,
    int? mainsVoltage,
    int? dgVoltage,
    bool? mainsPresent,
    bool? dgPresent,
    int? faultCode,
    String? faultName,
    bool clearFaultName = false,
    int? runMinutes,
    int? serviceUsedMinutes,
    int? serviceIntervalHours,
    double? frequencyHz,
    bool clearFrequency = false,
    double? batteryVoltage,
    bool clearBatteryVoltage = false,
  }) {
    return ControllerTelemetry(
      connected: connected ?? this.connected,
      deviceName: deviceName ?? this.deviceName,
      rssi: rssi ?? this.rssi,
      mode: mode ?? this.mode,
      engineState: engineState ?? this.engineState,
      loadSource: loadSource ?? this.loadSource,
      mainsVoltage: mainsVoltage ?? this.mainsVoltage,
      dgVoltage: dgVoltage ?? this.dgVoltage,
      mainsPresent: mainsPresent ?? this.mainsPresent,
      dgPresent: dgPresent ?? this.dgPresent,
      faultCode: faultCode ?? this.faultCode,
      faultName: clearFaultName ? null : (faultName ?? this.faultName),
      runMinutes: runMinutes ?? this.runMinutes,
      serviceUsedMinutes: serviceUsedMinutes ?? this.serviceUsedMinutes,
      serviceIntervalHours: serviceIntervalHours ?? this.serviceIntervalHours,
      frequencyHz: clearFrequency ? null : (frequencyHz ?? this.frequencyHz),
      batteryVoltage: clearBatteryVoltage
          ? null
          : (batteryVoltage ?? this.batteryVoltage),
    );
  }
}

class ControllerParam {
  final String id;
  final String label;
  final String unit;
  final int min;
  final int max;
  final int step;
  final int value;

  const ControllerParam({
    required this.id,
    required this.label,
    required this.unit,
    required this.min,
    required this.max,
    this.step = 1,
    required this.value,
  });

  ControllerParam copyWith({int? value}) {
    return ControllerParam(
      id: id,
      label: label,
      unit: unit,
      min: min,
      max: max,
      step: step,
      value: value ?? this.value,
    );
  }
}

class ZynvoDefaults {
  static List<ControllerParam> autoTimers() => const [
        ControllerParam(id: 'start_delay', label: 'Start Delay', unit: 's', min: 1, max: 60, value: 5),
        ControllerParam(id: 'crank_on', label: 'Crank Duration', unit: 's', min: 1, max: 60, value: 5),
        ControllerParam(id: 'crank_off', label: 'Crank Rest', unit: 's', min: 1, max: 60, value: 5),
        ControllerParam(id: 'attempts', label: 'Crank Attempts', unit: 'x', min: 1, max: 15, value: 3),
        ControllerParam(id: 'load_del', label: 'Warm-Up Delay', unit: 's', min: 1, max: 60, value: 5),
        ControllerParam(id: 'mains_ret', label: 'Mains Return Delay', unit: 's', min: 1, max: 60, value: 5),
        ControllerParam(id: 'stop_del', label: 'Cool-Down Delay', unit: 's', min: 1, max: 60, value: 10),
        ControllerParam(id: 'stop_hold', label: 'Stop Solenoid Hold', unit: 's', min: 1, max: 60, value: 3),
      ];

  static List<ControllerParam> manualTimers() => const [
        ControllerParam(id: 'man_start_delay', label: 'Start Delay', unit: 's', min: 1, max: 60, value: 5),
        ControllerParam(id: 'man_crank_on', label: 'Crank Duration', unit: 's', min: 1, max: 60, value: 5),
        ControllerParam(id: 'man_crank_off', label: 'Crank Rest', unit: 's', min: 1, max: 60, value: 5),
        ControllerParam(id: 'man_attempts', label: 'Crank Attempts', unit: 'x', min: 1, max: 15, value: 3),
        ControllerParam(id: 'man_load_del', label: 'Warm-Up Delay', unit: 's', min: 1, max: 60, value: 5),
        ControllerParam(id: 'man_stop_del', label: 'Cool-Down Delay', unit: 's', min: 1, max: 60, value: 10),
        ControllerParam(id: 'man_stop_hold', label: 'Stop Solenoid Hold', unit: 's', min: 1, max: 60, value: 3),
      ];

  static List<ControllerParam> limitParams() => const [
        ControllerParam(id: 'mains_uv', label: 'Mains Under-Voltage', unit: 'V', min: 150, max: 210, step: 5, value: 180),
        ControllerParam(id: 'mains_ov', label: 'Mains Over-Voltage', unit: 'V', min: 240, max: 280, step: 5, value: 260),
        ControllerParam(id: 'dg_uv', label: 'DG Under-Voltage', unit: 'V', min: 160, max: 210, step: 5, value: 190),
        ControllerParam(id: 'dg_ov', label: 'DG Over-Voltage', unit: 'V', min: 240, max: 280, step: 5, value: 255),
        ControllerParam(id: 'batt_low', label: 'Battery Low Cutoff', unit: 'V', min: 9, max: 12, step: 1, value: 11),
        ControllerParam(id: 'service_int', label: 'Service Interval', unit: 'h', min: 50, max: 500, step: 25, value: 250),
      ];
}

class ControllerEventLog {
  final String id;
  final String title;
  final String detail;
  final DateTime timestamp;
  final bool isFault;

  const ControllerEventLog({
    required this.id,
    required this.title,
    required this.detail,
    required this.timestamp,
    required this.isFault,
  });

  String get timeString {
    final h = timestamp.hour.toString().padLeft(2, '0');
    final m = timestamp.minute.toString().padLeft(2, '0');
    final s = timestamp.second.toString().padLeft(2, '0');
    return '$h:$m:$s';
  }

  String get dateTimeShort {
    final d = timestamp.day.toString().padLeft(2, '0');
    final mo = timestamp.month.toString().padLeft(2, '0');
    return '$d/$mo $timeString';
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'title': title,
        'detail': detail,
        'timestamp': timestamp.toIso8601String(),
        'isFault': isFault,
      };

  factory ControllerEventLog.fromJson(Map<String, dynamic> map) {
    final parsedTs = DateTime.tryParse((map['timestamp'] ?? '').toString());
    return ControllerEventLog(
      id: (map['id'] ?? '').toString(),
      title: (map['title'] ?? 'Event').toString(),
      detail: (map['detail'] ?? '').toString(),
      timestamp: parsedTs ?? DateTime.now(),
      isFault: map['isFault'] == true,
    );
  }
}

class OtaUpdateInfo {
  final String currentVersion;
  final String latestVersion;
  final String apkUrl;
  final String sha256;
  final String notes;
  final bool updateAvailable;
  final bool force;

  const OtaUpdateInfo({
    required this.currentVersion,
    required this.latestVersion,
    required this.apkUrl,
    this.sha256 = '',
    required this.notes,
    required this.updateAvailable,
    this.force = false,
  });
}
