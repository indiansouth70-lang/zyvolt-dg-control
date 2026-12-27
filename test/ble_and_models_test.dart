import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:zyvolt_dg_control/models/controller_models.dart';
import 'package:zyvolt_dg_control/services/ble_controller_service.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  group('ControllerTelemetry', () {
    test('offline default uses No Controller and Idle AC label', () {
      final t = ControllerTelemetry.offline();
      expect(t.connected, isFalse);
      expect(t.deviceName, 'No Controller');
      expect(t.mode, ControlMode.manual);
      expect(t.acStatusLabel, 'Idle');
      expect(t.loadBannerLabel, 'Disconnected');
      expect(t.serviceRemainingHours, 250);
    });

    test('loadBannerLabel returns System Off when connected in OFF mode', () {
      final t = ControllerTelemetry.offline().copyWith(
        connected: true,
        mode: ControlMode.off,
        engineState: EngineState.standby,
      );
      expect(t.loadBannerLabel, 'System Off');
    });

    test('acStatusLabel uses real frequency when provided', () {
      final base = ControllerTelemetry.offline();
      final noFreq = base.copyWith(
        connected: true,
        loadSource: LoadSource.dg,
        dgVoltage: 230,
      );
      expect(noFreq.acStatusLabel, 'AC Live');

      final withFreq = noFreq.copyWith(frequencyHz: 49.8);
      expect(withFreq.acStatusLabel, '49.8 Hz · Live');
    });

    test('runtime and service remaining formatting', () {
      final t = ControllerTelemetry.offline().copyWith(
        runMinutes: 125,
        serviceIntervalHours: 100,
        serviceUsedMinutes: 91 * 60,
      );
      expect(t.runtimeFormatted, '2h 05m');
      expect(t.serviceRemainingHours, 9);
      expect(t.isServiceDue, isTrue);
    });
  });

  group('BLE telemetry & settings parsing', () {
    test('parses valid JSON telemetry including optional hz and bv', () {
      final current = ControllerTelemetry.offline();
      final parsed = BleControllerService.parseTelemetryJsonLine(
        '{"m":"MAN","e":"RUN","l":"DG","mv":0,"gv":231,"mp":0,"dp":1,"f":0,"rm":64,"sm":120,"si":200,"hz":50.2,"bv":12.6}',
        current,
      );
      expect(parsed, isNotNull);
      expect(parsed!.connected, isTrue);
      expect(parsed.mode, ControlMode.manual);
      expect(parsed.engineState, EngineState.running);
      expect(parsed.loadSource, LoadSource.dg);
      expect(parsed.dgVoltage, 231);
      expect(parsed.dgPresent, isTrue);
      expect(parsed.runMinutes, 64);
      expect(parsed.serviceUsedMinutes, 120);
      expect(parsed.serviceIntervalHours, 200);
      expect(parsed.frequencyHz, 50.2);
      expect(parsed.batteryVoltage, 12.6);
    });

    test('returns null on malformed JSON', () {
      final current = ControllerTelemetry.offline();
      expect(
        BleControllerService.parseTelemetryJsonLine('{broken', current),
        isNull,
      );
    });

    test('parses fault telemetry and logs fault only once per fault code', () {
      final svc = BleControllerService(autoLoad: false);
      svc.setPairedForTesting(true);
      svc.handleBleLineForTesting(
        '{"m":"AUTO","e":"RUN","l":"NONE","mv":0,"gv":210,"mp":0,"dp":1,"f":3,"s":"Low Oil"}',
      );
      svc.handleBleLineForTesting(
        '{"m":"AUTO","e":"RUN","l":"NONE","mv":0,"gv":210,"mp":0,"dp":1,"f":3,"s":"Low Oil"}',
      );
      expect(svc.telemetry.engineState, EngineState.fault);
      expect(svc.telemetry.faultName, 'Low Oil');
      expect(svc.faultLogs.length, 1);

      svc.handleBleLineForTesting(
        '{"m":"AUTO","e":"OFF","l":"NONE","mv":230,"gv":0,"mp":1,"dp":0,"f":0,"s":""}',
      );
      expect(svc.telemetry.faultCode, 0);
      expect(svc.telemetry.faultName, isNull);
      svc.dispose();
    });

    test('ignores telemetry and SETDATA injected before pairing completes', () {
      final svc = BleControllerService(autoLoad: false);
      svc.handleBleLineForTesting(
        '{"m":"AUTO","e":"RUN","l":"DG","mv":0,"gv":230,"mp":0,"dp":1,"f":0,"s":"Spoof"}',
      );
      svc.handleBleLineForTesting(
        'SETDATA:A=1,1,1,1,1,1,1,1;M=1,1,1,1,1,1,1;L=150,280,160,280,9,50,0,0',
      );
      expect(svc.telemetry.connected, isFalse);
      expect(svc.autoTimers.first.value, 5);
      svc.dispose();
    });

    test('parses 9/8 legacy and 8/7 SETDATA packets cleanly', () {
      final svc = BleControllerService(autoLoad: false);
      svc.setPairedForTesting(true);
      svc.handleBleLineForTesting(
        'SETDATA:A=4,6,5,4,3,7,8,12,9;M=2,3,4,5,6,7,11,10;L=175,265,185,260,11,300,0,1',
      );
      expect(svc.autoTimers.first.value, 4);
      expect(svc.autoTimers[4].value, 7); // skips index 4 run-detect delay
      expect(svc.autoTimers.last.value, 9);
      expect(svc.manualTimers.first.value, 2);
      expect(svc.manualTimers[4].value, 7); // skips index 4 run-detect delay
      expect(svc.limitParams[5].value, 300);
      expect(svc.openWireProtection, isFalse);
      expect(svc.faultBuzzerAlarm, isTrue);

      svc.handleBleLineForTesting(
        'SETDATA:A=3,4,5,2,6,7,8,9;M=1,2,3,4,5,6,7;L=180,260,190,255,12,250,1,0',
      );
      expect(svc.autoTimers.first.value, 3);
      expect(svc.autoTimers[4].value, 6);
      expect(svc.manualTimers.last.value, 7);
      expect(svc.openWireProtection, isTrue);
      expect(svc.faultBuzzerAlarm, isFalse);
      svc.dispose();
    });
  });

  group('ControllerEventLog persistence model', () {
    test('serializes and deserializes round-trip', () {
      final now = DateTime(2026, 12, 26, 14, 5, 9);
      final log = ControllerEventLog(
        id: '123',
        title: 'Over Voltage',
        detail: 'Mains 285V · DG 0V',
        timestamp: now,
        isFault: true,
      );
      final restored = ControllerEventLog.fromJson(log.toJson());
      expect(restored.id, '123');
      expect(restored.title, 'Over Voltage');
      expect(restored.detail, 'Mains 285V · DG 0V');
      expect(restored.isFault, isTrue);
      expect(restored.dateTimeShort, '26/12 14:05:09');
    });
  });

  group('OTA update validation', () {
    test('isVersionNewer compares semver properly', () {
      expect(BleControllerService.isVersionNewer('2.0.1', '2.0.0'), isTrue);
      expect(BleControllerService.isVersionNewer('2.1.0', '2.0.9'), isTrue);
      expect(BleControllerService.isVersionNewer('1.3.0', '2.0.0'), isFalse);
      expect(BleControllerService.isVersionNewer('2.0.0', '2.0.0'), isFalse);
      expect(BleControllerService.isVersionNewer('2.0.0.1', '2.0.0'), isTrue);
    });

    test('isTrustedApkUri allows only official HTTPS GitHub release URLs', () {
      expect(
        BleControllerService.isTrustedApkUri(
          Uri.parse(
            'https://github.com/indiansouth70-lang/zyvolt-updates/releases/download/v2.0.1/app-release.apk',
          ),
        ),
        isTrue,
      );
      expect(
        BleControllerService.isTrustedApkUri(
          Uri.parse(
            'http://github.com/indiansouth70-lang/zyvolt-updates/releases/download/v2.0.1/app-release.apk',
          ),
        ),
        isFalse,
      );
      expect(
        BleControllerService.isTrustedApkUri(
          Uri.parse('https://evil.example.com/app-release.apk'),
        ),
        isFalse,
      );
      expect(
        BleControllerService.isTrustedApkUri(
          Uri.parse(
            'https://github.com/other-user/zyvolt-updates/releases/download/v2.0.1/app-release.apk',
          ),
        ),
        isFalse,
      );
      expect(
        BleControllerService.isTrustedApkUri(
          Uri.parse(
            'https://github.com/indiansouth70-lang/zyvolt-updates/releases/tag/v2.0.1',
          ),
        ),
        isFalse,
      );
    });

    test('isTrustedRedirectUri allows only official HTTPS GitHub asset hosts', () {
      expect(
        BleControllerService.isTrustedRedirectUri(
          Uri.parse('https://release-assets.githubusercontent.com/file.apk'),
        ),
        isTrue,
      );
      expect(
        BleControllerService.isTrustedRedirectUri(
          Uri.parse('https://objects.githubusercontent.com/file.apk'),
        ),
        isTrue,
      );
      expect(
        BleControllerService.isTrustedRedirectUri(
          Uri.parse('http://release-assets.githubusercontent.com/file.apk'),
        ),
        isFalse,
      );
      expect(
        BleControllerService.isTrustedRedirectUri(
          Uri.parse('https://evil.example.com/file.apk'),
        ),
        isFalse,
      );
    });

    test('isValidSha256Hex validates exact 64-character hex digests', () {
      expect(
        BleControllerService.isValidSha256Hex(
          '1d2631ae62e1d5acb6caf159336d95dd0a9853411e1b1396eb89347e1d6b8dc6',
        ),
        isTrue,
      );
      expect(BleControllerService.isValidSha256Hex('abc123'), isFalse);
      expect(BleControllerService.isValidSha256Hex(''), isFalse);
    });

    test('computePairHmac and constantTimeEquals match RFC vector', () {
      final mac = BleControllerService.computePairHmac(
        'key',
        'The quick brown fox jumps over the lazy dog',
      );
      expect(
        mac,
        'f7bc83f430538424b13298e6aa6fb143ef4d59a14946175997479dbc2d1a3cd8',
      );
      expect(BleControllerService.constantTimeEquals(mac, mac), isTrue);
      expect(BleControllerService.constantTimeEquals(mac, '${mac}0'), isFalse);
    });
  });

  group('Exact BLE name matching & PAIR protocol', () {
    test('exactNameMatches is strictly case-sensitive and rejects partials', () {
      expect(
        BleControllerService.exactNameMatches(
          'ZYVOLT-DG-01',
          platformName: 'ZYVOLT-DG-01',
          advName: '',
        ),
        isTrue,
      );
      expect(
        BleControllerService.exactNameMatches(
          'ZYVOLT-DG-01',
          platformName: '',
          advName: ' ZYVOLT-DG-01 ',
        ),
        isTrue,
      );
      expect(
        BleControllerService.exactNameMatches(
          'ZYVOLT-DG-01',
          platformName: 'zyvolt-dg-01',
          advName: '',
        ),
        isFalse,
      );
      expect(
        BleControllerService.exactNameMatches(
          'ZYVOLT-DG',
          platformName: 'ZYVOLT-DG-01',
          advName: '',
        ),
        isFalse,
      );
      expect(
        BleControllerService.exactNameMatches(
          '',
          platformName: 'ZYVOLT-DG-01',
          advName: 'ZYVOLT-DG-01',
        ),
        isFalse,
      );
    });

    test('PAIR:OK / PAIR:FAIL / PAIR:LOCKED update pairing flags cleanly', () {
      final svc = BleControllerService(autoLoad: false);
      svc.handleBleLineForTesting('PAIR:OK');
      expect(svc.paired, isTrue);
      expect(svc.pairRejected, isFalse);

      svc.handleBleLineForTesting('PAIR:FAIL:2');
      expect(svc.paired, isFalse);
      expect(svc.pairRejected, isTrue);

      svc.handleBleLineForTesting('PAIR:OK');
      expect(svc.paired, isTrue);
      expect(svc.pairRejected, isFalse);

      svc.handleBleLineForTesting('PAIR:LOCKED');
      expect(svc.paired, isFalse);
      expect(svc.pairRejected, isTrue);
      svc.dispose();
    });
  });

  group('Industrial safety guards', () {
    test('validateLimitParams rejects inverted Mains and DG voltage limits', () {
      final valid = ZynvoDefaults.limitParams();
      expect(BleControllerService.validateLimitParams(valid), isNull);

      final badMains = valid
          .map((p) => p.id == 'mains_uv' ? p.copyWith(value: 260) : p)
          .toList();
      expect(
        BleControllerService.validateLimitParams(badMains),
        contains('Mains UV'),
      );

      final badDg = valid
          .map((p) => p.id == 'dg_ov' ? p.copyWith(value: 190) : p)
          .toList();
      expect(
        BleControllerService.validateLimitParams(badDg),
        contains('DG UV'),
      );
    });

    test('tracks unsaved settings changes, discards cleanly, and flags high crank', () {
      final svc = BleControllerService(autoLoad: false);
      svc.setPairedForTesting(true);
      svc.handleBleLineForTesting(
        'SETDATA:A=5,5,5,3,5,5,10,3;M=5,5,5,3,5,10,3;L=180,260,190,255,11,250,1,1',
      );
      expect(svc.hasUnsavedSettingsChanges, isFalse);
      expect(svc.hasHighCrankDurationWarning, isFalse);

      svc.updateAutoParam('crank_on', 20);
      expect(svc.hasUnsavedSettingsChanges, isTrue);
      expect(svc.hasHighCrankDurationWarning, isTrue);

      svc.discardSettingsChanges();
      expect(svc.hasUnsavedSettingsChanges, isFalse);
      expect(svc.hasHighCrankDurationWarning, isFalse);
      expect(svc.autoTimers.firstWhere((p) => p.id == 'crank_on').value, 5);
      svc.dispose();
    });

    test('records fault timestamp on live fault and clears when fault resolves', () {
      final svc = BleControllerService(autoLoad: false);
      svc.setPairedForTesting(true);
      expect(svc.lastFaultTimeString, isNull);
      svc.handleBleLineForTesting(
        '{"m":"MANUAL","e":"RUN","l":"NONE","mv":0,"gv":180,"mp":0,"dp":1,"f":2,"s":"Under Voltage"}',
      );
      expect(svc.lastFaultTimeString, isNotNull);
      svc.handleBleLineForTesting(
        '{"m":"MANUAL","e":"OFF","l":"NONE","mv":230,"gv":0,"mp":1,"dp":0,"f":0,"s":""}',
      );
      expect(svc.lastFaultTimeString, isNull);
      svc.dispose();
    });
  });
}
