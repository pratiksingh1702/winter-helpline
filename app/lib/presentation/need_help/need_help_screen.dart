import 'dart:async';
import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:geolocator/geolocator.dart';
import 'package:go_router/go_router.dart';
import 'package:path_provider/path_provider.dart';
import 'package:record/record.dart';
import '../../application/auth_provider.dart';
import '../../core/theme/app_theme.dart';
import '../../data/models/models.dart';
import '../../data/repositories/local_tickets_repository.dart';
import '../common_widgets/widgets.dart';
import 'file_bytes_stub.dart' if (dart.library.io) 'file_bytes_io.dart';

class NeedHelpScreen extends ConsumerStatefulWidget {
  const NeedHelpScreen({super.key});

  @override
  ConsumerState<NeedHelpScreen> createState() => _NeedHelpScreenState();
}

class _NeedHelpScreenState extends ConsumerState<NeedHelpScreen> {
  final _textCtrl = TextEditingController();
  final _locCtrl = TextEditingController();
  final _phoneCtrl = TextEditingController();
  final _recorder = AudioRecorder();
  final _ticketsRepo = LocalTicketsRepository();

  final Set<String> _keywords = {};
  double? _lat;
  double? _lon;
  bool _recording = false;
  String? _recordedPath;
  bool _submitting = false;
  String? _error;

  static const _quickTags = [
    'Blanket',
    'Shelter',
    'Food',
    'Medical',
    'Bus Stand',
    'Railway Station',
  ];

  @override
  void dispose() {
    _textCtrl.dispose();
    _locCtrl.dispose();
    _phoneCtrl.dispose();
    _recorder.dispose();
    super.dispose();
  }

  Future<void> _getGps() async {
    try {
      var perm = await Geolocator.checkPermission();
      if (perm == LocationPermission.denied) {
        perm = await Geolocator.requestPermission();
      }
      if (perm == LocationPermission.deniedForever) return;
      final pos = await Geolocator.getCurrentPosition();
      if (mounted) {
        setState(() {
          _lat = pos.latitude;
          _lon = pos.longitude;
          _error = null;
        });
      }
    } catch (_) {
      if (mounted) setState(() => _error = 'Could not get GPS; please type your location.');
    }
  }

  Future<void> _toggleRecord() async {
    if (kIsWeb) {
      setState(() => _error = 'Voice upload works on Android; please type or pick keywords on web.');
      return;
    }
    if (_recording) {
      final path = await _recorder.stop();
      setState(() {
        _recording = false;
        _recordedPath = path;
      });
    } else {
      if (await _recorder.hasPermission()) {
        final dir = await getTemporaryDirectory();
        final path = '${dir.path}/wh_need_${DateTime.now().millisecondsSinceEpoch}.m4a';
        await _recorder.start(const RecordConfig(encoder: AudioEncoder.aacLc), path: path);
        setState(() {
          _recording = true;
          _recordedPath = null;
          _error = null;
        });
      }
    }
  }

