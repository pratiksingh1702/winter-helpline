import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../application/auth_provider.dart';
import '../../core/network/api_exception.dart';
import '../../core/theme/app_theme.dart';
import '../../data/models/models.dart';
import '../common_widgets/widgets.dart';

class NgoDashboardScreen extends ConsumerStatefulWidget {
  const NgoDashboardScreen({super.key});

  @override
  ConsumerState<NgoDashboardScreen> createState() => _NgoDashboardScreenState();
}

class _NgoDashboardScreenState extends ConsumerState<NgoDashboardScreen> {
  List<TicketItem> _nearby = [];
  List<TicketItem> _claimed = [];
  List<OfferItem> _offers = [];
  bool _loading = false;
  bool _available = true;
  final _nameCtrl = TextEditingController();
  final _regCtrl = TextEditingController();

  @override
  void initState() {
    super.initState();
    Future.microtask(_load);
  }

  @override
  void dispose() {
    _nameCtrl.dispose();
    _regCtrl.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    final auth = ref.read(authProvider);
    final party = auth.party;
    if (party != null && party['available'] is bool) {
      _available = party['available'] as bool;
    }
    if (!auth.isApprovedNgo) return;
    setState(() => _loading = true);
    try {
      final dio = ref.read(dioProvider);
      final r1 = await dio.get('/v1/ngo/tickets', queryParameters: {'scope': 'nearby'});
      final r2 = await dio.get('/v1/ngo/tickets', queryParameters: {'scope': 'claimed'});
      final r3 = await dio.get('/v1/ngo/offers/nearby');
      if (mounted) {
        setState(() {
          _nearby = (r1.data['tickets'] as List).map((e) => TicketItem.fromJson(Map<String, dynamic>.from(e))).toList();
          _claimed = (r2.data['tickets'] as List).map((e) => TicketItem.fromJson(Map<String, dynamic>.from(e))).toList();
          _offers = (r3.data['offers'] as List).map((e) => OfferItem.fromJson(Map<String, dynamic>.from(e))).toList();
        });
      }
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _toggleAvailability(bool value) async {
    setState(() => _available = value);
    try {
      await ref.read(dioProvider).patch('/v1/ngo/availability', data: {'available': value});
      await ref.read(authProvider.notifier).fetchMe();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(value ? 'NGO marked Available for new requests' : 'NGO paused from new matching')),
        );
      }
    } catch (_) {
      if (mounted) setState(() => _available = !value);
    }
  }

  Future<void> _apply() async {
    await ref.read(dioProvider).post('/v1/ngo/applications', data: {
      'name': _nameCtrl.text.trim(),
      'org_registration_info': _regCtrl.text.trim(),
    });
    await ref.read(authProvider.notifier).fetchMe();
  }

  Future<void> _claim(String ticketId) async {
    try {
      await ref.read(dioProvider).post('/v1/ngo/tickets/$ticketId/claim', data: {});
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Ticket claimed!')));
      }
      await _load();
    } on DioException catch (e) {
      final apiErr = e.error;
      final msg = apiErr is ApiException && apiErr.statusCode == 409
          ? 'Already claimed by another NGO.'
          : 'Could not claim ticket.';
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
      }
      await _load();
    }
  }

  Future<void> _setStatus(String ticketId, String status) async {
    final phoneCtrl = TextEditingController();
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(status == 'ARRANGED' ? 'Mark Help Arranged' : 'Mark Request Resolved'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Enter the helper/volunteer mobile number to share with the person in need:',
              style: TextStyle(fontSize: 13, color: AppColors.slate),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: phoneCtrl,
              keyboardType: TextInputType.phone,
              decoration: const InputDecoration(
                labelText: 'Assigned Helper Mobile',
                hintText: 'e.g. +91 98765 43210',
              ),
            ),
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.of(ctx).pop(false), child: const Text('Cancel')),
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            style: FilledButton.styleFrom(backgroundColor: AppColors.ngoPrimary),
            child: Text(status == 'ARRANGED' ? 'Confirm Arranged' : 'Confirm Resolved'),
          ),
        ],
      ),
    );
    if (confirmed != true) {
      phoneCtrl.dispose();
      return;
    }
    final phone = phoneCtrl.text.trim();
    phoneCtrl.dispose();
    await ref.read(dioProvider).post(
      '/v1/ngo/tickets/$ticketId/status',
      data: {
        'status': status,
        if (phone.isNotEmpty) 'helper_phone': phone,
      },
    );
    await _load();
  }

  Future<void> _acceptOffer(String offerId) async {
    await ref.read(dioProvider).post('/v1/ngo/offers/$offerId/accept', data: {});
    await _load();
  }

  @override
  Widget build(BuildContext context) {
    final auth = ref.watch(authProvider);
    final party = auth.party;

    if (party == null) {
      return Scaffold(
        appBar: AppBar(title: const Text('Apply as NGO'), leading: IconButton(icon: const Icon(Icons.home), onPressed: () => context.go('/'))),
        body: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 520),
            child: ListView(
              padding: const EdgeInsets.all(20),
              children: [
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        TextField(controller: _nameCtrl, decoration: const InputDecoration(labelText: 'NGO Name')),
                        const SizedBox(height: 12),
                        TextField(controller: _regCtrl, decoration: const InputDecoration(labelText: 'Registration / Verification Info')),
                        const SizedBox(height: 16),
                        FilledButton(onPressed: _apply, child: const Text('Submit NGO Application')),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    }

    if (!auth.isApprovedNgo) {
      return Scaffold(
        appBar: AppBar(title: const Text('NGO Verification Pending'), leading: IconButton(icon: const Icon(Icons.home), onPressed: () => context.go('/'))),
        body: Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Card(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(Icons.hourglass_top_rounded, size: 48, color: AppColors.warning),
                    const SizedBox(height: 12),
                    Text('Status: ${party['verification_status']}', style: Theme.of(context).textTheme.titleLarge),
                    const SizedBox(height: 8),
                    const Text(
                      'An operator must manually approve your NGO before you can view or claim tickets.',
                      textAlign: TextAlign.center,
                      style: TextStyle(color: AppColors.slate),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      );
    }

    return DefaultTabController(
      length: 3,
      child: Scaffold(
        appBar: AppBar(
          title: Text(party['name']?.toString() ?? 'NGO Dashboard'),
          leading: IconButton(icon: const Icon(Icons.home), onPressed: () => context.go('/')),
          actions: [IconButton(icon: const Icon(Icons.refresh), onPressed: _load)],
          bottom: TabBar(
            labelColor: AppColors.ngoPrimary,
            indicatorColor: AppColors.ngoPrimary,
            tabs: [
              Tab(text: 'Nearby (${_nearby.length})'),
              Tab(text: 'Claimed (${_claimed.length})'),
              Tab(text: 'Offers (${_offers.length})'),
            ],
          ),
        ),
        body: Column(
          children: [
            Container(
              color: Colors.white,
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
              child: SwitchListTile(
                dense: true,
                contentPadding: EdgeInsets.zero,
                title: const Text('Available to receive requests', style: TextStyle(fontWeight: FontWeight.w600, fontSize: 14)),
                subtitle: Text(
                  _available ? 'Active in 10-minute matching pool' : 'Paused — new tickets will skip your NGO',
                  style: const TextStyle(fontSize: 12, color: AppColors.muted),
                ),
                value: _available,
                activeThumbColor: AppColors.ngoPrimary,
                onChanged: _toggleAvailability,
              ),
            ),
            const Divider(height: 1),
            Expanded(
              child: _loading
                  ? const Center(child: CircularProgressIndicator())
                  : TabBarView(
                      children: [
                        _nearby.isEmpty
                            ? const Center(child: Text('No nearby open requests right now.', style: TextStyle(color: AppColors.muted)))
                            : ListView.builder(
                                padding: const EdgeInsets.all(14),
                                itemCount: _nearby.length,
                                itemBuilder: (_, i) {
                                  final t = _nearby[i];
                                  return Padding(
                                    padding: const EdgeInsets.only(bottom: 10),
                                    child: Card(
                                      child: Padding(
                                        padding: const EdgeInsets.all(14),
                                        child: Column(
                                          crossAxisAlignment: CrossAxisAlignment.start,
                                          children: [
                                            Row(
                                              children: [
                                                StatusChip(status: t.status),
                                                const SizedBox(width: 8),
                                                if (t.urgency != null)
                                                  Text(
                                                    t.urgency!,
                                                    style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: AppColors.needPrimary),
                                                  ),
                                                const Spacer(),
                                                if (t.demo) const DemoBadge(),
                                              ],
                                            ),
                                            const SizedBox(height: 8),
                                            Text(
                                              '${t.needType ?? 'NEED'} • ${t.locationText ?? 'Ludhiana'}',
                                              style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 15),
                                            ),
                                            if (t.summaryEn != null && t.summaryEn!.isNotEmpty) ...[
                                              const SizedBox(height: 4),
                                              Text(t.summaryEn!, style: const TextStyle(fontSize: 13, color: AppColors.slate)),
                                            ],
                                            const SizedBox(height: 8),
                                            Row(
                                              children: [
                                                Expanded(
                                                  child: Text(
                                                    'Phone: ${(t.callerPhoneMasked == null || t.callerPhoneMasked!.isEmpty) ? 'Hidden until claimed' : t.callerPhoneMasked}',
                                                    style: const TextStyle(fontSize: 12, color: AppColors.muted),
                                                  ),
                                                ),
                                                FilledButton(
                                                  onPressed: () => _claim(t.ticketId),
                                                  style: FilledButton.styleFrom(backgroundColor: AppColors.ngoPrimary),
                                                  child: const Text('Claim'),
                                                ),
                                              ],
                                            ),
                                          ],
                                        ),
                                      ),
                                    ),
                                  );
                                },
                              ),
                        _claimed.isEmpty
                            ? const Center(child: Text('No claimed requests yet.', style: TextStyle(color: AppColors.muted)))
                            : ListView.builder(
                                padding: const EdgeInsets.all(14),
                                itemCount: _claimed.length,
                                itemBuilder: (_, i) {
                                  final t = _claimed[i];
                                  return Padding(
                                    padding: const EdgeInsets.only(bottom: 10),
                                    child: Card(
                                      child: Padding(
                                        padding: const EdgeInsets.all(14),
                                        child: Column(
                                          crossAxisAlignment: CrossAxisAlignment.start,
                                          children: [
                                            Row(children: [StatusChip(status: t.status), const SizedBox(width: 8), if (t.demo) const DemoBadge()]),
                                            const SizedBox(height: 8),
                                            Text('${t.needType ?? 'NEED'} • ${t.locationText ?? ''}', style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 15)),
                                            const SizedBox(height: 4),
                                            Text('Caller Phone: ${t.callerPhone ?? 'Not provided'}', style: const TextStyle(color: AppColors.slate)),
                                            const SizedBox(height: 10),
                                            Wrap(
                                              spacing: 8,
                                              children: [
                                                if (t.status == 'CLAIMED')
                                                  OutlinedButton(onPressed: () => _setStatus(t.ticketId, 'ARRANGED'), child: const Text('Mark Arranged')),
                                                if (t.status == 'CLAIMED' || t.status == 'ARRANGED')
                                                  FilledButton(
                                                    onPressed: () => _setStatus(t.ticketId, 'RESOLVED'),
                                                    style: FilledButton.styleFrom(backgroundColor: AppColors.success),
                                                    child: const Text('Mark Resolved'),
                                                  ),
                                              ],
                                            ),
                                          ],
                                        ),
                                      ),
                                    ),
                                  );
                                },
                              ),
                        _offers.isEmpty
                            ? const Center(child: Text('No nearby donor offers.', style: TextStyle(color: AppColors.muted)))
                            : ListView.builder(
                                padding: const EdgeInsets.all(14),
                                itemCount: _offers.length,
                                itemBuilder: (_, i) {
                                  final o = _offers[i];
                                  return Padding(
                                    padding: const EdgeInsets.only(bottom: 10),
                                    child: Card(
                                      child: ListTile(
                                        leading: Container(
                                          padding: const EdgeInsets.all(8),
                                          decoration: BoxDecoration(
                                            color: AppColors.helpSoft,
                                            borderRadius: BorderRadius.circular(10),
                                          ),
                                          child: const Icon(Icons.volunteer_activism_rounded, color: AppColors.helpPrimary),
                                        ),
                                        title: Text('${o.quantity}x ${o.itemType}', style: const TextStyle(fontWeight: FontWeight.w700)),
                                        subtitle: Text(o.locationText),
                                        trailing: FilledButton(
                                          onPressed: () => _acceptOffer(o.offerId),
                                          style: FilledButton.styleFrom(backgroundColor: AppColors.helpPrimary),
                                          child: const Text('Accept'),
                                        ),
                                      ),
                                    ),
                                  );
                                },
                              ),
                      ],
                    ),
            ),
          ],
        ),
      ),
    );
  }
}
