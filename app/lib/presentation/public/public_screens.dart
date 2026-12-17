import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../application/auth_provider.dart';
import '../../core/theme/app_theme.dart';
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
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 640),
          child: _loading
              ? const Center(child: CircularProgressIndicator())
              : ListView.builder(
                  padding: const EdgeInsets.all(16),
                  itemCount: _campaigns.length,
                  itemBuilder: (_, i) {
                    final c = _campaigns[i];
                    final progress = c.goalQty > 0 ? (c.pledgedQty / c.goalQty).clamp(0.0, 1.0) : 0.0;
                    final pct = (progress * 100).round();
                    return Padding(
                      padding: const EdgeInsets.only(bottom: 12),
                      child: Card(
                        child: Padding(
                          padding: const EdgeInsets.all(16),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  Expanded(
                                    child: Text(
                                      c.title,
                                      style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16, color: AppColors.navy),
                                    ),
                                  ),
                                  if (c.demo) const DemoBadge(),
                                ],
                              ),
                              const SizedBox(height: 12),
                              ClipRRect(
                                borderRadius: BorderRadius.circular(999),
                                child: LinearProgressIndicator(
                                  value: progress,
                                  minHeight: 8,
                                  backgroundColor: AppColors.helpSoft,
                                  color: AppColors.helpPrimary,
                                ),
                              ),
                              const SizedBox(height: 8),
                              Row(
                                children: [
                                  Text(
                                    'Delivered: ${c.confirmedDeliveredQty} • Pledged: ${c.pledgedQty} / ${c.goalQty} ${c.unit}',
                                    style: const TextStyle(fontSize: 12, color: AppColors.slate),
                                  ),
                                  const Spacer(),
                                  Text('$pct%', style: const TextStyle(fontWeight: FontWeight.w700, color: AppColors.helpPrimary)),
                                ],
                              ),
                              const SizedBox(height: 12),
                              FilledButton.icon(
                                onPressed: () => _pledge(c.campaignId),
                                icon: const Icon(Icons.volunteer_activism_rounded, size: 18),
                                label: const Text('Pledge 2'),
                                style: FilledButton.styleFrom(backgroundColor: AppColors.helpPrimary),
                              ),
                            ],
                          ),
                        ),
                      ),
                    );
                  },
                ),
        ),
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
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 640),
          child: _loading
              ? const Center(child: CircularProgressIndicator())
              : ListView.builder(
                  padding: const EdgeInsets.all(16),
                  itemCount: _ngos.length,
                  itemBuilder: (_, i) {
                    final n = _ngos[i];
                    final sc = n.scoreComponents;
                    final insufficient = sc['insufficient_data'] == true;
                    return Padding(
                      padding: const EdgeInsets.only(bottom: 12),
                      child: Card(
                        child: Padding(
                          padding: const EdgeInsets.all(16),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  Container(
                                    padding: const EdgeInsets.all(8),
                                    decoration: BoxDecoration(
                                      color: AppColors.ngoSoft,
                                      borderRadius: BorderRadius.circular(10),
                                    ),
                                    child: const Icon(Icons.verified_user_rounded, color: AppColors.ngoPrimary, size: 20),
                                  ),
                                  const SizedBox(width: 10),
                                  Expanded(
                                    child: Text(
                                      n.name,
                                      style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16, color: AppColors.navy),
                                    ),
                                  ),
                                  if (n.demo) const DemoBadge(),
                                ],
                              ),
                              const SizedBox(height: 8),
                              Wrap(
                                spacing: 6,
                                runSpacing: 6,
                                children: n.needsServed
                                    .map((need) => Container(
                                          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                                          decoration: BoxDecoration(
                                            color: AppColors.bg,
                                            borderRadius: BorderRadius.circular(999),
                                            border: Border.all(color: AppColors.border),
                                          ),
                                          child: Text(need, style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w600)),
                                        ))
                                    .toList(),
                              ),
                              const SizedBox(height: 10),
                              if (insufficient)
                                Text(
                                  'Not enough data yet (sample size n=${sc['n'] ?? 0} < 5)',
                                  style: const TextStyle(color: AppColors.muted, fontSize: 13),
                                )
                              else
                                Wrap(
                                  spacing: 10,
                                  runSpacing: 6,
                                  children: [
                                    _MetricPill('n=${sc['n']}'),
                                    _MetricPill('Claim ${sc['claim_rate']}'),
                                    _MetricPill('Resolved ${sc['resolution_rate']}'),
                                    _MetricPill('Confirmed ${sc['recipient_confirmation_rate']}'),
                                    _MetricPill('Median ${sc['median_seconds_to_claim']}s'),
                                  ],
                                ),
                            ],
                          ),
                        ),
                      ),
                    );
                  },
                ),
        ),
      ),
    );
  }
}

class _MetricPill extends StatelessWidget {
  final String text;
  const _MetricPill(this.text);

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: AppColors.ngoSoft,
        borderRadius: BorderRadius.circular(8),
      ),
      child: Text(
        text,
        style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: AppColors.ngoPrimary),
      ),
    );
  }
}
