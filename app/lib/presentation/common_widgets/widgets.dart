import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';
import '../../core/theme/app_theme.dart';

class DemoBadge extends StatelessWidget {
  const DemoBadge({super.key});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: AppColors.warningSoft,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: AppColors.warning.withValues(alpha: 0.5)),
      ),
      child: const Text(
        'DEMO DATA',
        style: TextStyle(fontSize: 10, fontWeight: FontWeight.w700, color: AppColors.warning),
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
      margin: const EdgeInsets.only(bottom: 14),
      decoration: BoxDecoration(
        color: AppColors.dangerSoft,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppColors.danger, width: 1.5),
      ),
      child: const Row(
        children: [
          Icon(Icons.emergency, color: AppColors.danger, size: 28),
          SizedBox(width: 12),
          Expanded(
            child: Text(
              'LIFE-THREATENING EMERGENCY: Please call 112 now. Winter Helpline cannot replace emergency medical or police services.',
              style: TextStyle(color: AppColors.danger, fontWeight: FontWeight.w700, height: 1.3),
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
    Color bg = AppColors.bg;
    Color fg = AppColors.slate;
    if (status == 'CLAIMED' || status == 'ARRANGED' || status == 'RESOLVED') {
      bg = AppColors.successSoft;
      fg = AppColors.success;
    } else if (status == 'ESCALATED' || status == 'UNCLEAR' || status == 'NEEDS_DETAILS') {
      bg = AppColors.warningSoft;
      fg = AppColors.warning;
    } else if (status == 'NOTIFIED' || status == 'MATCHING' || status == 'TRIAGED') {
      bg = AppColors.infoSoft;
      fg = AppColors.info;
    } else if (status == 'CANCELLED' || status == 'CLOSED_NO_MATCH') {
      bg = AppColors.dangerSoft;
      fg = AppColors.danger;
    }
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(20)),
      child: Text(
        status,
        style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: fg),
      ),
    );
  }
}

/// Visual 4-stage progress tracker for pending/active/completed requests.
class RequestTimelineStepper extends StatelessWidget {
  final String status;
  final String? helperName;

  const RequestTimelineStepper({super.key, required this.status, this.helperName});

  int _activeIndex() {
    switch (status) {
      case 'NEEDS_DETAILS':
      case 'EXTRACTING':
      case 'UNCLEAR':
        return 1;
      case 'TRIAGED':
      case 'MATCHING':
      case 'NOTIFIED':
        return 2;
      case 'CLAIMED':
      case 'ARRANGED':
        return 3;
      case 'RESOLVED':
        return 4;
      default:
        return 1;
    }
  }

  @override
  Widget build(BuildContext context) {
    final step = _activeIndex();
    final isEscalated = status == 'ESCALATED';
    final steps = [
      ('Received', Icons.check_circle_outline),
      ('Reviewing', Icons.manage_search),
      (isEscalated ? 'Operator Follow-Up' : 'Matching NGOs', Icons.hub_outlined),
      (helperName != null ? 'Help Coming' : 'NGO Assigned', Icons.local_shipping_outlined),
    ];

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppColors.border),
      ),
      child: Row(
        children: List.generate(steps.length, (i) {
          final done = step > i + 1 || (status == 'RESOLVED' && i == 3);
          final active = step == i + 1;
          final color = done
              ? AppColors.success
              : (active ? (isEscalated ? AppColors.warning : AppColors.info) : AppColors.muted.withValues(alpha: 0.4));
          return Expanded(
            child: Column(
              children: [
                AnimatedContainer(
                  duration: const Duration(milliseconds: 300),
                  width: 34,
                  height: 34,
                  decoration: BoxDecoration(
                    color: color.withValues(alpha: 0.14),
                    shape: BoxShape.circle,
                    border: Border.all(color: color, width: active ? 2 : 1),
                  ),
                  child: Icon(done ? Icons.check : steps[i].$2, size: 17, color: color),
                ),
                const SizedBox(height: 6),
                Text(
                  steps[i].$1,
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: active || done ? FontWeight.w700 : FontWeight.w500,
                    color: active || done ? AppColors.navy : AppColors.muted,
                  ),
                ),
              ],
            ),
          );
        }),
      ),
    );
  }
}

/// Interactive OpenStreetMap tracker showing request location and nearby/helping NGOs.
class HelpTrackingMap extends StatelessWidget {
  final double? requestLat;
  final double? requestLon;
  final String? locationText;
  final String? status;
  final String? helperName;
  final double height;

  const HelpTrackingMap({
    super.key,
    this.requestLat,
    this.requestLon,
    this.locationText,
    this.status,
    this.helperName,
    this.height = 220,
  });

  static const _demoNgoPoints = [
    (LatLng(30.8985, 75.8460), 'Demo Seva Trust'),
    (LatLng(30.9110, 75.8535), 'Demo Rahat Foundation'),
    (LatLng(30.8852, 75.8435), 'Demo Model Town Care'),
  ];

  static const _knownAreas = <String, LatLng>{
    'jalandhar': LatLng(31.3260, 75.5762),
    'chandigarh': LatLng(30.7333, 76.7794),
    'amritsar': LatLng(31.6340, 74.8723),
    'patiala': LatLng(30.3398, 76.3869),
    'phagwara': LatLng(31.2240, 75.7708),
    'khanna': LatLng(30.7071, 76.2222),
    'sarabha nagar': LatLng(30.8842, 75.8229),
    'model town': LatLng(30.8852, 75.8435),
    'bus stand': LatLng(30.8979, 75.8430),
    'railway station': LatLng(30.9121, 75.8490),
    'clock tower': LatLng(30.9096, 75.8530),
    'ludhiana': LatLng(30.9010, 75.8573),
  };

