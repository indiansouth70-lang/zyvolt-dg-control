# ZYVOLT DG CONTROL — Flutter UI Starter v1.1

This project is a **visual demo starter only**. It is not yet connected to an ESP32 or a real DG.

## Dashboard includes
- DG running/stopped demo status
- Mains status placeholder
- DG voltage placeholder
- Frequency (Hz) placeholder
- Battery voltage placeholder
- Running-hours placeholder
- Fault count and fault-history placeholder
- Demo START / STOP and AUTO / MANUAL controls
- Demo Bluetooth connect/disconnect UI

## Build later on Windows 11
Install Flutter SDK and Android Studio, then open a terminal in this project folder:
    flutter pub get
    flutter run

For an Android APK:
    flutter build apk --release

iPhone builds normally require macOS with Xcode.

## Before real DG use
Implement and test BLE communication, command acknowledgement, authentication, timeouts, watchdog/fail-safe behavior, hardware interlocks, and the protocol between ESP32 and Arduino UNO. The current controls only change demo UI state; all measurements are placeholders.
