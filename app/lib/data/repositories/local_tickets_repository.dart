import 'dart:convert';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

class SavedGuestTicket {
  final String ticketId;
  final String token;
  final String label;
  final String? locationText;
  final double? lat;
  final double? lon;
  final String createdAt;

  const SavedGuestTicket({
    required this.ticketId,
    required this.token,
    required this.label,
    this.locationText,
    this.lat,
    this.lon,
    required this.createdAt,
  });

  Map<String, dynamic> toJson() => {
        'ticketId': ticketId,
        'token': token,
        'label': label,
        'locationText': locationText,
        'lat': lat,
        'lon': lon,
        'createdAt': createdAt,
      };

  factory SavedGuestTicket.fromJson(Map<String, dynamic> j) => SavedGuestTicket(
        ticketId: (j['ticketId'] ?? '') as String,
        token: (j['token'] ?? '') as String,
        label: (j['label'] ?? 'Help Request') as String,
        locationText: j['locationText'] as String?,
        lat: (j['lat'] as num?)?.toDouble(),
        lon: (j['lon'] as num?)?.toDouble(),
        createdAt: (j['createdAt'] ?? '') as String,
      );
}

/// Persists guest tracking tokens locally so users can always return to track pending requests.
class LocalTicketsRepository {
  static const _key = 'wh_saved_guest_tickets';
  final _storage = const FlutterSecureStorage();

  Future<List<SavedGuestTicket>> list() async {
    final raw = await _storage.read(key: _key);
    if (raw == null || raw.isEmpty) return [];
    try {
      final decoded = jsonDecode(raw) as List;
      return decoded.map((e) => SavedGuestTicket.fromJson(Map<String, dynamic>.from(e))).toList();
    } catch (_) {
      return [];
    }
  }

  Future<void> save(SavedGuestTicket ticket) async {
    final current = await list();
    final updated = [ticket, ...current.where((t) => t.ticketId != ticket.ticketId)].take(5).toList();
    await _storage.write(key: _key, value: jsonEncode(updated.map((e) => e.toJson()).toList()));
  }

  Future<SavedGuestTicket?> find(String ticketId) async {
    final all = await list();
    for (final t in all) {
      if (t.ticketId == ticketId) return t;
    }
    return null;
  }
}
