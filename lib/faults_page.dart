import 'package:flutter/material.dart';

class FaultEntry {
  final String title;
  final String time;
  FaultEntry(this.title, this.time);
}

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

  final List<FaultEntry> faults = [];

  void addSample() {
    setState(() {
      faults.insert(0, FaultEntry('SAMPLE: Crank fail', 'Demo entry'));
    });
  }

  void clearAll() {
    setState(() => faults.clear());
  }

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: ListView(
        padding: const EdgeInsets.fromLTRB(18, 14, 18, 24),
        children: [
          const Text('FAULTS', style: TextStyle(fontSize: 21, fontWeight: FontWeight.w900, letterSpacing: 2)),
          const SizedBox(height: 6),
          const Text('DEMO only. Real faults will come from the controller after ESP32 communication is set up.',
              style: TextStyle(color: muted, fontSize: 11, height: 1.4)),
          const SizedBox(height: 18),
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
                  label: const Text('CLEAR'),
                  style: OutlinedButton.styleFrom(foregroundColor: orange, side: const BorderSide(color: orange)),
                ),
              ),
            ],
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
            for (final f in faults)
              Container(
                margin: const EdgeInsets.only(bottom: 10),
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: red.withOpacity(.08),
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: red.withOpacity(.35)),
                ),
                child: Row(
                  children: [
                    const Icon(Icons.warning_amber_rounded, color: red),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(f.title, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 14)),
                          const SizedBox(height: 3),
                          Text(f.time, style: const TextStyle(color: muted, fontSize: 11)),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
        ],
      ),
    );
  }
}
