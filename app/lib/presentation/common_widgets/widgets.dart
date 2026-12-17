import 'package:flutter/material.dart';

class DemoBadge extends StatelessWidget {
  const DemoBadge({super.key});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: Colors.amber.shade100,
        borderRadius: BorderRadius.circular(6),
        border: Border.all(color: Colors.amber.shade700),
      ),
      child: Text(
        'DEMO DATA',
        style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: Colors.amber.shade900),
      ),
    );
  }
}

class Emergency112Banner extends StatelessWidget {
  const Emergency112Banner({super.key});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(14),
      margin: const EdgeInsets.only(bottom: 12),
      decoration: BoxDecoration(
        color: Colors.red.shade50,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: Colors.red.shade700, width: 1.5),
      ),
      child: Row(
        children: [
          Icon(Icons.emergency, color: Colors.red.shade800, size: 28),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              'LIFE-THREATENING EMERGENCY: Please call 112 now. Winter Helpline cannot replace emergency medical or police services.',
              style: TextStyle(color: Colors.red.shade900, fontWeight: FontWeight.w700),
            ),
          ),
        ],
      ),
    );
  }
}

class StatusChip extends StatelessWidget {
  final String status;
  const StatusChip({super.key, required this.status});

  @override
  Widget build(BuildContext context) {
    Color bg = Colors.blueGrey.shade100;
    if (status == 'CLAIMED' || status == 'ARRANGED' || status == 'RESOLVED') {
      bg = Colors.green.shade100;
    } else if (status == 'ESCALATED' || status == 'UNCLEAR') {
      bg = Colors.orange.shade100;
    } else if (status == 'NOTIFIED' || status == 'MATCHING') {
      bg = Colors.blue.shade100;
    }
    return Chip(
      label: Text(status, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600)),
      backgroundColor: bg,
      visualDensity: VisualDensity.compact,
    );
  }
}
