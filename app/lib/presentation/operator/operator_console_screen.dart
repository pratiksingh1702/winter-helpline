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
  final _emailCtrl = TextEditingController();
  final _passCtrl = TextEditingController();
  bool _obscurePass = true;
  bool _signingIn = false;
  String? _loginError;

  Map<String, List<dynamic>> _buckets = {};
  List<dynamic> _pendingParties = [];
  bool _loading = false;

  @override
  void initState() {
    super.initState();
    Future.microtask(() {
      if (ref.read(authProvider).isOperator) _load();
    });
  }

  @override
  void dispose() {
    _emailCtrl.dispose();
    _passCtrl.dispose();
    super.dispose();
  }

  Future<void> _signInOperator() async {
    final email = _emailCtrl.text.trim();
    final pass = _passCtrl.text;
    if (email.isEmpty || pass.isEmpty) {
      setState(() => _loginError = 'Enter operator email and password.');
      return;
    }
    setState(() {
      _signingIn = true;
      _loginError = null;
    });
    try {
      await ref.read(authProvider.notifier).signIn(email, pass);
      if (mounted && ref.read(authProvider).isOperator) {
        await _load();
      } else if (mounted) {
        setState(() => _loginError = 'This account does not have Operator permissions.');
      }
    } catch (_) {
      if (mounted) setState(() => _loginError = 'Sign-in failed. Check operator credentials.');
    } finally {
      if (mounted) setState(() => _signingIn = false);
    }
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
    final auth = ref.watch(authProvider);

    if (!auth.isAuthenticated || !auth.isOperator) {
      return Scaffold(
        backgroundColor: AppColors.bg,
        body: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 440),
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Card(
                child: Padding(
                  padding: const EdgeInsets.all(28),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Row(
                        children: [
                          Container(
                            padding: const EdgeInsets.all(10),
                            decoration: BoxDecoration(
                              color: AppColors.navy.withValues(alpha: 0.08),
                              borderRadius: BorderRadius.circular(14),
                            ),
                            child: const Icon(Icons.support_agent_rounded, color: AppColors.navy, size: 26),
                          ),
                          const SizedBox(width: 12),
                          const Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  'Operator Web Portal',
                                  style: TextStyle(fontSize: 19, fontWeight: FontWeight.w800, color: AppColors.navy),
                                ),
                                Text(
                                  'Winter Helpline Control Desk',
                                  style: TextStyle(fontSize: 12, color: AppColors.muted),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 22),
                      if (auth.isAuthenticated && !auth.isOperator) ...[
                        Container(
                          padding: const EdgeInsets.all(12),
                          decoration: BoxDecoration(
                            color: AppColors.warningSoft,
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: Text(
                            'Signed in as ${auth.email}, which is not an Operator account.',
                            style: const TextStyle(fontSize: 13, color: AppColors.navy, fontWeight: FontWeight.w600),
                          ),
                        ),
                        const SizedBox(height: 14),
                        FilledButton.icon(
                          onPressed: () => ref.read(authProvider.notifier).signOut(),
                          icon: const Icon(Icons.logout_rounded),
                          label: const Text('Sign Out & Switch Account'),
                          style: FilledButton.styleFrom(backgroundColor: AppColors.navy),
                        ),
                      ] else ...[
                        TextField(
                          controller: _emailCtrl,
                          keyboardType: TextInputType.emailAddress,
                          textInputAction: TextInputAction.next,
                          decoration: InputDecoration(
                            labelText: 'Operator Email',
                            prefixIcon: const Icon(Icons.admin_panel_settings_outlined, color: AppColors.navy),
                            filled: true,
                            fillColor: AppColors.bg,
                            border: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(16),
                              borderSide: BorderSide.none,
                            ),
                          ),
                        ),
                        const SizedBox(height: 12),
                        TextField(
                          controller: _passCtrl,
                          obscureText: _obscurePass,
                          onSubmitted: (_) => _signInOperator(),
                          decoration: InputDecoration(
                            labelText: 'Password',
                            prefixIcon: const Icon(Icons.lock_outline_rounded, color: AppColors.navy),
                            suffixIcon: IconButton(
                              onPressed: () => setState(() => _obscurePass = !_obscurePass),
                              icon: Icon(_obscurePass ? Icons.visibility_outlined : Icons.visibility_off_outlined),
                            ),
                            filled: true,
                            fillColor: AppColors.bg,
                            border: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(16),
                              borderSide: BorderSide.none,
                            ),
                          ),
                        ),
                        if (_loginError != null) ...[
                          const SizedBox(height: 10),
                          Text(_loginError!, style: const TextStyle(color: AppColors.danger, fontSize: 12)),
                        ],
                        const SizedBox(height: 18),
                        FilledButton(
                          onPressed: _signingIn ? null : _signInOperator,
                          style: FilledButton.styleFrom(
                            backgroundColor: AppColors.navy,
                            padding: const EdgeInsets.symmetric(vertical: 15),
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                          ),
                          child: _signingIn
                              ? const SizedBox(
                                  height: 18,
                                  width: 18,
                                  child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                                )
                              : const Text('Sign In to Operator Portal'),
                        ),
                      ],
                      const SizedBox(height: 10),
                      TextButton(
                        onPressed: () => context.go('/'),
                        child: const Text('Back to Public Map'),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      );
    }

    final bucketOrder = [
      ('life_threatening', '112 / Life-Threatening', AppColors.dangerSoft, AppColors.danger),
      ('needs_details', 'Missed Calls (Needs Details)', AppColors.infoSoft, AppColors.info),
      ('unclear', 'Unclear / Out-of-Area', AppColors.warningSoft, AppColors.warning),
      ('escalated', 'Escalated (Unclaimed SLA)', AppColors.needSoft, AppColors.needPrimary),
      ('claimed_no_progress', 'Claimed — No Progress', AppColors.ngoSoft, AppColors.ngoPrimary),
    ];

    return Scaffold(
      backgroundColor: AppColors.bg,
      appBar: AppBar(
        title: const Row(
          children: [
            Icon(Icons.support_agent_rounded, color: AppColors.navy, size: 22),
            SizedBox(width: 10),
            Text('Operator Web Portal'),
          ],
        ),
        leading: IconButton(icon: const Icon(Icons.public_rounded), tooltip: 'Public Map', onPressed: () => context.go('/')),
        actions: [
          if (auth.email != null)
            Center(
              child: Padding(
                padding: const EdgeInsets.only(right: 8),
                child: Text(auth.email!, style: const TextStyle(fontSize: 12, color: AppColors.muted)),
              ),
            ),
          IconButton(icon: const Icon(Icons.refresh_rounded), tooltip: 'Refresh', onPressed: _load),
          TextButton.icon(
            onPressed: () => ref.read(authProvider.notifier).signOut(),
            icon: const Icon(Icons.logout_rounded, size: 18),
            label: const Text('Sign Out'),
          ),
        ],
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 1040),
                child: ListView(
                  padding: const EdgeInsets.fromLTRB(20, 14, 20, 40),
                  children: [
                    // Summary KPI Strip
                    Wrap(
                      spacing: 12,
                      runSpacing: 12,
                      children: [
                        _KpiChip('112 Urgent', (_buckets['life_threatening'] ?? const []).length, AppColors.danger),
                        _KpiChip('Missed Calls', (_buckets['needs_details'] ?? const []).length, AppColors.info),
                        _KpiChip('Unclear / Area', (_buckets['unclear'] ?? const []).length, AppColors.warning),
                        _KpiChip('Escalated SLA', (_buckets['escalated'] ?? const []).length, AppColors.needPrimary),
                        _KpiChip('Pending NGOs', _pendingParties.length, AppColors.ngoPrimary),
                      ],
                    ),
                    const SizedBox(height: 16),

                    // Consent Reminder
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
                    const SizedBox(height: 20),

                    Text(
                      'Pending NGO Approvals (${_pendingParties.length})',
                      style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w800),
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
                    const SizedBox(height: 20),

                    Text(
                      'Priority Ticket Queues',
                      style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w800),
                    ),
                    const SizedBox(height: 8),
                    ...bucketOrder.map((b) {
                      final items = _buckets[b.$1] ?? const [];
                      return Padding(
                        padding: const EdgeInsets.only(bottom: 10),
                        child: Card(
                          clipBehavior: Clip.antiAlias,
                          child: ExpansionTile(
                            initiallyExpanded: items.isNotEmpty,
                            collapsedBackgroundColor: b.$3.withValues(alpha: 0.45),
                            backgroundColor: b.$3.withValues(alpha: 0.25),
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
                                margin: const EdgeInsets.fromLTRB(12, 4, 12, 10),
                                child: Padding(
                                  padding: const EdgeInsets.all(14),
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
              ),
            ),
    );
  }
}

class _KpiChip extends StatelessWidget {
  final String label;
  final int count;
  final Color color;
  const _KpiChip(this.label, this.count, this.color);

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppColors.border),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 8,
            height: 8,
            decoration: BoxDecoration(color: color, shape: BoxShape.circle),
          ),
          const SizedBox(width: 8),
          Text('$label: ', style: const TextStyle(fontSize: 12, color: AppColors.slate, fontWeight: FontWeight.w600)),
          Text('$count', style: TextStyle(fontSize: 14, color: color, fontWeight: FontWeight.w800)),
        ],
      ),
    );
  }
}
