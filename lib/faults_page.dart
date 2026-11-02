import 'package:flutter/material.dart';

class FaultType {
  final String name;
  final String meaning;
  final bool warning;

  const FaultType(this.name, this.meaning, {this.warning = false});
}

const List<FaultType> kFaultTypes = [
  FaultType('CRANK FAIL', 'All crank attempts used, DG did not start'),
  FaultType('DG STOP FAIL', 'Stop command given, DG still running'),
  FaultType('DG NO VOLTAGE', 'DG running but no voltage sensed'),
  FaultType('DG TRIP', 'DG stopped by itself while running'),
  FaultType('DG LOW VOLTAGE', 'DG voltage below the safe limit'),
  FaultType('DG HIGH VOLTAGE', 'DG voltage above the safe limit'),
  FaultType('MAINS FAIL', 'Mains supply is not present', warning: true),
  FaultType('MAINS VOLTAGE LOW', 'Mains voltage below the set limit', warning: true),
  FaultType('MAINS VOLTAGE HIGH', 'Mains voltage above the set limit', warning: true),
];

class FaultEntry {
  final FaultType type;
  final String time;
  FaultEntry(this.type, this.time);
}

/// Shared list of active faults. HOME and FAULTS both read this.
/// Later, the ESP32/controller messages will fill this list.
final ValueNotifier<List<FaultEntry>> faultStore = ValueNotifier<List<FaultEntry>>(<FaultEntry>[]);

class FaultsPage extends StatefulWidget {
  const FaultsPage({super.key});

  @override
  State<FaultsPage> createState() => _FaultsPageState();
}

class _FaultsPageState extends State<FaultsPage> {
  static const orange = Color(0xFFFF9800);
  static const cyan = Color(0xFF10B8D0);
  static const panel = Color(0xFF1B2D42);
  static const muted = Color(0xFF9FB0C2);
  static const red = Color(0xFFFF5964);
  static const amber = Color(0xFFFFC857);

  int nextSample = 0;

  void addSample() {
    final entry = FaultEntry(kFaultTypes[nextSample % kFaultTypes.length], 'Demo entry');
    nextSample++;
    faultStore.value = [entry, ...faultStore.value];
  }

  void clearAll() {
    faultStore.value = <FaultEntry>[];
  }

  void acknowledgeAlarms() {
    faultStore.value = faultStore.value.where((f) => f.type.warning).toList();
    final messenger = ScaffoldMessenger.of(context);
    messenger.clearSnackBars();
    messenger.showSnackBar(
      SnackBar(
        content: const Text(
          'Alarms acknowledged on this phone',
          style: TextStyle(color: Colors.white, fontWeight: FontWeight.w600),
        ),
        backgroundColor: panel,
        behavior: SnackBarBehavior.floating,
        duration: const Duration(seconds: 2),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<List<FaultEntry>>(
      valueListenable: faultStore,
      builder: (context, faults, _) {
        final alarmList = faults.where((f) => !f.type.warning).toList();
        final warningList = faults.where((f) => f.type.warning).toList();
        final ordered = [...alarmList, ...warningList];

        return SafeArea(
          child: ListView(
            padding: const EdgeInsets.fromLTRB(18, 14, 18, 24),
            children: [
              const Text('FAULTS', style: TextStyle(fontSize: 21, fontWeight: FontWeight.w900, letterSpacing: 2)),
              const SizedBox(height: 6),
              const Text(
                'DEMO only. Real faults will come from the controller after ESP32 communication is set up. Acknowledge clears the alarm on this phone only.',
                style: TextStyle(color: muted, fontSize: 11, height: 1.4),
              ),
              const SizedBox(height: 18),
              Row(
                children: [
                  Expanded(child: _countCard('ALARMS', alarmList.length, red)),
                  const SizedBox(width: 12),
                  Expanded(child: _countCard('WARNINGS', warningList.length, amber)),
                ],
              ),
              const SizedBox(height: 14),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: addSample,
                      icon: const Icon(Icons.add),
                      label: const Text('SAMPLE'),
                      style: OutlinedButton.styleFrom(foregroundColor: cyan, side: const BorderSide(color: cyan)),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: faults.isEmpty ? null : clearAll,
                      icon: const Icon(Icons.delete_outline),
                      label: const Text('CLEAR ALL'),
                      style: OutlinedButton.styleFrom(foregroundColor: orange, side: const BorderSide(color: orange)),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              SizedBox(
                width: double.infinity,
                child: FilledButton.icon(
                  onPressed: alarmList.isEmpty ? null : () => _hint(context),
                  onLongPress: alarmList.isEmpty ? null : acknowledgeAlarms,
                  icon: const Icon(Icons.check_circle_outline),
                  label: const Text('HOLD TO ACKNOWLEDGE ALARMS'),
                  style: FilledButton.styleFrom(
                    backgroundColor: red,
                    foregroundColor: Colors.black,
                    padding: const EdgeInsets.symmetric(vertical: 14),
                    textStyle: const TextStyle(fontWeight: FontWeight.w900, letterSpacing: 1),
                  ),
                ),
              ),
              const SizedBox(height: 14),
              if (faults.isEmpty)
                Container(
                  padding: const EdgeInsets.all(18),
                  decoration: BoxDecoration(
                    color: panel,
                    borderRadius: BorderRadius.circular(18),
                    border: Border.all(color: Colors.white.withOpacity(.06)),
                  ),
                  child: const Row(
                    children: [
                      Icon(Icons.check_circle_outline, color: cyan),
                      SizedBox(width: 10),
                      Expanded(
                        child: Text('No faults recorded.', style: TextStyle(color: muted, fontSize: 13)),
                      ),
                    ],
                  ),
                )
              else
                for (final f in ordered) _faultTile(f),
            ],
          ),
        );
      },
    );
  }

  void _hint(BuildContext context) {
    final messenger = ScaffoldMessenger.of(context);
    messenger.clearSnackBars();
    messenger.showSnackBar(
      SnackBar(
        content: const Text(
          'Hold the button to acknowledge',
          style: TextStyle(color: Colors.white, fontWeight: FontWeight.w600),
        ),
        backgroundColor: panel,
        behavior: SnackBarBehavior.floating,
        duration: const Duration(seconds: 2),
      ),
    );
  }

  Widget _countCard(String title, int count, Color color) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: color.withOpacity(.08),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: color.withOpacity(.35)),
      ),
      child: Row(
        children: [
          Text('$count', style: TextStyle(color: color, fontSize: 26, fontWeight: FontWeight.w900)),
          const SizedBox(width: 12),
          Text(title, style: const TextStyle(color: muted, fontSize: 11, fontWeight: FontWeight.bold, letterSpacing: 1.2)),
        ],
      ),
    );
  }

  Widget _faultTile(FaultEntry f) {
    final Color color = f.type.warning ? amber : red;
    final IconData icon = f.type.warning ? Icons.info_outline : Icons.warning_amber_rounded;
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: color.withOpacity(.08),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: color.withOpacity(.35)),
      ),
      child: Row(
        children: [
          Icon(icon, color: color),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(f.type.name, style: TextStyle(color: color, fontWeight: FontWeight.w800, fontSize: 14)),
                const SizedBox(height: 3),
                Text(f.type.meaning, style: const TextStyle(color: Colors.white, fontSize: 12)),
                const SizedBox(height: 3),
                Text(f.time, style: const TextStyle(color: muted, fontSize: 11)),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