  Future<void> _submit() async {
    setState(() {
      _submitting = true;
      _error = null;
    });
    try {
      final dio = ref.read(dioProvider);
      final resp = await dio.post('/v1/public/tickets', data: {
        'intent_hint': 'NEED',
        if (_textCtrl.text.trim().isNotEmpty) 'text': _textCtrl.text.trim(),
        if (_keywords.isNotEmpty) 'keywords': _keywords.toList(),
        if (_locCtrl.text.trim().isNotEmpty) 'location_text': _locCtrl.text.trim(),
        if (_lat != null && _lon != null) 'lat': _lat,
        if (_lat != null && _lon != null) 'lon': _lon,
        if (_phoneCtrl.text.trim().isNotEmpty) 'phone': _phoneCtrl.text.trim(),
      });
      final data = Map<String, dynamic>.from(resp.data as Map);
      final ticketId = data['ticket_id'] as String;
      final token = data['tracking_token'] as String;

      const storage = FlutterSecureStorage();
      await storage.write(key: 'wh_token_$ticketId', value: token);

      final label = _keywords.isNotEmpty
          ? _keywords.join(', ')
          : (_textCtrl.text.trim().isNotEmpty
              ? _textCtrl.text.trim()
              : (_recordedPath != null ? 'Voice Help Request' : 'Winter Help Request'));

      await _ticketsRepo.save(SavedGuestTicket(
        ticketId: ticketId,
        token: token,
        label: label,
        locationText: _locCtrl.text.trim().isNotEmpty ? _locCtrl.text.trim() : null,
        lat: _lat,
        lon: _lon,
        createdAt: DateTime.now().toIso8601String(),
      ));

      if (_recordedPath != null && !kIsWeb) {
        final pre = await dio.post('/v1/public/tickets/$ticketId/audio-url', data: {
          'tracking_token': token,
          'content_type': 'audio/m4a',
        });
        final uploadUrl = pre.data['upload_url'] as String;
        final bytes = await readFileBytes(_recordedPath!);
        await Dio().put(
          uploadUrl,
          data: bytes,
          options: Options(
            headers: {
              'Content-Type': 'audio/m4a',
              Headers.contentLengthHeader: bytes.length,
            },
          ),
        );
      }

      if (mounted) {
        context.go('/ticket/$ticketId?token=${Uri.encodeComponent(token)}');
      }
    } catch (e) {
      setState(() => _error = 'Failed to submit request: $e');
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Request Winter Help'),
        leading: IconButton(icon: const Icon(Icons.arrow_back), onPressed: () => context.go('/')),
      ),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 600),
          child: ListView(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 32),
            children: [
              // Reassurance header
              Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: AppColors.needSoft,
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: AppColors.needPrimary.withValues(alpha: 0.25)),
                ),
                child: const Row(
                  children: [
                    Icon(Icons.sos_rounded, color: AppColors.needPrimary, size: 28),
                    SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'No login needed • Free & private',
                            style: TextStyle(fontWeight: FontWeight.w700, color: AppColors.navy),
                          ),
                          SizedBox(height: 2),
                          Text(
                            'Speak, tap keywords, or type below. We notify nearby NGOs right away.',
                            style: TextStyle(fontSize: 12, color: AppColors.slate),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 14),

              // Voice recording card
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'Option 1: Speak Your Request',
                        style: TextStyle(fontWeight: FontWeight.w700, fontSize: 14),
                      ),
                      const SizedBox(height: 8),
                      SizedBox(
                        width: double.infinity,
                        child: FilledButton.tonalIcon(
                          onPressed: _toggleRecord,
                          icon: Icon(
                            _recording ? Icons.stop_circle_rounded : Icons.mic_rounded,
                            color: _recording ? AppColors.danger : AppColors.needPrimary,
                          ),
                          label: Text(
                            _recording
                                ? 'Tap to Stop Recording'
                                : (_recordedPath != null
                                    ? 'Voice Recorded ✓ (Tap to Re-record)'
                                    : 'Record Voice Message (Hindi / English)'),
                          ),
                          style: FilledButton.styleFrom(
                            backgroundColor: _recording ? AppColors.dangerSoft : AppColors.needSoft,
                            foregroundColor: _recording ? AppColors.danger : AppColors.needPrimary,
                            padding: const EdgeInsets.symmetric(vertical: 14),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 12),

              // Keywords + Details card
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'Option 2: Tap What You Need',
                        style: TextStyle(fontWeight: FontWeight.w700, fontSize: 14),
                      ),
                      const SizedBox(height: 10),
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: _quickTags.map((tag) {
                          final selected = _keywords.contains(tag);
                          return FilterChip(
                            label: Text(tag),
                            selected: selected,
                            selectedColor: AppColors.needSoft,
                            checkmarkColor: AppColors.needPrimary,
                            onSelected: (v) => setState(() => v ? _keywords.add(tag) : _keywords.remove(tag)),
                          );
                        }).toList(),
                      ),
                      const SizedBox(height: 14),
                      TextField(
                        controller: _textCtrl,
                        maxLines: 3,
                        decoration: const InputDecoration(
                          labelText: 'Describe what you need (Hindi, English, or Hinglish)',
                          hintText: 'e.g. 2 blankets near Ludhiana Bus Stand',
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 12),

              // Location & Optional Phone card
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'Where are you?',
                        style: TextStyle(fontWeight: FontWeight.w700, fontSize: 14),
                      ),
                      const SizedBox(height: 10),
                      Row(
                        children: [
                          Expanded(
                            child: TextField(
                              controller: _locCtrl,
                              decoration: const InputDecoration(
                                labelText: 'Location / Landmark',
                                hintText: 'e.g. Clock Tower, Bus Stand',
                              ),
                            ),
                          ),
                          const SizedBox(width: 8),
                          IconButton.filledTonal(
                            onPressed: _getGps,
                            icon: const Icon(Icons.my_location_rounded),
                            tooltip: 'Use GPS',
                          ),
                        ],
                      ),
                      if (_lat != null) ...[
                        const SizedBox(height: 8),
                        Row(
                          children: [
                            const Icon(Icons.check_circle, size: 16, color: AppColors.success),
                            const SizedBox(width: 6),
                            Text(
                              'GPS attached: ${_lat!.toStringAsFixed(4)}, ${_lon!.toStringAsFixed(4)}',
                              style: const TextStyle(fontSize: 12, color: AppColors.success),
                            ),
                          ],
                        ),
                      ],
                      const SizedBox(height: 12),
                      TextField(
                        controller: _phoneCtrl,
                        keyboardType: TextInputType.phone,
                        decoration: const InputDecoration(
                          labelText: 'Phone number (optional)',
                          hintText: 'Shared only with the NGO that claims your request',
                        ),
                      ),
                    ],
                  ),
                ),
              ),

              if (_error != null) ...[
                const SizedBox(height: 12),
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: AppColors.dangerSoft,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Text(_error!, style: const TextStyle(color: AppColors.danger, fontSize: 13)),
                ),
              ],
              const SizedBox(height: 18),
              FilledButton.icon(
                onPressed: _submitting ? null : _submit,
                icon: _submitting
                    ? const SizedBox(
                        height: 18,
                        width: 18,
                        child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                      )
                    : const Icon(Icons.send_rounded),
                label: Text(_submitting ? 'Sending Request...' : 'Submit Help Request'),
                style: FilledButton.styleFrom(
                  backgroundColor: AppColors.needPrimary,
                  padding: const EdgeInsets.symmetric(vertical: 16),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class TicketStatusScreen extends ConsumerStatefulWidget {
  final String ticketId;
  final String token;
  const TicketStatusScreen({super.key, required this.ticketId, required this.token});

  @override
  ConsumerState<TicketStatusScreen> createState() => _TicketStatusScreenState();
}

class _TicketStatusScreenState extends ConsumerState<TicketStatusScreen> {
  GuestTicketStatus? _status;
  SavedGuestTicket? _saved;
  Timer? _pollTimer;
  Timer? _uiTicker;
  int _secondsToNextPoll = 8;
  String? _error;

  @override
  void initState() {
    super.initState();
    _loadSaved();
    _poll();
    _pollTimer = Timer.periodic(const Duration(seconds: 8), (_) => _poll());
    _uiTicker = Timer.periodic(const Duration(seconds: 1), (_) {
      if (!mounted) return;
      setState(() {
        _secondsToNextPoll = _secondsToNextPoll <= 1 ? 8 : _secondsToNextPoll - 1;
      });
    });
  }

  @override
  void dispose() {
    _pollTimer?.cancel();
    _uiTicker?.cancel();
    super.dispose();
  }

  Future<void> _loadSaved() async {
    final saved = await LocalTicketsRepository().find(widget.ticketId);
    if (mounted && saved != null) setState(() => _saved = saved);
  }

  Future<void> _poll() async {
    try {
      final resp = await ref.read(dioProvider).get(
        '/v1/public/tickets/${widget.ticketId}',
        queryParameters: {'token': widget.token},
      );
      if (mounted) {
        setState(() {
          _status = GuestTicketStatus.fromJson(Map<String, dynamic>.from(resp.data as Map));
          _secondsToNextPoll = 8;
          _error = null;
        });
      }
    } catch (e) {
      if (mounted) setState(() => _error = 'Unable to load status.');
    }
  }

  String _elapsedLabel(GuestTicketStatus s) {
    final raw = s.createdAt ?? _saved?.createdAt;
    if (raw == null || raw.isEmpty) return '00:00';
    final created = DateTime.tryParse(raw);
    if (created == null) return '00:00';
    final diff = DateTime.now().toUtc().difference(created.toUtc());
    final secs = diff.inSeconds < 0 ? 0 : diff.inSeconds;
    final mins = (secs ~/ 60).toString().padLeft(2, '0');
    final rem = (secs % 60).toString().padLeft(2, '0');
    return '$mins:$rem';
  }

  (String, String) _nextStepCopy(GuestTicketStatus s) {
    switch (s.status) {
      case 'EXTRACTING':
        return (
          'Reading your request',
          'We are identifying what aid you need and verifying your area (5–15 seconds).'
        );
      case 'MATCHING':
        return (
          'Contacting nearby NGOs within 35 km',
          'Our 10-minute dispatch wave is active. As soon as an NGO claims this request, their name will appear here.'
        );
      case 'UNCLEAR':
        return (
          'Under human operator review',
          'Your location appears outside our 35 km Ludhiana zone or needs a quick check. An operator will review and coordinate.'
        );
      case 'CLAIMED':
        return (
          'Help assigned: ${s.helperName ?? 'Verified NGO'}',
          'The NGO has accepted your request and is arranging delivery or pickup.'
        );
      case 'ARRANGED':
        return (
          'Help is on the way',
          '${s.helperName ?? 'Your NGO'} has marked assistance as arranged. Tap "Yes, I was helped" once you receive it.'
        );
      case 'ESCALATED':
        return (
          'Escalated to helpline operator',
          'No NGO claimed within 10 minutes. Our operator has a callback task; if this is an emergency, call 112.'
        );
      case 'RESOLVED':
        return (
          'Request completed',
          'Thank you for confirming. Your personal details will be automatically purged for privacy.'
        );
      default:
        return (
          'Status: ${s.status}',
          'Live updates continue automatically every 8 seconds.'
        );
    }
  }

  Future<void> _confirm(bool helped) async {
    await ref.read(dioProvider).post(
      '/v1/public/tickets/${widget.ticketId}/confirm',
      data: {'tracking_token': widget.token, 'helped': helped},
    );
    await _poll();
  }

  Future<void> _cancel() async {
    await ref.read(dioProvider).post(
      '/v1/public/tickets/${widget.ticketId}/cancel',
      data: {'tracking_token': widget.token},
    );
    await _poll();
  }

  @override
  Widget build(BuildContext context) {
    final s = _status;
    return Scaffold(
      appBar: AppBar(
        title: const Text('Live Request Tracking'),
        leading: IconButton(icon: const Icon(Icons.home_rounded), onPressed: () => context.go('/')),
        actions: [
          IconButton(
            onPressed: _poll,
            icon: const Icon(Icons.refresh_rounded),
            tooltip: 'Refresh status',
          ),
        ],
      ),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 600),
          child: s == null
              ? Center(
                  child: _error != null
                      ? Text(_error!, style: const TextStyle(color: AppColors.danger))
                      : const CircularProgressIndicator(),
                )
              : RefreshIndicator(
                  onRefresh: _poll,
                  child: ListView(
                    padding: const EdgeInsets.fromLTRB(16, 12, 16, 32),
                    children: [
                      if (s.show112Notice) const Emergency112Banner(),

                      // Live Map Tracking (respects requested location & UNCLEAR state)
                      HelpTrackingMap(
                        requestLat: _saved?.lat,
                        requestLon: _saved?.lon,
                        locationText: _saved?.locationText,
                        status: s.status,
                        helperName: s.helperName,
                        height: 230,
                      ),
                      const SizedBox(height: 14),

                      // Live SLA & Activity Bar
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                        decoration: BoxDecoration(
                          color: Colors.white,
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(color: AppColors.border),
                        ),
                        child: Row(
                          children: [
                            Container(
                              width: 8,
                              height: 8,
                              decoration: BoxDecoration(
                                color: {'RESOLVED', 'CANCELLED', 'CLOSED_NO_MATCH'}.contains(s.status)
                                    ? AppColors.muted
                                    : AppColors.success,
                                shape: BoxShape.circle,
                              ),
                            ),
                            const SizedBox(width: 8),
                            Text(
                              'Elapsed ${_elapsedLabel(s)} / 10:00',
                              style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 12, color: AppColors.navy),
                            ),
                            const Spacer(),
                            Text(
                              'Next check ${_secondsToNextPoll}s',
                              style: const TextStyle(fontSize: 12, color: AppColors.muted),
                            ),
                            const SizedBox(width: 8),
                            InkWell(
                              onTap: _poll,
                              child: const Text(
                                'Check Now',
                                style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: AppColors.ngoPrimary),
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 12),

                      // Status & Timeline Card
                      AnimatedSwitcher(
                        duration: const Duration(milliseconds: 280),
                        child: Card(
                          key: ValueKey('${s.status}_${s.helperName ?? ''}'),
                          child: Padding(
                            padding: const EdgeInsets.all(16),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  children: [
                                    StatusChip(status: s.status),
                                    const SizedBox(width: 8),
                                    if (s.demo) const DemoBadge(),
                                  ],
                                ),
                                const SizedBox(height: 12),
                                Text(
                                  _nextStepCopy(s).$1,
                                  style: Theme.of(context).textTheme.titleMedium?.copyWith(
                                        fontWeight: FontWeight.w800,
                                        color: AppColors.navy,
                                      ),
                                ),
                                const SizedBox(height: 4),
                                Text(
                                  _nextStepCopy(s).$2,
                                  style: const TextStyle(fontSize: 13, color: AppColors.slate, height: 1.4),
                                ),
                                if (s.message.isNotEmpty) ...[
                                  const SizedBox(height: 10),
                                  Container(
                                    width: double.infinity,
                                    padding: const EdgeInsets.all(10),
                                    decoration: BoxDecoration(
                                      color: AppColors.bg,
                                      borderRadius: BorderRadius.circular(10),
                                    ),
                                    child: Text(
                                      s.message,
                                      style: const TextStyle(fontSize: 12, color: AppColors.slate),
                                    ),
                                  ),
                                ],
                                const SizedBox(height: 16),
                                RequestTimelineStepper(
                                  status: s.status,
                                  helperName: s.helperName,
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),

                      if (s.helperName != null || (s.helperPhone != null && s.helperPhone!.isNotEmpty)) ...[
                        const SizedBox(height: 12),
                        Card(
                          color: AppColors.successSoft,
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
                                        color: Colors.white,
                                        borderRadius: BorderRadius.circular(12),
                                      ),
                                      child: const Icon(Icons.verified_rounded, color: AppColors.success),
                                    ),
                                    const SizedBox(width: 12),
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment: CrossAxisAlignment.start,
                                        children: [
                                          const Text(
                                            'Help is Assigned',
                                            style: TextStyle(fontSize: 12, color: AppColors.slate, fontWeight: FontWeight.w600),
                                          ),
                                          if (s.helperName != null)
                                            Text(
                                              s.helperName!,
                                              style: const TextStyle(
                                                fontWeight: FontWeight.w800,
                                                fontSize: 16,
                                                color: AppColors.navy,
                                              ),
                                            ),
                                        ],
                                      ),
                                    ),
                                  ],
                                ),
                                if (s.helperPhone != null && s.helperPhone!.isNotEmpty) ...[
                                  const SizedBox(height: 12),
                                  Container(
                                    width: double.infinity,
                                    padding: const EdgeInsets.all(12),
                                    decoration: BoxDecoration(
                                      color: Colors.white,
                                      borderRadius: BorderRadius.circular(12),
                                      border: Border.all(color: AppColors.success.withValues(alpha: 0.3)),
                                    ),
                                    child: Column(
                                      crossAxisAlignment: CrossAxisAlignment.start,
                                      children: [
                                        Row(
                                          children: [
                                            const Icon(Icons.phone_in_talk_rounded, size: 18, color: AppColors.success),
                                            const SizedBox(width: 8),
                                            Text(
                                              s.helperPhone!,
                                              style: const TextStyle(
                                                fontWeight: FontWeight.w800,
                                                fontSize: 16,
                                                color: AppColors.navy,
                                              ),
                                            ),
                                          ],
                                        ),
                                        const SizedBox(height: 4),
                                        const Text(
                                          'This mobile number is assigned as help for you and will be reaching soon to you.',
                                          style: TextStyle(fontSize: 12, color: AppColors.slate, fontWeight: FontWeight.w600),
                                        ),
                                      ],
                                    ),
                                  ),
                                ],
                              ],
                            ),
                          ),
                        ),
                      ],

                      if (s.status == 'CLAIMED' || s.status == 'ARRANGED' || s.status == 'RESOLVED') ...[
                        const SizedBox(height: 12),
                        Card(
                          child: Padding(
                            padding: const EdgeInsets.all(16),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                const Text(
                                  'Did you receive help?',
                                  style: TextStyle(fontWeight: FontWeight.w700, fontSize: 15),
                                ),
                                const SizedBox(height: 4),
                                const Text(
                                  'Confirming helps us verify NGO response and close your request safely.',
                                  style: TextStyle(fontSize: 12, color: AppColors.muted),
                                ),
                                const SizedBox(height: 12),
                                Row(
                                  children: [
                                    Expanded(
                                      child: FilledButton.icon(
                                        onPressed: () => _confirm(true),
                                        icon: const Icon(Icons.check_circle_outline),
                                        label: const Text('Yes, I was helped'),
                                        style: FilledButton.styleFrom(backgroundColor: AppColors.success),
                                      ),
                                    ),
                                    const SizedBox(width: 10),
                                    OutlinedButton(
                                      onPressed: () => _confirm(false),
                                      child: const Text('Not yet'),
                                    ),
                                  ],
                                ),
                              ],
                            ),
                          ),
                        ),
                      ],

                      if (!{'RESOLVED', 'CANCELLED', 'CLOSED_NO_MATCH'}.contains(s.status)) ...[
                        const SizedBox(height: 16),
                        Center(
                          child: TextButton.icon(
                            onPressed: _cancel,
                            icon: const Icon(Icons.cancel_outlined, color: AppColors.danger),
                            label: const Text('Cancel Request', style: TextStyle(color: AppColors.danger)),
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
        ),
      ),
    );
  }
}
