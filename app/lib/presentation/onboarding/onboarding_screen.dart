import 'dart:async';
import 'dart:ui';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:geolocator/geolocator.dart';
import 'package:go_router/go_router.dart';
import 'package:latlong2/latlong.dart';
import '../../application/auth_provider.dart';
import '../../core/theme/app_theme.dart';
import '../../data/models/models.dart';
import '../../data/repositories/local_tickets_repository.dart';

class OnboardingScreen extends ConsumerStatefulWidget {
  const OnboardingScreen({super.key});

  @override
  ConsumerState<OnboardingScreen> createState() => _OnboardingScreenState();
}

class _OnboardingScreenState extends ConsumerState<OnboardingScreen> with TickerProviderStateMixin {
  final _ticketsRepo = LocalTicketsRepository();
  final _mapController = MapController();
  AnimationController? _zoomCtrl;
  AnimationController? _pulseCtrl;
  Animation<double>? _zoomAnim;
  Timer? _pinsTimer;

  bool _overlaysVisible = true;
  List<SavedGuestTicket> _recentTickets = [];
  List<NgoPublicProfile> _ngos = [];
  List<MapPinItem> _pins = [];
  NgoPublicProfile? _selectedNgo;

  static const _ludhianaCenter = LatLng(30.9010, 75.8573);
  static const _ngoCoords = <String, LatLng>{
    'DEMO_NGO_SEVA_BUSSTAND': LatLng(30.8985, 75.8460),
    'DEMO_NGO_RAHAT_CLOCKTOWER': LatLng(30.9110, 75.8535),
    'DEMO_NGO_MODELTOWN': LatLng(30.8852, 75.8435),
  };

