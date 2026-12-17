import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../application/auth_provider.dart';
import '../../data/models/models.dart';
import '../common_widgets/widgets.dart';

class CampaignsScreen extends ConsumerStatefulWidget {
  const CampaignsScreen({super.key});

  @override
  ConsumerState<CampaignsScreen> createState() => _CampaignsScreenState();
}

class _CampaignsScreenState extends ConsumerState<CampaignsScreen> {
  List<CampaignItem> _campaigns = [];
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    Future.microtask(_load);
  }

  Future<void> _load() async {
    try {
      final resp = await ref.read(dioProvider).get('/v1/public/campaigns');
      if (mounted) {
        setState(() {
          _campaigns = (resp.data['campaigns'] as List).map((e) => CampaignItem.fromJson(Map<String, dynamic>.from(e))).toList();
          _loading = false;
        });
      }
    } catch (_) {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _pledge(String campaignId) async {
    if (!ref.read(authProvider).isAuthenticated) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Please sign in first to pledge.')));
      return;
    }
    await ref.read(dioProvider).post('/v1/campaigns/$campaignId/pledge', data: {'qty': 2});
    await _load();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Winter Campaigns'), leading: IconButton(icon: const Icon(Icons.home), onPressed: () => context.go('/'))),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : ListView.builder(
              padding: const EdgeInsets.all(16),
              itemCount: _campaigns.length,
              itemBuilder: (_, i) {
                final c = _campaigns[i];
                final progress = c.goalQty > 0 ? (c.pledgedQty / c.goalQty).clamp(0.0, 1.0) : 0.0;
                return Card(
                  child: Padding(
                    padding: const EdgeInsets.all(14),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Expanded(child: Text(c.title, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16))),
                            if (c.demo) const DemoBadge(),
                          ],
                        ),
                        const SizedBox(height: 8),
                        LinearProgressIndicator(value: progress),
                        const SizedBox(height: 6),
                        Text('Delivered: ${c.confirmedDeliveredQty} | Pledged: ${c.pledgedQty} / Goal: ${c.goalQty} ${c.unit}'),
                        const SizedBox(height: 8),
                        FilledButton(onPressed: () => _pledge(c.campaignId), child: const Text('Pledge 2')),
                      ],
                    ),
                  ),
                );
              },
            ),
    );
  }
}

class NgoTransparencyScreen extends ConsumerStatefulWidget {
  const NgoTransparencyScreen({super.key});

  @override
  ConsumerState<NgoTransparencyScreen> createState() => _NgoTransparencyScreenState();
}

class _NgoTransparencyScreenState extends ConsumerState<NgoTransparencyScreen> {
  List<NgoPublicProfile> _ngos = [];
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    Future.microtask(_load);
  }

  Future<void> _load() async {
    try {
      final resp = await ref.read(dioProvider).get('/v1/public/ngos');
      if (mounted) {
        setState(() {
          _ngos = (resp.data['ngos'] as List).map((e) => NgoPublicProfile.fromJson(Map<String, dynamic>.from(e))).toList();
          _loading = false;
        });
      }
    } catch (_) {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Verified NGO Transparency'), leading: IconButton(icon: const Icon(Icons.home), onPressed: () => context.go('/'))),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : ListView.builder(
              padding: const EdgeInsets.all(16),
              itemCount: _ngos.length,
              itemBuilder: (_, i) {
                final n = _ngos[i];
                final sc = n.scoreComponents;
                final insufficient = sc['insufficient_data'] == true;
                return Card(
                  child: Padding(
                    padding: const EdgeInsets.all(14),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Expanded(child: Text(n.name, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16))),
                            if (n.demo) const DemoBadge(),
                          ],
                        ),
                        Text('Needs served: ${n.needsServed.join(", ")}'),
                        const SizedBox(height: 8),
                        if (insufficient)
                          Text('Not enough data yet (sample size n=${sc['n'] ?? 0} < 5)', style: TextStyle(color: Colors.grey.shade700))
                        else
                          Text(
                            'n=${sc['n']} • Claim rate: ${sc['claim_rate']} • Resolution rate: ${sc['resolution_rate']} • Confirmed: ${sc['recipient_confirmation_rate']} • Median claim: ${sc['median_seconds_to_claim']}s',
                          ),
                      ],
                    ),
                  ),
                );
              },
            ),
    );
  }
}
