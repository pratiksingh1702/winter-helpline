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
import '../../data/models/models.dart';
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

  final Set<String> _keywords = {};
  double? _lat;
  double? _lon;
  bool _recording = false;
  String? _recordedPath;
  bool _submitting = false;
  String? _error;

  static const _quickTags = ['Blanket', 'Shelter', 'Food', 'Medical', 'Bus Stand', 'Railway Station'];

  Future<void> _getGps() async {
    try {
      var perm = await Geolocator.checkPermission();
      if (perm == LocationPermission.denied) {
        perm = await Geolocator.requestPermission();
      }
      if (perm == LocationPermission.deniedForever) return;
      final pos = await Geolocator.getCurrentPosition();
      setState(() {
        _lat = pos.latitude;
        _lon = pos.longitude;
      });
    } catch (_) {
      setState(() => _error = 'Could not get GPS; please type your location.');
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
          constraints: const BoxConstraints(maxWidth: 560),
          child: ListView(
            padding: const EdgeInsets.all(20),
            children: [
              const Text('Quick keywords (tap any):', style: TextStyle(fontWeight: FontWeight.w600)),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 6,
                children: _quickTags.map((tag) {
                  final selected = _keywords.contains(tag);
                  return FilterChip(
                    label: Text(tag),
                    selected: selected,
                    onSelected: (v) => setState(() => v ? _keywords.add(tag) : _keywords.remove(tag)),
                  );
                }).toList(),
              ),
              const SizedBox(height: 16),
              TextField(
                controller: _textCtrl,
                maxLines: 3,
                decoration: const InputDecoration(
                  labelText: 'Describe what you need (Hindi, English, or Hinglish)',
                  border: OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _locCtrl,
                      decoration: const InputDecoration(
                        labelText: 'Location / Landmark (e.g. Bus Stand)',
                        border: OutlineInputBorder(),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  IconButton.filledTonal(
                    onPressed: _getGps,
                    icon: const Icon(Icons.my_location),
                    tooltip: 'Use GPS',
                  ),
                ],
              ),
              if (_lat != null) Text('GPS attached: ${_lat!.toStringAsFixed(4)}, ${_lon!.toStringAsFixed(4)}'),
              const SizedBox(height: 12),
              TextField(
                controller: _phoneCtrl,
                keyboardType: TextInputType.phone,
                decoration: const InputDecoration(
                  labelText: 'Phone number (optional, shared only with claiming NGO)',
                  border: OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 14),
              OutlinedButton.icon(
                onPressed: _toggleRecord,
                icon: Icon(_recording ? Icons.stop : Icons.mic),
                label: Text(_recording ? 'Stop Recording' : (_recordedPath != null ? 'Audio recorded (tap to re-record)' : 'Record Voice Message')),
              ),
              if (_error != null) ...[
                const SizedBox(height: 8),
                Text(_error!, style: const TextStyle(color: Colors.red)),
              ],
              const SizedBox(height: 20),
              FilledButton(
                onPressed: _submitting ? null : _submit,
                style: FilledButton.styleFrom(padding: const EdgeInsets.symmetric(vertical: 16)),
                child: _submitting ? const CircularProgressIndicator() : const Text('Submit Help Request'),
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
  Timer? _timer;
  String? _error;

  @override
  void initState() {
    super.initState();
    _poll();
    _timer = Timer.periodic(const Duration(seconds: 10), (_) => _poll());
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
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
          _error = null;
        });
      }
    } catch (e) {
      if (mounted) setState(() => _error = 'Unable to load status.');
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
        title: const Text('Request Status'),
        leading: IconButton(icon: const Icon(Icons.home), onPressed: () => context.go('/')),
      ),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 560),
          child: Padding(
            padding: const EdgeInsets.all(20),
            child: s == null
                ? Center(child: _error != null ? Text(_error!) : const CircularProgressIndicator())
                : Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      if (s.show112Notice) const Emergency112Banner(),
                      Row(
                        children: [
                          StatusChip(status: s.status),
                          const SizedBox(width: 8),
                          if (s.demo) const DemoBadge(),
                        ],
                      ),
                      const SizedBox(height: 12),
                      Text(s.message, style: Theme.of(context).textTheme.titleMedium),
                      if (s.helperName != null) ...[
                        const SizedBox(height: 12),
                        Card(
                          color: Colors.green.shade50,
                          child: ListTile(
                            leading: const Icon(Icons.verified, color: Colors.green),
                            title: const Text('Helping NGO'),
                            subtitle: Text(s.helperName!, style: const TextStyle(fontWeight: FontWeight.bold)),
                          ),
                        ),
                      ],
                      const SizedBox(height: 20),
                      if (s.status == 'CLAIMED' || s.status == 'ARRANGED' || s.status == 'RESOLVED') ...[
                        const Text('Did you receive help?'),
                        const SizedBox(height: 8),
                        Row(
                          children: [
                            FilledButton(onPressed: () => _confirm(true), child: const Text('Yes, I was helped')),
                            const SizedBox(width: 10),
                            OutlinedButton(onPressed: () => _confirm(false), child: const Text('No')),
                          ],
                        ),
                      ],
                      const Spacer(),
                      if (!{'RESOLVED', 'CANCELLED', 'CLOSED_NO_MATCH'}.contains(s.status))
                        TextButton.icon(
                          onPressed: _cancel,
                          icon: const Icon(Icons.cancel, color: Colors.red),
                          label: const Text('Cancel Request', style: TextStyle(color: Colors.red)),
                        ),
                    ],
                  ),
          ),
        ),
      ),
    );
  }
}