  AnimationController _ensureZoomCtrl() {
    return _zoomCtrl ??= AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 380),
    )..addListener(() {
        if (_zoomAnim != null) {
          _mapController.move(_mapController.camera.center, _zoomAnim!.value);
        }
      });
  }

  AnimationController _ensurePulseCtrl() {
    return _pulseCtrl ??= AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1600),
    )..repeat();
  }

  @override
  void initState() {
    super.initState();
    _ensureZoomCtrl();
    _ensurePulseCtrl();
    _loadInitial();
    _loadPins();
    _pinsTimer = Timer.periodic(const Duration(seconds: 5), (_) => _loadPins());
  }

  @override
  void dispose() {
    _pinsTimer?.cancel();
    _zoomCtrl?.dispose();
    _pulseCtrl?.dispose();
    super.dispose();
  }

  Future<void> _loadPins() async {
    try {
      final resp = await ref.read(dioProvider).get('/v1/public/pins');
      final list = (resp.data['pins'] as List)
          .map((e) => MapPinItem.fromJson(Map<String, dynamic>.from(e as Map)))
          .toList();
      if (mounted) setState(() => _pins = list);
    } catch (_) {}
  }

  void _setOverlaysVisible(bool visible) {
    if (_overlaysVisible == visible) return;
    setState(() => _overlaysVisible = visible);
    final ctrl = _ensureZoomCtrl();
    final startZoom = _mapController.camera.zoom;
    final targetZoom = visible ? 12.8 : 13.6;
    _zoomAnim = Tween<double>(begin: startZoom, end: targetZoom).animate(
      CurvedAnimation(parent: ctrl, curve: Curves.easeOutCubic),
    );
    ctrl.forward(from: 0);
  }

  Future<void> _loadInitial() async {
    final tickets = await _ticketsRepo.list();
    if (mounted) setState(() => _recentTickets = tickets);
    try {
      final resp = await ref.read(dioProvider).get('/v1/public/ngos');
      final list = (resp.data['ngos'] as List)
          .map((e) => NgoPublicProfile.fromJson(Map<String, dynamic>.from(e as Map)))
          .toList();
      if (mounted && list.isNotEmpty) {
        setState(() {
          _ngos = list;
          _selectedNgo ??= list.first;
        });
      }
    } catch (_) {
      // Fallback preview NGOs if offline
      if (mounted && _ngos.isEmpty) {
        setState(() {
          _ngos = const [
            NgoPublicProfile(
              partyId: 'DEMO_NGO_SEVA_BUSSTAND',
              name: 'Demo Seva Trust (fictional)',
              needsServed: ['SHELTER', 'BLANKET', 'FOOD'],
              available: true,
              serviceRadiusKm: 10,
              scoreComponents: {'n': 0, 'insufficient_data': true},
              demo: true,
            ),
            NgoPublicProfile(
              partyId: 'DEMO_NGO_RAHAT_CLOCKTOWER',
              name: 'Demo Rahat Foundation (fictional)',
              needsServed: ['SHELTER', 'BLANKET', 'CLOTHING'],
              available: true,
              serviceRadiusKm: 12,
              scoreComponents: {'n': 0, 'insufficient_data': true},
              demo: true,
            ),
            NgoPublicProfile(
              partyId: 'DEMO_NGO_MODELTOWN',
              name: 'Demo Model Town Care (fictional)',
              needsServed: ['BLANKET', 'FOOD', 'HEATING_FUEL'],
              available: true,
              serviceRadiusKm: 8,
              scoreComponents: {'n': 0, 'insufficient_data': true},
              demo: true,
            ),
          ];
          _selectedNgo ??= _ngos.first;
        });
      }
    }
  }

  LatLng _coordForNgo(NgoPublicProfile ngo, int index) {
    if (_ngoCoords.containsKey(ngo.partyId)) return _ngoCoords[ngo.partyId]!;
    final offset = (index + 1) * 0.008;
    return LatLng(_ludhianaCenter.latitude + offset, _ludhianaCenter.longitude - offset);
  }

  void _openDropPinSheet({LatLng? atPoint}) {
    String pinType = 'FREE_FOOD';
    final titleCtrl = TextEditingController();
    final descCtrl = TextEditingController();
    LatLng target = atPoint ?? _ludhianaCenter;
    bool saving = false;

    const types = [
      ('NEED_HELP', 'Need Help', Icons.sos_rounded, AppColors.needPrimary),
      ('FREE_FOOD', 'Free Food', Icons.restaurant_rounded, Color(0xFFD97706)),
      ('FREE_SHELTER', 'Free Shelter', Icons.night_shelter_rounded, AppColors.info),
      ('ITEM_AVAILABLE', 'Items Available', Icons.volunteer_activism_rounded, AppColors.helpPrimary),
      ('HAZARD', 'Hazard', Icons.warning_amber_rounded, AppColors.danger),
    ];

    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setSheetState) => _GlassSheet(
          child: Padding(
            padding: EdgeInsets.only(bottom: MediaQuery.of(ctx).viewInsets.bottom),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    const Expanded(
                      child: Text(
                        'Pin Live Info on Map',
                        style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800, color: AppColors.navy),
                      ),
                    ),
                    TextButton.icon(
                      onPressed: () async {
                        try {
                          var perm = await Geolocator.checkPermission();
                          if (perm == LocationPermission.denied) perm = await Geolocator.requestPermission();
                          if (perm == LocationPermission.deniedForever) return;
                          final pos = await Geolocator.getCurrentPosition();
                          setSheetState(() => target = LatLng(pos.latitude, pos.longitude));
                        } catch (_) {}
                      },
                      icon: const Icon(Icons.my_location_rounded, size: 16),
                      label: const Text('Use GPS'),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: types.map((t) {
                    final selected = pinType == t.$1;
                    return ChoiceChip(
                      avatar: Icon(t.$3, size: 16, color: selected ? Colors.white : t.$4),
                      label: Text(t.$2),
                      selected: selected,
                      selectedColor: t.$4,
                      labelStyle: TextStyle(
                        color: selected ? Colors.white : AppColors.navy,
                        fontWeight: FontWeight.w700,
                        fontSize: 12,
                      ),
                      onSelected: (_) => setSheetState(() => pinType = t.$1),
                    );
                  }).toList(),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: titleCtrl,
                  decoration: const InputDecoration(
                    labelText: 'Short Title',
                    hintText: 'e.g. Free hot food near Bus Stand / Need 2 blankets',
                  ),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: descCtrl,
                  maxLines: 2,
                  decoration: const InputDecoration(
                    labelText: 'Details (optional)',
                    hintText: 'e.g. Serving till 11 PM, 50 plates left',
                  ),
                ),
                const SizedBox(height: 12),
                Text(
                  'Pin location: ${target.latitude.toStringAsFixed(4)}, ${target.longitude.toStringAsFixed(4)} (long-press map to pick)',
                  style: const TextStyle(fontSize: 11, color: AppColors.muted),
                ),
                const SizedBox(height: 12),
                FilledButton.icon(
                  onPressed: saving
                      ? null
                      : () async {
                          final title = titleCtrl.text.trim();
                          if (title.isEmpty) return;
                          setSheetState(() => saving = true);
                          try {
                            await ref.read(dioProvider).post('/v1/public/pins', data: {
                              'pin_type': pinType,
                              'title': title,
                              'description': descCtrl.text.trim(),
                              'lat': target.latitude,
                              'lon': target.longitude,
                            });
                            await _loadPins();
                            _mapController.move(target, 14.0);
                            if (ctx.mounted) Navigator.of(ctx).pop();
                          } catch (_) {
                            setSheetState(() => saving = false);
                          }
                        },
                  icon: const Icon(Icons.push_pin_rounded),
                  label: Text(saving ? 'Posting Pin...' : 'Drop Live Pin'),
                  style: FilledButton.styleFrom(backgroundColor: AppColors.navy),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  void _openPinDetailSheet(MapPinItem pin) {
    final style = _pinStyle(pin.pinType);
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: Colors.transparent,
      builder: (ctx) => _GlassSheet(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: style.$2.withValues(alpha: 0.14),
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: Icon(style.$1, color: style.$2, size: 22),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        style.$3,
                        style: TextStyle(fontSize: 11, fontWeight: FontWeight.w800, color: style.$2),
                      ),
                      Text(
                        pin.title,
                        style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800, color: AppColors.navy),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            if (pin.description.isNotEmpty) ...[
              const SizedBox(height: 10),
              Text(pin.description, style: const TextStyle(fontSize: 13, color: AppColors.slate)),
            ],
            const SizedBox(height: 16),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: () async {
                      await ref.read(dioProvider).post('/v1/public/pins/${pin.pinId}/resolve', data: {});
                      await _loadPins();
                      if (ctx.mounted) Navigator.of(ctx).pop();
                    },
                    icon: const Icon(Icons.check_circle_outline),
                    label: const Text('Mark Cleared / Helped'),
                  ),
                ),
                if (pin.pinType == 'NEED_HELP') ...[
                  const SizedBox(width: 10),
                  FilledButton(
                    onPressed: () {
                      Navigator.of(ctx).pop();
                      context.go('/need-help');
                    },
                    style: FilledButton.styleFrom(backgroundColor: AppColors.needPrimary),
                    child: const Text('Respond'),
                  ),
                ],
              ],
            ),
          ],
        ),
      ),
    );
  }

  void _openLookupSheet() {
    final idCtrl = TextEditingController();
    final tokCtrl = TextEditingController();
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => _GlassSheet(
        child: Padding(
          padding: EdgeInsets.only(bottom: MediaQuery.of(ctx).viewInsets.bottom),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Text(
                'Track Request by ID',
                style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800, color: AppColors.navy),
              ),
              const SizedBox(height: 12),
              TextField(controller: idCtrl, decoration: const InputDecoration(labelText: 'Ticket ID')),
              const SizedBox(height: 10),
              TextField(controller: tokCtrl, decoration: const InputDecoration(labelText: 'Tracking Token')),
              const SizedBox(height: 14),
              FilledButton.icon(
                onPressed: () {
                  final id = idCtrl.text.trim();
                  final tok = tokCtrl.text.trim();
                  if (id.isEmpty || tok.isEmpty) return;
                  Navigator.of(ctx).pop();
                  context.go('/ticket/$id?token=${Uri.encodeComponent(tok)}');
                },
                icon: const Icon(Icons.my_location_rounded),
                label: const Text('Track Live'),
              ),
            ],
          ),
        ),
      ),
    );
  }

  void _openStaffAuthSheet() {
    final emailCtrl = TextEditingController();
    final passCtrl = TextEditingController();
    String? error;
    bool signingIn = false;

    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setSheetState) {
          final auth = ref.watch(authProvider);
          return _GlassSheet(
            child: Padding(
              padding: EdgeInsets.only(bottom: MediaQuery.of(ctx).viewInsets.bottom),
              child: auth.isAuthenticated
                  ? Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            const Icon(Icons.verified_rounded, color: AppColors.ngoPrimary),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                auth.email ?? 'Signed in',
                                style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 15),
                              ),
                            ),
                            TextButton(
                              onPressed: () async {
                                await ref.read(authProvider.notifier).signOut();
                                if (ctx.mounted) Navigator.of(ctx).pop();
                              },
                              child: const Text('Sign Out'),
                            ),
                          ],
                        ),
                        const SizedBox(height: 12),
                        Wrap(
                          spacing: 10,
                          runSpacing: 10,
                          children: [
                            FilledButton.icon(
                              onPressed: () {
                                Navigator.of(ctx).pop();
                                context.go('/ngo');
                              },
                              icon: const Icon(Icons.apartment_rounded),
                              label: const Text('NGO Dashboard'),
                              style: FilledButton.styleFrom(backgroundColor: AppColors.ngoPrimary),
                            ),
                            if (auth.isOperator)
                              FilledButton.icon(
                                onPressed: () {
                                  Navigator.of(ctx).pop();
                                  context.go('/operator');
                                },
                                icon: const Icon(Icons.support_agent_rounded),
                                label: const Text('Operator Console'),
                                style: FilledButton.styleFrom(backgroundColor: AppColors.navy),
                              ),
                          ],
                        ),
                      ],
                    )
                  : Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        const Text(
                          'NGO & Operator Sign In',
                          style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800, color: AppColors.navy),
                        ),
                        const SizedBox(height: 4),
                        const Text(
                          'For verified partner NGOs and helpline operators',
                          style: TextStyle(fontSize: 12, color: AppColors.muted),
                        ),
                        const SizedBox(height: 12),
                        TextField(
                          controller: emailCtrl,
                          keyboardType: TextInputType.emailAddress,
                          decoration: const InputDecoration(labelText: 'Email'),
                        ),
                        const SizedBox(height: 10),
                        TextField(
                          controller: passCtrl,
                          obscureText: true,
                          decoration: const InputDecoration(labelText: 'Password'),
                        ),
                        if (error != null) ...[
                          const SizedBox(height: 8),
                          Text(error!, style: const TextStyle(color: AppColors.danger, fontSize: 12)),
                        ],
                        const SizedBox(height: 14),
                        FilledButton(
                          onPressed: signingIn
                              ? null
                              : () async {
                                  setSheetState(() {
                                    signingIn = true;
                                    error = null;
                                  });
                                  try {
                                    await ref
                                        .read(authProvider.notifier)
                                        .signIn(emailCtrl.text, passCtrl.text);
                                    if (ctx.mounted) Navigator.of(ctx).pop();
                                  } catch (_) {
                                    setSheetState(() => error = 'Sign-in failed. Check email/password.');
                                  } finally {
                                    if (ctx.mounted) setSheetState(() => signingIn = false);
                                  }
                                },
                          style: FilledButton.styleFrom(backgroundColor: AppColors.navy),
                          child: signingIn
                              ? const SizedBox(
                                  height: 18,
                                  width: 18,
                                  child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                                )
                              : const Text('Sign In'),
                        ),
                      ],
                    ),
            ),
          );
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final auth = ref.watch(authProvider);
    final selected = _selectedNgo;

    final topPad = MediaQuery.paddingOf(context).top;
    final bottomPad = MediaQuery.paddingOf(context).bottom;

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.dark.copyWith(
        statusBarColor: Colors.transparent,
        systemNavigationBarColor: Colors.transparent,
        systemNavigationBarIconBrightness: Brightness.dark,
      ),
      child: Scaffold(
      body: Stack(
        fit: StackFit.expand,
        children: [
          // 1. Full-bleed live vector-style map underneath everything
          FlutterMap(
            mapController: _mapController,
            options: MapOptions(
              initialCenter: _ludhianaCenter,
              initialZoom: 12.8,
              onTap: (_, _) => _setOverlaysVisible(!_overlaysVisible),
              onLongPress: (_, pt) => _openDropPinSheet(atPoint: pt),
            ),
            children: [
              TileLayer(
                urlTemplate: 'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
                userAgentPackageName: 'org.winterhelpline.app',
              ),
              CircleLayer(
                circles: [
                  CircleMarker(
                    point: _ludhianaCenter,
                    radius: 80,
                    color: AppColors.ngoPrimary.withValues(alpha: 0.06),
                    borderColor: AppColors.ngoPrimary.withValues(alpha: 0.2),
                    borderStrokeWidth: 1,
                  ),
                ],
              ),
              MarkerLayer(
                markers: [
                  ...List.generate(_ngos.length, (i) {
                    final ngo = _ngos[i];
                    final pt = _coordForNgo(ngo, i);
                    final isSelected = selected?.partyId == ngo.partyId;
                    return Marker(
                      point: pt,
                      width: isSelected ? 54 : 42,
                      height: isSelected ? 54 : 42,
                      child: GestureDetector(
                        onTap: () {
                          setState(() => _selectedNgo = ngo);
                          _mapController.move(pt, 13.6);
                        },
                        child: AnimatedContainer(
                          duration: const Duration(milliseconds: 220),
                          decoration: BoxDecoration(
                            color: isSelected ? AppColors.needPrimary : AppColors.ngoPrimary,
                            shape: BoxShape.circle,
                            border: Border.all(color: Colors.white, width: isSelected ? 3 : 2),
                          ),
                          child: Icon(
                            Icons.apartment_rounded,
                            color: Colors.white,
                            size: isSelected ? 24 : 18,
                          ),
                        ),
                      ),
                    );
                  }),
                  ..._pins.map((pin) {
                    return Marker(
                      point: LatLng(pin.lat, pin.lon),
                      width: 60,
                      height: 60,
                      child: GestureDetector(
                        onTap: () => _openPinDetailSheet(pin),
                        child: _AnimatedPinAvatar(
                          pinType: pin.pinType,
                          pulse: _ensurePulseCtrl(),
                        ),
                      ),
                    );
                  }),
                ],
              ),
            ],
          ),

          // Radial map vignette: subtle fade at center, stronger fade toward edges
          Positioned.fill(
            child: IgnorePointer(
              child: AnimatedOpacity(
                duration: const Duration(milliseconds: 300),
                curve: Curves.easeOutCubic,
                opacity: _overlaysVisible ? 1 : 0,
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: RadialGradient(
                      center: Alignment.center,
                      radius: 0.90,
                      colors: [
                        Colors.white.withValues(alpha: 0.28),
                        Colors.white.withValues(alpha: 0.68),
                        Colors.white.withValues(alpha: 0.97),
                      ],
                      stops: const [0.0, 0.50, 1.0],
                    ),
                  ),
                ),
              ),
            ),
          ),

          // 2. Top soft fade gradient (overlays) + persistent light-theme bezel fade
          Positioned(
            top: 0,
            left: 0,
            right: 0,
            height: topPad + 56,
            child: IgnorePointer(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [
                      Colors.white.withValues(alpha: 0.96),
                      Colors.white.withValues(alpha: 0.65),
                      Colors.white.withValues(alpha: 0.0),
                    ],
                  ),
                ),
              ),
            ),
          ),
          Positioned(
            top: 0,
            left: 0,
            right: 0,
            height: 170,
            child: IgnorePointer(
              child: AnimatedOpacity(
                duration: const Duration(milliseconds: 260),
                opacity: _overlaysVisible ? 1 : 0,
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: [
                        Colors.white.withValues(alpha: 0.96),
                        Colors.white.withValues(alpha: 0.60),
                        Colors.white.withValues(alpha: 0.0),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),

          // 3. Bottom soft fade gradient (overlays) + persistent light-theme bezel fade
          Positioned(
            bottom: 0,
            left: 0,
            right: 0,
            height: bottomPad + 52,
            child: IgnorePointer(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.bottomCenter,
                    end: Alignment.topCenter,
                    colors: [
                      Colors.white.withValues(alpha: 0.96),
                      Colors.white.withValues(alpha: 0.65),
                      Colors.white.withValues(alpha: 0.0),
                    ],
                  ),
                ),
              ),
            ),
          ),
          Positioned(
            bottom: 0,
            left: 0,
            right: 0,
            height: 230,
            child: IgnorePointer(
              child: AnimatedOpacity(
                duration: const Duration(milliseconds: 260),
                opacity: _overlaysVisible ? 1 : 0,
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.bottomCenter,
                      end: Alignment.topCenter,
                      colors: [
                        Colors.white.withValues(alpha: 0.96),
                        Colors.white.withValues(alpha: 0.65),
                        Colors.transparent,
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),

          // 4. Floating Top Header + Hero NGO Pill (animates off when map is tapped)
          SafeArea(
            child: Align(
              alignment: Alignment.topCenter,
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 640),
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(16, 10, 16, 0),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      AnimatedSlide(
                        duration: const Duration(milliseconds: 260),
                        curve: Curves.easeOutCubic,
                        offset: _overlaysVisible ? Offset.zero : const Offset(0, -1.6),
                        child: AnimatedOpacity(
                          duration: const Duration(milliseconds: 220),
                          opacity: _overlaysVisible ? 1 : 0,
                          child: Row(
                            children: [
                              _GlassPill(
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Container(
                                      padding: const EdgeInsets.all(5),
                                      decoration: BoxDecoration(
                                        color: AppColors.needSoft,
                                        borderRadius: BorderRadius.circular(8),
                                      ),
                                      child: const Icon(
                                        Icons.night_shelter_rounded,
                                        color: AppColors.needPrimary,
                                        size: 16,
                                      ),
                                    ),
                                    const SizedBox(width: 8),
                                    const Text(
                                      'Winter Helpline',
                                      style: TextStyle(
                                        fontWeight: FontWeight.w800,
                                        fontSize: 15,
                                        color: AppColors.navy,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              const Spacer(),
                              if (_ngos.isNotEmpty)
                                _GlassPill(
                                  onTap: () => _setOverlaysVisible(false),
                                  child: Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Container(
                                        width: 7,
                                        height: 7,
                                        decoration: const BoxDecoration(
                                          color: AppColors.success,
                                          shape: BoxShape.circle,
                                        ),
                                      ),
                                      const SizedBox(width: 6),
                                      Text(
                                        '${_ngos.length} NGOs',
                                        style: const TextStyle(
                                          fontSize: 12,
                                          fontWeight: FontWeight.w700,
                                          color: AppColors.navy,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              const SizedBox(width: 8),
                              _GlassPill(
                                onTap: _openStaffAuthSheet,
                                child: Icon(
                                  auth.isAuthenticated ? Icons.verified_user_rounded : Icons.person_outline_rounded,
                                  size: 18,
                                  color: auth.isAuthenticated ? AppColors.ngoPrimary : AppColors.navy,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),

                      // Top NGO Pill — clean single-line name + Hero avatar (no description)
                      if (selected != null) ...[
                        const SizedBox(height: 10),
                        _GlassPill(
                          onTap: () => context.push('/ngos/${selected.partyId}', extra: selected),
                          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                          child: Row(
                            children: [
                              Hero(
                                tag: 'ngo_avatar_${selected.partyId}',
                                child: Container(
                                  padding: const EdgeInsets.all(7),
                                  decoration: BoxDecoration(
                                    color: AppColors.ngoSoft,
                                    borderRadius: BorderRadius.circular(10),
                                  ),
                                  child: const Icon(
                                    Icons.apartment_rounded,
                                    color: AppColors.ngoPrimary,
                                    size: 18,
                                  ),
                                ),
                              ),
                              const SizedBox(width: 10),
                              Expanded(
                                child: Text(
                                  selected.name,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    fontWeight: FontWeight.w800,
                                    fontSize: 13,
                                    color: AppColors.navy,
                                  ),
                                ),
                              ),
                              const Icon(Icons.chevron_right_rounded, color: AppColors.muted, size: 20),
                            ],
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
            ),
          ),

          // 5. Floating "Show Menu" pill when overlays are hidden
          if (!_overlaysVisible)
            SafeArea(
              child: Align(
                alignment: Alignment.bottomCenter,
                child: Padding(
                  padding: const EdgeInsets.only(bottom: 20),
                  child: _GlassPill(
                    onTap: () => _setOverlaysVisible(true),
                    padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 10),
                    child: const Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(Icons.layers_rounded, size: 18, color: AppColors.navy),
                        SizedBox(width: 8),
                        Text(
                          'Show Controls',
                          style: TextStyle(fontWeight: FontWeight.w700, fontSize: 13, color: AppColors.navy),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),

          // 6. Floating Bottom Chat-Box Composer (animates off when map is tapped)
          SafeArea(
            child: Align(
              alignment: Alignment.bottomCenter,
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 640),
                child: AnimatedSlide(
                  duration: const Duration(milliseconds: 280),
                  curve: Curves.easeOutCubic,
                  offset: _overlaysVisible ? Offset.zero : const Offset(0, 1.4),
                  child: AnimatedOpacity(
                    duration: const Duration(milliseconds: 220),
                    opacity: _overlaysVisible ? 1 : 0,
                    child: IgnorePointer(
                      ignoring: !_overlaysVisible,
                      child: Padding(
                        padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            // Active Request Floating Pill (if saved on device)
                            if (_recentTickets.isNotEmpty) ...[
                              _GlassPill(
                                onTap: () {
                                  final t = _recentTickets.first;
                                  context.go('/ticket/${t.ticketId}?token=${Uri.encodeComponent(t.token)}');
                                },
                                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                                child: Row(
                                  children: [
                                    Container(
                                      width: 8,
                                      height: 8,
                                      decoration: const BoxDecoration(
                                        color: AppColors.needPrimary,
                                        shape: BoxShape.circle,
                                      ),
                                    ),
                                    const SizedBox(width: 10),
                                    Expanded(
                                      child: Text(
                                        'Active: ${_recentTickets.first.label}',
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: const TextStyle(
                                          fontWeight: FontWeight.w700,
                                          fontSize: 13,
                                          color: AppColors.navy,
                                        ),
                                      ),
                                    ),
                                    const Text(
                                      'Track Live →',
                                      style: TextStyle(
                                        fontWeight: FontWeight.w800,
                                        fontSize: 12,
                                        color: AppColors.needPrimary,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              const SizedBox(height: 10),
                            ],

                            // Frosted Chat-Box Action Composer
                            ClipRRect(
                              borderRadius: BorderRadius.circular(26),
                              child: BackdropFilter(
                                filter: ImageFilter.blur(sigmaX: 16, sigmaY: 16),
                                child: Container(
                                  padding: const EdgeInsets.all(12),
                                  decoration: BoxDecoration(
                                    color: Colors.white.withValues(alpha: 0.88),
                                    borderRadius: BorderRadius.circular(26),
                                    border: Border.all(
                                      color: Colors.white.withValues(alpha: 0.95),
                                      width: 1.2,
                                    ),
                                  ),
                                  child: Column(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Row(
                                        children: [
                                          Expanded(
                                            child: FilledButton.icon(
                                              onPressed: () => context.go('/need-help'),
                                              icon: const Icon(Icons.sos_rounded, size: 18),
                                              label: const Text('I Need Help'),
                                              style: FilledButton.styleFrom(
                                                backgroundColor: AppColors.needPrimary,
                                                padding: const EdgeInsets.symmetric(vertical: 15),
                                                shape: RoundedRectangleBorder(
                                                  borderRadius: BorderRadius.circular(18),
                                                ),
                                              ),
                                            ),
                                          ),
                                          const SizedBox(width: 10),
                                          Expanded(
                                            child: FilledButton.icon(
                                              onPressed: () => context.go('/offer-help'),
                                              icon: const Icon(Icons.volunteer_activism_rounded, size: 18),
                                              label: const Text('I Want to Help'),
                                              style: FilledButton.styleFrom(
                                                backgroundColor: AppColors.helpPrimary,
                                                padding: const EdgeInsets.symmetric(vertical: 15),
                                                shape: RoundedRectangleBorder(
                                                  borderRadius: BorderRadius.circular(18),
                                                ),
                                              ),
                                            ),
                                          ),
                                        ],
                                      ),
                                      const SizedBox(height: 10),
                                      SingleChildScrollView(
                                        scrollDirection: Axis.horizontal,
                                        child: Row(
                                          children: [
                                            _MiniChip(
                                              icon: Icons.add_location_alt_rounded,
                                              label: 'Pin on Map',
                                              onTap: () => _openDropPinSheet(atPoint: _mapController.camera.center),
                                            ),
                                            const SizedBox(width: 8),
                                            _MiniChip(
                                              icon: Icons.my_location_rounded,
                                              label: 'Track ID',
                                              onTap: _openLookupSheet,
                                            ),
                                            const SizedBox(width: 8),
                                            _MiniChip(
                                              icon: Icons.campaign_rounded,
                                              label: 'Campaigns',
                                              onTap: () => context.go('/campaigns'),
                                            ),
                                            const SizedBox(width: 8),
                                            _MiniChip(
                                              icon: Icons.verified_user_rounded,
                                              label: 'NGOs',
                                              onTap: () => context.go('/ngos'),
                                            ),
                                            const SizedBox(width: 8),
                                            _MiniChip(
                                              icon: auth.isAuthenticated
                                                  ? Icons.dashboard_rounded
                                                  : Icons.lock_open_rounded,
                                              label: auth.isAuthenticated ? 'Dashboard' : 'Staff Sign In',
                                              onTap: _openStaffAuthSheet,
                                            ),
                                          ],
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    ),
    );
  }
}

class _GlassPill extends StatelessWidget {
  final Widget child;
  final VoidCallback? onTap;
  final EdgeInsetsGeometry padding;

  const _GlassPill({
    required this.child,
    this.onTap,
    this.padding = const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
  });

  @override
  Widget build(BuildContext context) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(999),
      child: BackdropFilter(
        filter: ImageFilter.blur(sigmaX: 14, sigmaY: 14),
        child: Material(
          color: Colors.white.withValues(alpha: 0.86),
          borderRadius: BorderRadius.circular(999),
          child: InkWell(
            onTap: onTap,
            borderRadius: BorderRadius.circular(999),
            child: Container(
              padding: padding,
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(999),
                border: Border.all(
                  color: Colors.white.withValues(alpha: 0.95),
                  width: 1.2,
                ),
              ),
              child: child,
            ),
          ),
        ),
      ),
    );
  }
}

class _MiniChip extends StatelessWidget {
  final IconData icon;
  final String label;
  final VoidCallback onTap;

  const _MiniChip({required this.icon, required this.label, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return Material(
      color: AppColors.bg,
      borderRadius: BorderRadius.circular(999),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(999),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, size: 15, color: AppColors.slate),
              const SizedBox(width: 6),
              Text(
                label,
                style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: AppColors.navy),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _GlassSheet extends StatelessWidget {
  final Widget child;
  const _GlassSheet({required this.child});

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.all(12),
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(24),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.14),
            blurRadius: 24,
            offset: const Offset(0, 8),
          ),
        ],
      ),
      child: child,
    );
  }
}

(IconData, Color, String, bool) _pinStyle(String pinType) {
  switch (pinType) {
    case 'NEED_HELP':
      return (Icons.sos_rounded, AppColors.needPrimary, 'NEED HELP HERE', true);
    case 'FREE_FOOD':
      return (Icons.restaurant_rounded, const Color(0xFFD97706), 'FREE FOOD SERVING', false);
    case 'FREE_SHELTER':
      return (Icons.night_shelter_rounded, AppColors.info, 'FREE SHELTER', false);
    case 'ITEM_AVAILABLE':
      return (Icons.volunteer_activism_rounded, AppColors.helpPrimary, 'ITEMS AVAILABLE', false);
    case 'HAZARD':
      return (Icons.warning_amber_rounded, AppColors.danger, 'HAZARD ALERT', true);
    default:
      return (Icons.place_rounded, AppColors.navy, pinType, false);
  }
}

class _AnimatedPinAvatar extends StatelessWidget {
  final String pinType;
  final Animation<double> pulse;

  const _AnimatedPinAvatar({required this.pinType, required this.pulse});

  @override
  Widget build(BuildContext context) {
    final style = _pinStyle(pinType);
    final color = style.$2;
    final shouldPulse = style.$4;

    return AnimatedBuilder(
      animation: pulse,
      builder: (context, _) {
        final t = pulse.value;
        return Stack(
          alignment: Alignment.center,
          children: [
            if (shouldPulse)
              Container(
                width: 32 + 26 * t,
                height: 32 + 26 * t,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: color.withValues(alpha: (1 - t) * 0.35),
                ),
              ),
            Container(
              width: 38,
              height: 38,
              decoration: BoxDecoration(
                color: color,
                shape: BoxShape.circle,
                border: Border.all(color: Colors.white, width: 2.5),
              ),
              child: Icon(style.$1, color: Colors.white, size: 19),
            ),
          ],
        );
      },
    );
  }
}
