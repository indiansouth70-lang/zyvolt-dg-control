# ZYNVO — AMF & Diesel Generator BLE Controller

Flutter Android controller app for ESP32-based ZYNVO / ZYVOLT AMF and Diesel Generator panels.

## Features
- **Live Telemetry**: Mains & DG voltage, engine state (Standby / Cranking / Running / Cooldown / Fault), load bus source, runtime, service hours, and optional frequency (`hz`) & battery voltage (`bv`).
- **Control**: Auto AMF / Manual mode switch, manual Start / Stop (including during cooldown), and manual Mains / DG contactor controls.
- **Multi-Controller BLE Manager**: Scan, save, rename, remove, and connect to multiple units with automatic reconnect after unexpected drops.
- **Controller-Verified Settings**: PIN-protected Auto, Manual, Limits, Open-Wire Protection, Fault Buzzer Alarm, and PIN change/reset. Supports both 9/8-field and 8/7-field timer packets.
- **Diagnostics & Persistent History**: Active fault alert banner, clear fault action, and persisted Fault/Event logs stored on-device with one-tap clear.
- **OTA Updates**: Verified GitHub release update check on startup and in the About tab with HTTPS/host validation and HTTP status checks.
- **Dark & Light Theme**: Persistent theme preference.

## Project Structure
```text
lib/
  main.dart
  models/controller_models.dart
  screens/
    control_screen.dart
    faults_about_screens.dart
    settings_screen.dart
    splash_screen.dart
  services/ble_controller_service.dart
  theme/zynvo_theme.dart
  widgets/
    power_stage_widgets.dart
    zynvo_brand_widgets.dart
test/
  ble_and_models_test.dart
```

## Development
```bash
flutter pub get
flutter analyze --no-fatal-infos
flutter test
flutter build apk --release
```

## Before Real DG Deployment
Verify BLE commands, PIN lockout behavior, hardware interlocks, watchdog/fail-safe logic, and emergency stop behavior on the physical panel before leaving the generator unattended.
