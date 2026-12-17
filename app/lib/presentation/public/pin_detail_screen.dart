import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:latlong2/latlong.dart';
import '../../application/auth_provider.dart';
import '../../core/theme/app_theme.dart';
import '../../data/models/models.dart';

class PinDetailScreen extends ConsumerStatefulWidget {
  final String pinId;
  final MapPinItem? initialPin;

  const PinDetailScreen({
    super.key,
    required this.pinId,
    this.initialPin,
  });

  @override
  ConsumerState<PinDetailScreen> createState() => _PinDetailScreenState();
}

class _PinDetailScreenState extends ConsumerState<PinDetailScreen> {
  MapPinItem? _pin;
  bool _loading = false;
  bool _resolving = false;

  @override
  void initState() {
    super.initState();
    _pin = widget.initialPin;
    if (_pin == null) _load();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    try {
      final resp = await ref.read(dioProvider).get('/v1/public/pins');
      final list = (resp.data['pins'] as List)
          .map((e) => MapPinItem.fromJson(Map<String, dynamic>.from(e as Map)))
          .toList();
      for (final p in list) {
        if (p.pinId == widget.pinId) {
          if (mounted) setState(() => _pin = p);
          break;
        }
      }
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _resolve() async {
    setState(() => _resolving = true);
    try {
      await ref.read(dioProvider).post('/v1/public/pins/${widget.pinId}/resolve', data: {});
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Marked as cleared / helped!')),
        );
        context.canPop() ? context.pop() : context.go('/');
      }
    } catch (_) {
      if (mounted) setState(() => _resolving = false);
    }
  }

  (IconData, Color, String, String) _meta(String pinType) {
    switch (pinType) {
      case 'NEED_HELP':
        return (
          Icons.sos_rounded,
          AppColors.needPrimary,
          'PERSON IN NEED HERE',
          'Someone pinned this spot requesting urgent winter aid. NGOs and nearby helpers can respond or create an official 10-minute dispatch ticket.'
        );
      case 'FREE_FOOD':
        return (
          Icons.restaurant_rounded,
          const Color(0xFFD97706),
          'FREE FOOD SERVING',
          'Free warm meals or langar reported at this location. Anyone in need can visit directly.'
        );
      case 'FREE_SHELTER':
        return (
          Icons.night_shelter_rounded,
          AppColors.info,
          'FREE NIGHT SHELTER',
          'Shelter / rain basera space reported open here for anyone needing warmth tonight.'
        );
      case 'ITEM_AVAILABLE':
        return (
          Icons.volunteer_activism_rounded,
          AppColors.helpPrimary,
          'WINTER ITEMS AVAILABLE',
          'Blankets, warm clothes, or supplies reported available at this location.'
        );
      case 'HAZARD':
        return (
          Icons.warning_amber_rounded,
          AppColors.danger,
          'WINTER HAZARD ALERT',
          'Caution advised at this location (severe cold spot, fog, or blocked road).'
        );
      default:
        return (Icons.place_rounded, AppColors.navy, pinType, 'Community map update.');
    }
  }

