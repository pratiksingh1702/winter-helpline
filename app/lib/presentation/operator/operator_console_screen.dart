import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../application/auth_provider.dart';
import '../../core/theme/app_theme.dart';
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
      ('life_threatening', '112 / Life-Threatening', AppColors.dangerSoft, AppColors.danger),
      ('needs_details', 'Missed Calls (Needs Details)', AppColors.infoSoft, AppColors.info),
      ('unclear', 'Unclear / Needs Review', AppColors.warningSoft, AppColors.warning),
      ('escalated', 'Escalated (Unclaimed SLA)', AppColors.needSoft, AppColors.needPrimary),
      ('claimed_no_progress', 'Claimed — No Progress', AppColors.ngoSoft, AppColors.ngoPrimary),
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
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 32),
              children: [
                Container(
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: AppColors.infoSoft,
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: AppColors.info.withValues(alpha: 0.25)),
                  ),
                  child: const Row(
                    children: [
                      Icon(Icons.record_voice_over_rounded, color: AppColors.info),
                      SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          'Callback Consent Script: "This call may be recorded to help arrange assistance."',
                          style: TextStyle(fontWeight: FontWeight.w600, fontSize: 13, color: AppColors.navy),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 16),
                Text(
                  'Pending NGO Approvals (${_pendingParties.length})',
                  style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700),
                ),
                const SizedBox(height: 8),
                if (_pendingParties.isEmpty)
                  const Card(
                    child: Padding(
                      padding: EdgeInsets.all(14),
                      child: Text('No pending NGO applications.', style: TextStyle(color: AppColors.muted, fontSize: 13)),
                    ),
                  )
                else
                  ..._pendingParties.map(
                    (p) => Padding(
                      padding: const EdgeInsets.only(bottom: 8),
                      child: Card(
                        child: ListTile(
                          title: Text(p['name']?.toString() ?? '', style: const TextStyle(fontWeight: FontWeight.w700)),
                          subtitle: Text(p['org_registration_info']?.toString() ?? ''),
                          trailing: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              TextButton(onPressed: () => _approveParty(p['party_id'], false), child: const Text('Reject')),
                              FilledButton(
                                onPressed: () => _approveParty(p['party_id'], true),
                                style: FilledButton.styleFrom(backgroundColor: AppColors.success),
                                child: const Text('Approve'),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                const SizedBox(height: 16),
                ...bucketOrder.map((b) {
                  final items = _buckets[b.$1] ?? const [];
                  return Padding(
                    padding: const EdgeInsets.only(bottom: 10),
                    child: Card(
                      clipBehavior: Clip.antiAlias,
                      child: ExpansionTile(
                        initiallyExpanded: items.isNotEmpty,
                        collapsedBackgroundColor: b.$3.withValues(alpha: 0.45),
                        backgroundColor: b.$3.withValues(alpha: 0.3),
                        title: Row(
                          children: [
                            Container(
                              width: 10,
                              height: 10,
                              decoration: BoxDecoration(color: b.$4, shape: BoxShape.circle),
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Text(
                                '${b.$2} (${items.length})',
                                style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 14),
                              ),
                            ),
                          ],
                        ),
                        children: items.map((t) {
                          final tid = t['ticket_id'].toString();
                          final consent = t['consent_recorded'] == true;
                          return Card(
                            margin: const EdgeInsets.fromLTRB(12, 4, 12, 8),
                            child: Padding(
                              padding: const EdgeInsets.all(12),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Row(
                                    children: [
                                      StatusChip(status: t['status'].toString()),
                                      const SizedBox(width: 8),
                                      Text(
                                        t['channel']?.toString() ?? '',
                                        style: const TextStyle(fontSize: 12, color: AppColors.muted),
                                      ),
                                    ],
                                  ),
                                  const SizedBox(height: 6),
                                  Text(
                                    'Phone: ${t['caller_phone'] ?? 'N/A'} • Location: ${t['location_text'] ?? 'Unknown'}',
                                    style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13),
                                  ),
                                  if (t['summary_en'] != null) ...[
                                    const SizedBox(height: 4),
                                    Text('Summary: ${t['summary_en']}', style: const TextStyle(fontSize: 13, color: AppColors.slate)),
                                  ],
                                  if (t['operator_task'] != null) ...[
                                    const SizedBox(height: 4),
                                    Text(
                                      'Task: ${t['operator_task']}',
                                      style: const TextStyle(fontWeight: FontWeight.w700, color: AppColors.needPrimary, fontSize: 13),
                                    ),
                                  ],
                                  const SizedBox(height: 10),
                                  Wrap(
                                    spacing: 8,
                                    runSpacing: 6,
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
                      ),
                    ),
                  );
                }),
              ],
            ),
    );
  }
}
