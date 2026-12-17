class GuestTicketStatus {
  final String ticketId;
  final String status;
  final String message;
  final String? helperName;
  final String? helperPhone;
  final bool show112Notice;
  final bool? recipientConfirmed;
  final String? createdAt;
  final String? updatedAt;
  final bool demo;

  const GuestTicketStatus({
    required this.ticketId,
    required this.status,
    required this.message,
    this.helperName,
    this.helperPhone,
    required this.show112Notice,
    this.recipientConfirmed,
    this.createdAt,
    this.updatedAt,
    required this.demo,
  });

  factory GuestTicketStatus.fromJson(Map<String, dynamic> j) => GuestTicketStatus(
        ticketId: (j['ticket_id'] ?? '') as String,
        status: (j['status'] ?? '') as String,
        message: (j['message'] ?? '') as String,
        helperName: j['helper_name'] as String?,
        helperPhone: j['helper_phone'] as String?,
        show112Notice: j['show_112_notice'] == true,
        recipientConfirmed: j['recipient_confirmed'] as bool?,
        createdAt: j['created_at'] as String?,
        updatedAt: j['updated_at'] as String?,
        demo: j['demo'] == true,
      );
}

class TicketItem {
  final String ticketId;
  final String status;
  final String? channel;
  final String? needType;
  final String? urgency;
  final String? locationText;
  final int? peopleCount;
  final String? summaryEn;
  final String? callerPhone;
  final String? callerPhoneMasked;
  final String? slaDeadline;
  final bool consentRecorded;
  final bool demo;

  const TicketItem({
    required this.ticketId,
    required this.status,
    this.channel,
    this.needType,
    this.urgency,
    this.locationText,
    this.peopleCount,
    this.summaryEn,
    this.callerPhone,
    this.callerPhoneMasked,
    this.slaDeadline,
    this.consentRecorded = false,
    this.demo = false,
  });

  factory TicketItem.fromJson(Map<String, dynamic> j) => TicketItem(
        ticketId: (j['ticket_id'] ?? '') as String,
        status: (j['status'] ?? '') as String,
        channel: j['channel'] as String?,
        needType: j['need_type'] as String?,
        urgency: j['urgency'] as String?,
        locationText: j['location_text'] as String?,
        peopleCount: (j['people_count'] as num?)?.toInt(),
        summaryEn: j['summary_en'] as String?,
        callerPhone: j['caller_phone'] as String?,
        callerPhoneMasked: j['caller_phone_masked'] as String?,
        slaDeadline: j['sla_deadline'] as String?,
        consentRecorded: j['consent_recorded'] == true,
        demo: j['demo'] == true,
      );
}

class NgoPublicProfile {
  final String partyId;
  final String name;
  final List<String> needsServed;
  final bool available;
  final double? serviceRadiusKm;
  final Map<String, dynamic> scoreComponents;
  final bool demo;

  const NgoPublicProfile({
    required this.partyId,
    required this.name,
    required this.needsServed,
    required this.available,
    this.serviceRadiusKm,
    required this.scoreComponents,
    required this.demo,
  });

  factory NgoPublicProfile.fromJson(Map<String, dynamic> j) => NgoPublicProfile(
        partyId: (j['party_id'] ?? '') as String,
        name: (j['name'] ?? '') as String,
        needsServed: (j['needs_served'] as List?)?.map((e) => e.toString()).toList() ?? const [],
        available: j['available'] != false,
        serviceRadiusKm: (j['service_radius_km'] as num?)?.toDouble(),
        scoreComponents: Map<String, dynamic>.from((j['score_components'] as Map?) ?? {}),
        demo: j['demo'] == true,
      );
}

class CampaignItem {
  final String campaignId;
  final String title;
  final String needType;
  final int goalQty;
  final String unit;
  final int pledgedQty;
  final int confirmedDeliveredQty;
  final bool demo;

  const CampaignItem({
    required this.campaignId,
    required this.title,
    required this.needType,
    required this.goalQty,
    required this.unit,
    required this.pledgedQty,
    required this.confirmedDeliveredQty,
    required this.demo,
  });

  factory CampaignItem.fromJson(Map<String, dynamic> j) => CampaignItem(
        campaignId: (j['campaign_id'] ?? '') as String,
        title: (j['title'] ?? '') as String,
        needType: (j['need_type'] ?? '') as String,
        goalQty: (j['goal_qty'] as num?)?.toInt() ?? 0,
        unit: (j['unit'] ?? 'items') as String,
        pledgedQty: (j['pledged_qty'] as num?)?.toInt() ?? 0,
        confirmedDeliveredQty: (j['confirmed_delivered_qty'] as num?)?.toInt() ?? 0,
        demo: j['demo'] == true,
      );
}

class OfferItem {
  final String offerId;
  final String itemType;
  final int quantity;
  final String locationText;
  final String status;

  const OfferItem({
    required this.offerId,
    required this.itemType,
    required this.quantity,
    required this.locationText,
    required this.status,
  });

  factory OfferItem.fromJson(Map<String, dynamic> j) => OfferItem(
        offerId: (j['offer_id'] ?? '') as String,
        itemType: (j['item_type'] ?? '') as String,
        quantity: (j['quantity'] as num?)?.toInt() ?? 1,
        locationText: (j['location_text'] ?? '') as String,
        status: (j['status'] ?? 'OPEN') as String,
      );
}

class MapPinItem {
  final String pinId;
  final String pinType;
  final String title;
  final String description;
  final double lat;
  final double lon;
  final String createdAt;
  final bool demo;

  const MapPinItem({
    required this.pinId,
    required this.pinType,
    required this.title,
    required this.description,
    required this.lat,
    required this.lon,
    required this.createdAt,
    this.demo = false,
  });

  factory MapPinItem.fromJson(Map<String, dynamic> j) => MapPinItem(
        pinId: (j['pin_id'] ?? '') as String,
        pinType: (j['pin_type'] ?? 'NEED_HELP') as String,
        title: (j['title'] ?? '') as String,
        description: (j['description'] ?? '') as String,
        lat: (j['lat'] as num).toDouble(),
        lon: (j['lon'] as num).toDouble(),
        createdAt: (j['created_at'] ?? '') as String,
        demo: j['demo'] == true,
      );
}