  LatLng? _resolvePoint() {
    if (requestLat != null && requestLon != null) {
      return LatLng(requestLat!, requestLon!);
    }
    final loc = (locationText ?? '').trim().toLowerCase();
    if (loc.isNotEmpty) {
      for (final entry in _knownAreas.entries) {
        if (loc.contains(entry.key)) return entry.value;
      }
    }
    if (status == 'MATCHING' || status == 'CLAIMED' || status == 'ARRANGED' || status == 'RESOLVED') {
      return const LatLng(30.9010, 75.8573);
    }
    return null;
  }

  @override
  Widget build(BuildContext context) {
    final reqPoint = _resolvePoint();
    final isUnclear = status == 'UNCLEAR';

    if (reqPoint == null) {
      return Container(
        height: 120,
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: isUnclear ? AppColors.warningSoft : AppColors.infoSoft,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: AppColors.border),
        ),
        child: Row(
          children: [
            Icon(
              isUnclear ? Icons.location_off_rounded : Icons.location_searching_rounded,
              color: isUnclear ? AppColors.warning : AppColors.info,
              size: 30,
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    locationText != null && locationText!.isNotEmpty
                        ? 'Requested area: $locationText'
                        : 'Waiting for location confirmation',
                    style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 14, color: AppColors.navy),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    isUnclear
                        ? 'Location is outside our 35 km Ludhiana zone or needs operator verification.'
                        : 'Tip: Use GPS when submitting for an exact live map pin.',
                    style: const TextStyle(fontSize: 12, color: AppColors.slate),
                  ),
                ],
              ),
            ),
          ],
        ),
      );
    }

    LatLng? helperPoint;
    if (helperName != null) {
      for (final p in _demoNgoPoints) {
        if (helperName!.toLowerCase().contains(p.$2.toLowerCase().split(' ')[1])) {
          helperPoint = p.$1;
          break;
        }
      }
      helperPoint ??= _demoNgoPoints.first.$1;
    }

    final showNgoPins = !isUnclear && status != 'ESCALATED' && status != 'CLOSED_NO_MATCH';

    return ClipRRect(
      borderRadius: BorderRadius.circular(16),
      child: Container(
        height: height,
        decoration: BoxDecoration(
          border: Border.all(color: AppColors.border),
          borderRadius: BorderRadius.circular(16),
        ),
        child: Stack(
          children: [
            FlutterMap(
              key: ValueKey('${reqPoint.latitude}_${reqPoint.longitude}_${status ?? ''}'),
              options: MapOptions(
                initialCenter: reqPoint,
                initialZoom: isUnclear ? 12.0 : 13.0,
              ),
              children: [
                TileLayer(
                  urlTemplate: 'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
                  userAgentPackageName: 'org.winterhelpline.app',
                ),
                if (helperPoint != null)
                  PolylineLayer(
                    polylines: [
                      Polyline(
                        points: [helperPoint, reqPoint],
                        color: AppColors.helpPrimary,
                        strokeWidth: 4.0,
                      ),
                    ],
                  ),
                CircleLayer(
                  circles: [
                    CircleMarker(
                      point: reqPoint,
                      radius: 60,
                      color: (isUnclear ? AppColors.warning : AppColors.needPrimary).withValues(alpha: 0.14),
                      borderColor: (isUnclear ? AppColors.warning : AppColors.needPrimary).withValues(alpha: 0.55),
                      borderStrokeWidth: 1.5,
                    ),
                  ],
                ),
                MarkerLayer(
                  markers: [
                    Marker(
                      point: reqPoint,
                      width: 44,
                      height: 44,
                      child: Icon(
                        Icons.location_pin,
                        color: isUnclear ? AppColors.warning : AppColors.needPrimary,
                        size: 38,
                      ),
                    ),
                    if (helperPoint != null)
                      Marker(
                        point: helperPoint,
                        width: 44,
                        height: 44,
                        child: Container(
                          decoration: const BoxDecoration(
                            color: AppColors.helpPrimary,
                            shape: BoxShape.circle,
                          ),
                          child: const Icon(Icons.volunteer_activism, color: Colors.white, size: 22),
                        ),
                      )
                    else if (showNgoPins)
                      ..._demoNgoPoints.map(
                        (ngo) => Marker(
                          point: ngo.$1,
                          width: 30,
                          height: 30,
                          child: Container(
                            decoration: BoxDecoration(
                              color: AppColors.ngoPrimary.withValues(alpha: 0.9),
                              shape: BoxShape.circle,
                              border: Border.all(color: Colors.white, width: 2),
                            ),
                            child: const Icon(Icons.apartment, color: Colors.white, size: 15),
                          ),
                        ),
                      ),
                  ],
                ),
              ],
            ),
            Positioned(
              left: 10,
              right: 10,
              bottom: 10,
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.94),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Text(
                  helperName != null
                      ? 'Tracking: $helperName -> ${locationText ?? 'Your Location'}'
                      : isUnclear
                          ? '${locationText ?? 'Location'} • Outside 35 km Ludhiana zone (Operator reviewing)'
                          : 'Red pin: ${locationText ?? 'Request'} • Blue: Nearby Verified NGOs',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: AppColors.navy),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
