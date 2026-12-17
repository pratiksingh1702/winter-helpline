import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../application/auth_provider.dart';
import '../../core/network/api_exception.dart';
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
  final _nameCtrl = TextEditingController();
  final _regCtrl = TextEditingController();

  @override
  void initState() {
    super.initState();
    Future.microtask(_load);
  }

  Future<void> _load() async {
    final auth = ref.read(authProvider);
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
    await ref.read(dioProvider).post('/v1/ngo/tickets/$ticketId/status', data: {'status': status});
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
        body: Padding(
          padding: const EdgeInsets.all(20),
          child: Column(
            children: [
              TextField(controller: _nameCtrl, decoration: const InputDecoration(labelText: 'NGO Name', border: OutlineInputBorder())),
              const SizedBox(height: 10),
              TextField(controller: _regCtrl, decoration: const InputDecoration(labelText: 'Registration / Verification Info', border: OutlineInputBorder())),
              const SizedBox(height: 14),
              FilledButton(onPressed: _apply, child: const Text('Submit NGO Application')),
            ],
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
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(Icons.hourglass_top, size: 48, color: Colors.orange),
                const SizedBox(height: 12),
                Text('Status: ${party['verification_status']}', style: Theme.of(context).textTheme.titleLarge),
                const SizedBox(height: 8),
                const Text('An operator must manually approve your NGO before you can view or claim tickets.'),
              ],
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
          bottom: const TabBar(
            tabs: [
              Tab(text: 'Nearby Needs'),
              Tab(text: 'My Claimed'),
              Tab(text: 'Donor Offers'),
            ],
          ),
        ),
        body: _loading
            ? const Center(child: CircularProgressIndicator())
            : TabBarView(
                children: [
                  ListView.builder(
                    padding: const EdgeInsets.all(12),
                    itemCount: _nearby.length,
                    itemBuilder: (_, i) {
                      final t = _nearby[i];
                      return Card(
                        child: ListTile(
                          title: Text('${t.needType ?? 'NEED'} • ${t.locationText ?? 'Ludhiana'}'),
                          subtitle: Text('${t.summaryEn ?? ''}\nPhone: ${(t.callerPhoneMasked == null || t.callerPhoneMasked!.isEmpty) ? 'Hidden until claimed' : t.callerPhoneMasked} • Urgency: ${t.urgency ?? ''}'),
                          isThreeLine: true,
                          trailing: FilledButton(
                            onPressed: () => _claim(t.ticketId),
                            child: const Text('Claim'),
                          ),
                        ),
                      );
                    },
                  ),
                  ListView.builder(
                    padding: const EdgeInsets.all(12),
                    itemCount: _claimed.length,
                    itemBuilder: (_, i) {
                      final t = _claimed[i];
                      return Card(
                        child: Padding(
                          padding: const EdgeInsets.all(12),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(children: [StatusChip(status: t.status), const SizedBox(width: 8), if (t.demo) const DemoBadge()]),
                              const SizedBox(height: 6),
                              Text('${t.needType ?? 'NEED'} • ${t.locationText ?? ''}', style: const TextStyle(fontWeight: FontWeight.bold)),
                              Text('Caller Phone: ${t.callerPhone ?? 'Not provided'}'),
                              const SizedBox(height: 8),
                              Wrap(
                                spacing: 8,
                                children: [
                                  if (t.status == 'CLAIMED')
                                    OutlinedButton(onPressed: () => _setStatus(t.ticketId, 'ARRANGED'), child: const Text('Mark Arranged')),
                                  if (t.status == 'CLAIMED' || t.status == 'ARRANGED')
                                    FilledButton(onPressed: () => _setStatus(t.ticketId, 'RESOLVED'), child: const Text('Mark Resolved')),
                                ],
                              ),
                            ],
                          ),
                        ),
                      );
                    },
                  ),
                  ListView.builder(
                    padding: const EdgeInsets.all(12),
                    itemCount: _offers.length,
                    itemBuilder: (_, i) {
                      final o = _offers[i];
                      return Card(
                        child: ListTile(
                          title: Text('${o.quantity}x ${o.itemType}'),
                          subtitle: Text(o.locationText),
                          trailing: FilledButton(onPressed: () => _acceptOffer(o.offerId), child: const Text('Accept')),
                        ),
                      );
                    },
                  ),
                ],
              ),
      ),
    );
  }
}
