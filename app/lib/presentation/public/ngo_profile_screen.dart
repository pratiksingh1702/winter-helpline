import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:latlong2/latlong.dart';
import '../../application/auth_provider.dart';
import '../../core/theme/app_theme.dart';
import '../../data/models/models.dart';
import '../common_widgets/widgets.dart';

class NgoProfileDetailScreen extends ConsumerStatefulWidget {
  final String partyId;
  final NgoPublicProfile? initialProfile;

  const NgoProfileDetailScreen({
    super.key,
    required this.partyId,
    this.initialProfile,
  });

  @override
  ConsumerState<NgoProfileDetailScreen> createState() => _NgoProfileDetailScreenState();
}

class _NgoProfileDetailScreenState extends ConsumerState<NgoProfileDetailScreen> {
  NgoPublicProfile? _ngo;
  bool _loading = false;

  static const _demoCoords = <String, LatLng>{
    'DEMO_NGO_SEVA_BUSSTAND': LatLng(30.8985, 75.8460),
    'DEMO_NGO_RAHAT_CLOCKTOWER': LatLng(30.9110, 75.8535),
    'DEMO_NGO_MODELTOWN': LatLng(30.8852, 75.8435),
  };

  @override
  void initState() {
    super.initState();
    _ngo = widget.initialProfile;
    if (_ngo == null) {
      _load();
    }
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    try {
      final resp = await ref.read(dioProvider).get('/v1/public/ngos/${widget.partyId}');
      if (mounted) {
        setState(() {
          _ngo = NgoPublicProfile.fromJson(Map<String, dynamic>.from(resp.data['ngo'] as Map));
        });
      }
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final ngo = _ngo;
    final point = _demoCoords[widget.partyId] ?? const LatLng(30.9010, 75.8573);

    return Scaffold(
      backgroundColor: AppColors.bg,
      body: _loading && ngo == null
          ? const Center(child: CircularProgressIndicator())
          : ngo == null
              ? Center(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Text('NGO profile not found.'),
                      const SizedBox(height: 12),
                      FilledButton(onPressed: () => context.go('/'), child: const Text('Back Home')),
                    ],
                  ),
                )
              : CustomScrollView(
                  slivers: [
                    SliverAppBar(
                      expandedHeight: 230,
                      pinned: true,
                      backgroundColor: Colors.white,
                      leading: Padding(
                        padding: const EdgeInsets.all(8),
                        child: CircleAvatar(
                          backgroundColor: Colors.white.withValues(alpha: 0.92),
                          child: IconButton(
                            icon: const Icon(Icons.arrow_back_rounded, color: AppColors.navy),
                            onPressed: () => context.canPop() ? context.pop() : context.go('/'),
                          ),
                        ),
                      ),
                      flexibleSpace: FlexibleSpaceBar(
                        background: Stack(
                          fit: StackFit.expand,
                          children: [
                            FlutterMap(
                              options: MapOptions(initialCenter: point, initialZoom: 13.5),
                              children: [
                                TileLayer(
                                  urlTemplate:
                                      'https://{s}.basemaps.cartocdn.com/rastertiles/voyager/{z}/{x}/{y}{r}.png',
                                  subdomains: const ['a', 'b', 'c', 'd'],
                                  userAgentPackageName: 'org.winterhelpline.app',
                                ),
                                CircleLayer(
                                  circles: [
                                    CircleMarker(
                                      point: point,
                                      radius: 65,
                                      color: AppColors.ngoPrimary.withValues(alpha: 0.14),
                                      borderColor: AppColors.ngoPrimary.withValues(alpha: 0.45),
                                      borderStrokeWidth: 1.5,
                                    ),
                                  ],
                                ),
                                MarkerLayer(
                                  markers: [
                                    Marker(
                                      point: point,
                                      width: 48,
                                      height: 48,
                                      child: Container(
                                        decoration: BoxDecoration(
                                          color: AppColors.ngoPrimary,
                                          shape: BoxShape.circle,
                                          border: Border.all(color: Colors.white, width: 3),
                                        ),
                                        child: const Icon(Icons.apartment_rounded, color: Colors.white, size: 22),
                                      ),
                                    ),
                                  ],
                                ),
                              ],
                            ),
                            Positioned(
                              left: 0,
                              right: 0,
                              bottom: 0,
                              height: 70,
                              child: IgnorePointer(
                                child: DecoratedBox(
                                  decoration: BoxDecoration(
                                    gradient: LinearGradient(
                                      begin: Alignment.topCenter,
                                      end: Alignment.bottomCenter,
                                      colors: [Colors.transparent, AppColors.bg],
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                    SliverToBoxAdapter(
                      child: Center(
                        child: ConstrainedBox(
                          constraints: const BoxConstraints(maxWidth: 620),
                          child: Padding(
                            padding: const EdgeInsets.fromLTRB(20, 8, 20, 40),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Hero(
                                  tag: 'ngo_hero_${ngo.partyId}',
                                  child: Material(
                                    color: Colors.transparent,
                                    child: Row(
                                      children: [
                                        Container(
                                          padding: const EdgeInsets.all(14),
                                          decoration: BoxDecoration(
                                            color: AppColors.ngoSoft,
                                            borderRadius: BorderRadius.circular(18),
                                          ),
                                          child: const Icon(
                                            Icons.verified_user_rounded,
                                            color: AppColors.ngoPrimary,
                                            size: 28,
                                          ),
                                        ),
                                        const SizedBox(width: 14),
                                        Expanded(
                                          child: Column(
                                            crossAxisAlignment: CrossAxisAlignment.start,
                                            children: [
                                              Text(
                                                ngo.name,
                                                style: const TextStyle(
                                                  fontSize: 21,
                                                  fontWeight: FontWeight.w800,
                                                  color: AppColors.navy,
                                                ),
                                              ),
                                              const SizedBox(height: 6),
                                              Wrap(
                                                spacing: 8,
                                                runSpacing: 6,
                                                children: [
                                                  Container(
                                                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                                                    decoration: BoxDecoration(
                                                      color: ngo.available ? AppColors.successSoft : AppColors.warningSoft,
                                                      borderRadius: BorderRadius.circular(999),
                                                    ),
                                                    child: Text(
                                                      ngo.available ? 'Active • Receiving Requests' : 'Currently Paused',
                                                      style: TextStyle(
                                                        fontSize: 11,
                                                        fontWeight: FontWeight.w700,
                                                        color: ngo.available ? AppColors.success : AppColors.warning,
                                                      ),
                                                    ),
                                                  ),
                                                  if (ngo.demo) const DemoBadge(),
                                                ],
                                              ),
                                            ],
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                                const SizedBox(height: 22),
                                const Text(
                                  'About This Partner',
                                  style: TextStyle(fontSize: 15, fontWeight: FontWeight.w800, color: AppColors.navy),
                                ),
                                const SizedBox(height: 6),
                                Text(
                                  'Verified local winter relief partner operating within ${ngo.serviceRadiusKm?.round() ?? 10} km of its Ludhiana hub. Responds to 10-minute dispatch alerts for ${ngo.needsServed.join(", ").toLowerCase()}.',
                                  style: const TextStyle(fontSize: 14, color: AppColors.slate, height: 1.5),
                                ),
                                const SizedBox(height: 20),
                                const Text(
                                  'Aid Categories',
                                  style: TextStyle(fontSize: 15, fontWeight: FontWeight.w800, color: AppColors.navy),
                                ),
                                const SizedBox(height: 10),
                                Wrap(
                                  spacing: 8,
                                  runSpacing: 8,
                                  children: ngo.needsServed
                                      .map((need) => Container(
                                            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
                                            decoration: BoxDecoration(
                                              color: Colors.white,
                                              borderRadius: BorderRadius.circular(999),
                                              border: Border.all(color: AppColors.border),
                                            ),
                                            child: Text(
                                              need,
                                              style: const TextStyle(
                                                fontSize: 12,
                                                fontWeight: FontWeight.w700,
                                                color: AppColors.navy,
                                              ),
                                            ),
                                          ))
                                      .toList(),
                                ),
                                const SizedBox(height: 24),
                                const Text(
                                  'Public Transparency Score',
                                  style: TextStyle(fontSize: 15, fontWeight: FontWeight.w800, color: AppColors.navy),
                                ),
                                const SizedBox(height: 10),
                                if (ngo.scoreComponents['insufficient_data'] == true)
                                  Container(
                                    width: double.infinity,
                                    padding: const EdgeInsets.all(16),
                                    decoration: BoxDecoration(
                                      color: Colors.white,
                                      borderRadius: BorderRadius.circular(18),
                                    ),
                                    child: Text(
                                      'Not enough completed requests yet to compute reliability rates (sample size n=${ngo.scoreComponents['n'] ?? 0} < 5).',
                                      style: const TextStyle(fontSize: 13, color: AppColors.slate),
                                    ),
                                  )
                                else
                                  Wrap(
                                    spacing: 10,
                                    runSpacing: 10,
                                    children: [
                                      _StatTile('Completed Sample', 'n = ${ngo.scoreComponents['n']}'),
                                      _StatTile('Claim Rate', '${ngo.scoreComponents['claim_rate']}'),
                                      _StatTile('Resolution Rate', '${ngo.scoreComponents['resolution_rate']}'),
                                      _StatTile('Confirmed', '${ngo.scoreComponents['recipient_confirmation_rate']}'),
                                      _StatTile('Median Claim', '${ngo.scoreComponents['median_seconds_to_claim']}s'),
                                    ],
                                  ),
                                const SizedBox(height: 28),
                                Row(
                                  children: [
                                    Expanded(
                                      child: FilledButton.icon(
                                        onPressed: () => context.go('/need-help'),
                                        icon: const Icon(Icons.sos_rounded),
                                        label: const Text('Request Help Nearby'),
                                        style: FilledButton.styleFrom(
                                          backgroundColor: AppColors.needPrimary,
                                          padding: const EdgeInsets.symmetric(vertical: 15),
                                        ),
                                      ),
                                    ),
                                    const SizedBox(width: 10),
                                    Expanded(
                                      child: FilledButton.tonalIcon(
                                        onPressed: () => context.go('/offer-help'),
                                        icon: const Icon(Icons.volunteer_activism_rounded),
                                        label: const Text('Donate'),
                                        style: FilledButton.styleFrom(
                                          backgroundColor: AppColors.helpSoft,
                                          foregroundColor: AppColors.helpPrimary,
                                          padding: const EdgeInsets.symmetric(vertical: 15),
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
    );
  }
}

class _StatTile extends StatelessWidget {
  final String label;
  final String value;
  const _StatTile(this.label, this.value);

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(label, style: const TextStyle(fontSize: 11, color: AppColors.muted, fontWeight: FontWeight.w600)),
          const SizedBox(height: 2),
          Text(value, style: const TextStyle(fontSize: 15, color: AppColors.ngoPrimary, fontWeight: FontWeight.w800)),
        ],
      ),
    );
  }
}