  @override
  Widget build(BuildContext context) {
    final pin = _pin;
    if (_loading && pin == null) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }
    if (pin == null) {
      return Scaffold(
        body: Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Text('This pin is no longer active.'),
              const SizedBox(height: 12),
              FilledButton(onPressed: () => context.go('/'), child: const Text('Back to Map')),
            ],
          ),
        ),
      );
    }

    final meta = _meta(pin.pinType);
    final pt = LatLng(pin.lat, pin.lon);
    final isNeed = pin.pinType == 'NEED_HELP';

    return Scaffold(
      backgroundColor: AppColors.bg,
      body: CustomScrollView(
        slivers: [
          SliverAppBar(
            expandedHeight: 240,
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
                    options: MapOptions(initialCenter: pt, initialZoom: 14.5),
                    children: [
                      TileLayer(
                        urlTemplate: 'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
                        userAgentPackageName: 'org.winterhelpline.app',
                      ),
                      CircleLayer(
                        circles: [
                          CircleMarker(
                            point: pt,
                            radius: 55,
                            color: meta.$2.withValues(alpha: 0.16),
                            borderColor: meta.$2.withValues(alpha: 0.5),
                            borderStrokeWidth: 1.5,
                          ),
                        ],
                      ),
                      MarkerLayer(
                        markers: [
                          Marker(
                            point: pt,
                            width: 48,
                            height: 48,
                            child: Container(
                              decoration: BoxDecoration(
                                color: meta.$2,
                                shape: BoxShape.circle,
                                border: Border.all(color: Colors.white, width: 3),
                              ),
                              child: Icon(meta.$1, color: Colors.white, size: 22),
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
                            colors: [AppColors.bg.withValues(alpha: 0.0), AppColors.bg],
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
                      Row(
                        children: [
                          Hero(
                            tag: 'pin_avatar_${pin.pinId}',
                            child: Container(
                              padding: const EdgeInsets.all(14),
                              decoration: BoxDecoration(
                                color: meta.$2,
                                shape: BoxShape.circle,
                                border: Border.all(color: Colors.white, width: 3),
                              ),
                              child: Icon(meta.$1, color: Colors.white, size: 26),
                            ),
                          ),
                          const SizedBox(width: 14),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  meta.$3,
                                  style: TextStyle(
                                    fontSize: 11,
                                    fontWeight: FontWeight.w800,
                                    color: meta.$2,
                                    letterSpacing: 0.5,
                                  ),
                                ),
                                const SizedBox(height: 4),
                                Text(
                                  pin.title,
                                  style: const TextStyle(
                                    fontSize: 21,
                                    fontWeight: FontWeight.w800,
                                    color: AppColors.navy,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 20),
                      Container(
                        width: double.infinity,
                        padding: const EdgeInsets.all(16),
                        decoration: BoxDecoration(
                          color: Colors.white,
                          borderRadius: BorderRadius.circular(18),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              isNeed ? 'How to Help Here' : 'What is Available Here',
                              style: const TextStyle(
                                fontSize: 14,
                                fontWeight: FontWeight.w800,
                                color: AppColors.navy,
                              ),
                            ),
                            const SizedBox(height: 6),
                            Text(
                              pin.description.isNotEmpty ? pin.description : meta.$4,
                              style: const TextStyle(fontSize: 14, color: AppColors.slate, height: 1.45),
                            ),
                            const SizedBox(height: 12),
                            Row(
                              children: [
                                const Icon(Icons.location_on_outlined, size: 16, color: AppColors.muted),
                                const SizedBox(width: 6),
                                Text(
                                  '${pin.lat.toStringAsFixed(4)}, ${pin.lon.toStringAsFixed(4)}',
                                  style: const TextStyle(fontSize: 12, color: AppColors.muted),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 22),
                      if (isNeed) ...[
                        SizedBox(
                          width: double.infinity,
                          child: FilledButton.icon(
                            onPressed: () => context.go('/offer-help'),
                            icon: const Icon(Icons.volunteer_activism_rounded),
                            label: const Text('I Can Help This Person'),
                            style: FilledButton.styleFrom(
                              backgroundColor: AppColors.helpPrimary,
                              padding: const EdgeInsets.symmetric(vertical: 15),
                            ),
                          ),
                        ),
                        const SizedBox(height: 10),
                        SizedBox(
                          width: double.infinity,
                          child: FilledButton.tonalIcon(
                            onPressed: () => context.go('/need-help'),
                            icon: const Icon(Icons.sos_rounded),
                            label: const Text('Send Official 10-Min NGO Request'),
                            style: FilledButton.styleFrom(
                              backgroundColor: AppColors.needSoft,
                              foregroundColor: AppColors.needPrimary,
                              padding: const EdgeInsets.symmetric(vertical: 15),
                            ),
                          ),
                        ),
                      ] else ...[
                        SizedBox(
                          width: double.infinity,
                          child: FilledButton.icon(
                            onPressed: () => context.go('/need-help'),
                            icon: const Icon(Icons.sos_rounded),
                            label: const Text('Still Need Help? Request Nearby NGO'),
                            style: FilledButton.styleFrom(
                              backgroundColor: AppColors.needPrimary,
                              padding: const EdgeInsets.symmetric(vertical: 15),
                            ),
                          ),
                        ),
                      ],
                      const SizedBox(height: 12),
                      SizedBox(
                        width: double.infinity,
                        child: OutlinedButton.icon(
                          onPressed: _resolving ? null : _resolve,
                          icon: const Icon(Icons.check_circle_outline_rounded),
                          label: Text(_resolving
                              ? 'Updating...'
                              : (isNeed ? 'Mark Person Helped' : 'Mark Cleared / Finished')),
                        ),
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
