import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../application/auth_provider.dart';
import '../common_widgets/widgets.dart';

class OperatorConsoleScreen extends ConsumerStatefulWidget {
  const OperatorConsoleScreen({super.key});

  @override
  ConsumerState<OperatorConsoleScreen> createState() => _OperatorConsoleScreenState();
}

class _OperatorConsoleScreenState extends ConsumerState<OperatorConsoleScreen> {
  Map<String, List<dynamic>> _buckets = {};
  List<dynamic> _pendingParties = [];
  bool _loading = false;

  @override
  void initState() {
    super.initState();
    Future.microtask(_load);
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    try {
      final dio = ref.read(dioProvider);
      final q = await dio.get('/v1/operator/queue');
      final p = await dio.get('/v1/operator/parties', queryParameters: {'status': 'PENDING'});
      if (mounted) {
        setState(() {
          _buckets = Map<String, List<dynamic>>.from(
            (q.data['buckets'] as Map).map((k, v) => MapEntry(k.toString(), List<dynamic>.from(v as List))),
          );
          _pendingParties = List<dynamic>.from(p.data['parties'] as List);
        });
      }
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _approveParty(String partyId, bool approve) async {
    final action = approve ? 'approve' : 'reject';
    await ref.read(dioProvider).post('/v1/operator/parties/$partyId/$action', data: {});
    await _load();
  }

  Future<void> _toggleConsent(String ticketId, bool val) async {
    await ref.read(dioProvider).post('/v1/operator/tickets/$ticketId/consent', data: {'consent_recorded': val});
    await _load();
  }

  Future<void> _startMatching(String ticketId) async {
    await ref.read(dioProvider).post('/v1/operator/tickets/$ticketId/start-matching', data: {'sla_scale': 0.1});
    await _load();
  }

  Future<void> _closeNoMatch(String ticketId) async {
    await ref.read(dioProvider).post('/v1/operator/tickets/$ticketId/close-no-match', data: {});
    await _load();
  }

  @override
  Widget build(BuildContext context) {
    final bucketOrder = [
      ('life_threatening', '112 / Life-Threatening', Colors.red.shade50),
      ('needs_details', 'Missed Calls (Needs Details)', Colors.blue.shade50),
      ('unclear', 'Unclear / Needs Review', Colors.orange.shade50),
      ('escalated', 'Escalated (Unclaimed SLA)', Colors.amber.shade50),
      ('claimed_no_progress', 'Claimed — No Progress', Colors.purple.shade50),
    ];

    return Scaffold(
      appBar: AppBar(
        title: const Text('Operator Console'),
        leading: IconButton(icon: const Icon(Icons.home), onPressed: () => context.go('/')),
        actions: [IconButton(icon: const Icon(Icons.refresh), onPressed: _load)],
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : ListView(
              padding: const EdgeInsets.all(16),
              children: [
                const Card(
                  child: Padding(
                    padding: EdgeInsets.all(12),
                    child: Text(
                      'Callback Consent Script: "This call may be recorded to help arrange assistance."',
                      style: TextStyle(fontWeight: FontWeight.w600),
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                Text('Pending NGO Approvals (${_pendingParties.length})', style: Theme.of(context).textTheme.titleMedium),
                ..._pendingParties.map((p) => Card(
                      child: ListTile(
                        title: Text(p['name']?.toString() ?? ''),
                        subtitle: Text(p['org_registration_info']?.toString() ?? ''),
                        trailing: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            TextButton(onPressed: () => _approveParty(p['party_id'], false), child: const Text('Reject')),
                            FilledButton(onPressed: () => _approveParty(p['party_id'], true), child: const Text('Approve')),
                          ],
                        ),
                      ),
                    )),
                const Divider(height: 28),
                ...bucketOrder.map((b) {
                  final items = _buckets[b.$1] ?? const [];
                  return ExpansionTile(
                    initiallyExpanded: items.isNotEmpty,
                    backgroundColor: b.$3,
                    title: Text('${b.$2} (${items.length})', style: const TextStyle(fontWeight: FontWeight.bold)),
                    children: items.map((t) {
                      final tid = t['ticket_id'].toString();
                      final consent = t['consent_recorded'] == true;
                      return Card(
                        margin: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
                        child: Padding(
                          padding: const EdgeInsets.all(12),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  StatusChip(status: t['status'].toString()),
                                  const SizedBox(width: 8),
                                  Text(t['channel']?.toString() ?? ''),
                                ],
                              ),
                              const SizedBox(height: 4),
                              Text('Phone: ${t['caller_phone'] ?? 'N/A'} • Location: ${t['location_text'] ?? 'Unknown'}'),
                              if (t['summary_en'] != null) Text('Summary: ${t['summary_en']}'),
                              if (t['operator_task'] != null)
                                Text('Task: ${t['operator_task']}', style: const TextStyle(fontWeight: FontWeight.bold, color: Colors.deepOrange)),
                              const SizedBox(height: 8),
                              Wrap(
                                spacing: 8,
                                children: [
                                  FilterChip(
                                    label: const Text('Consent Recorded'),
                                    selected: consent,
                                    onSelected: (v) => _toggleConsent(tid, v),
                                  ),
                                  if (t['status'] == 'UNCLEAR' || t['status'] == 'NEEDS_DETAILS')
                                    OutlinedButton(onPressed: () => _startMatching(tid), child: const Text('Start Matching')),
                                  if (t['status'] == 'ESCALATED')
                                    OutlinedButton(onPressed: () => _closeNoMatch(tid), child: const Text('Close No-Match')),
                                ],
                              ),
                            ],
                          ),
                        ),
                      );
                    }).toList(),
                  );
                }),
              ],
            ),
    );
  }
}
