int _waInt(dynamic v) {
  if (v is num) return v.toInt();
  return int.tryParse('${v ?? ''}') ?? 0;
}

double _waDouble(dynamic v) {
  if (v is num) return v.toDouble();
  return double.tryParse('${v ?? ''}') ?? 0;
}

String _waStr(dynamic v) => (v ?? '').toString().trim();

/// data.summary
class WaSummary {
  final int totalMessages;
  final int totalSent;
  final int delivered;
  final int failed;
  final int inbound;
  final double deliveryRate;
  const WaSummary({
    this.totalMessages = 0,
    this.totalSent = 0,
    this.delivered = 0,
    this.failed = 0,
    this.inbound = 0,
    this.deliveryRate = 0,
  });

  factory WaSummary.fromJson(Map<String, dynamic> j) => WaSummary(
        totalMessages: _waInt(j['total_messages']),
        totalSent: _waInt(j['total_sent']),
        delivered: _waInt(j['delivered']),
        failed: _waInt(j['failed']),
        inbound: _waInt(j['inbound']),
        deliveryRate: _waDouble(j['delivery_rate']),
      );
}

/// data.records[]
class WaRecord {
  final int id;
  final String channel; // campaign | chat | voice
  final String channelName;
  final String direction; // inbound | outbound
  final String phone;
  final String name;
  final String subject;
  final String content;
  final String status; // sent | delivered | read | failed | inbound
  final String errorDesc;
  final String timestamp;
  final bool hasMedia;
  final String mediaUrl;
  final String couponCode;

  const WaRecord({
    required this.id,
    this.channel = '',
    this.channelName = '',
    this.direction = 'outbound',
    this.phone = '',
    this.name = '',
    this.subject = '',
    this.content = '',
    this.status = 'sent',
    this.errorDesc = '',
    this.timestamp = '',
    this.hasMedia = false,
    this.mediaUrl = '',
    this.couponCode = '',
  });

  bool get isInbound => direction == 'inbound';

  factory WaRecord.fromJson(Map<String, dynamic> j) => WaRecord(
        id: _waInt(j['id']),
        channel: _waStr(j['channel']),
        channelName: _waStr(j['channel_name']),
        direction: _waStr(j['direction']).isEmpty
            ? 'outbound'
            : _waStr(j['direction']),
        phone: _waStr(j['phone']),
        name: _waStr(j['name']),
        subject: _waStr(j['subject']),
        content: _waStr(j['content']),
        status: _waStr(j['status']).isEmpty ? 'sent' : _waStr(j['status']),
        errorDesc: _waStr(j['error_desc']),
        timestamp: _waStr(j['timestamp']),
        hasMedia: j['has_media'] == true || j['has_media'] == 1,
        mediaUrl: _waStr(j['media_url']),
        couponCode: _waStr(j['coupon_code']),
      );
}

/// GET v1/distributor/whatsapp-reports -> data.
class WaReportPage {
  final WaSummary summary;
  final List<WaRecord> records;
  final int page;
  final int totalPages;
  final int total;

  const WaReportPage({
    this.summary = const WaSummary(),
    this.records = const [],
    this.page = 1,
    this.totalPages = 1,
    this.total = 0,
  });

  factory WaReportPage.fromJson(Map<String, dynamic> j) {
    final pg = j['pagination'] is Map
        ? Map<String, dynamic>.from(j['pagination'] as Map)
        : const <String, dynamic>{};
    final raw = j['records'] is List
        ? j['records'] as List
        : (j['messages'] is List ? j['messages'] as List : const []);
    final page = _waInt(pg['page']);
    final pages = _waInt(pg['total_pages']);
    return WaReportPage(
      summary: j['summary'] is Map
          ? WaSummary.fromJson(Map<String, dynamic>.from(j['summary'] as Map))
          : const WaSummary(),
      records: raw
          .whereType<Map>()
          .map((e) => WaRecord.fromJson(Map<String, dynamic>.from(e)))
          .toList(),
      page: page == 0 ? 1 : page,
      totalPages: pages == 0 ? 1 : pages,
      total: _waInt(pg['total']),
    );
  }
}
