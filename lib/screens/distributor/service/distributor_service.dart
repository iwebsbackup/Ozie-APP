import 'package:dio/dio.dart';

import '../../../core/api_client.dart';
import '../../salesman/salesman_models.dart';
import '../core/distributor_dashboard_models.dart';
import '../core/distributor_models.dart';
import '../core/distributor_report_models.dart';
import '../core/distributor_fulfillment_models.dart';
import '../core/distributor_order_models.dart';
import '../core/distributor_received_models.dart';
import '../core/distributor_whatsapp_models.dart';

class DistributorService {
  DistributorService._();
  static final ApiClient _api = ApiClient.instance;

  /// GET v1/distributor/reports  (period: 0 = all, 1, 3, 6, 12, 24 months)
  static Future<DistributorReport> getReports({
    int period = 3,
    int limit = 10,
  }) async {
    final res = await _api.get('v1/distributor/reports',
        query: {'period': period, 'limit': limit});
    final data = res['data'];
    if (data is Map) {
      return DistributorReport.fromJson(Map<String, dynamic>.from(data));
    }
    throw ApiException('Unexpected server response.');
  }

  /// GET v1/distributor/salesmen
  static Future<SalesmanListResult> getSalesmen() async {
    final res = await _api.get('v1/distributor/salesmen');
    final data = res['data'];
    if (data is Map) {
      return SalesmanListResult.fromJson(Map<String, dynamic>.from(data));
    }
    throw ApiException('Unexpected server response.');
  }

  /// GET v1/distributor/salesman-track  (one day)
  static Future<DayTrack> getDayTrack(int userId, DateTime day) async {
    final d = '${day.year.toString().padLeft(4, '0')}-'
        '${day.month.toString().padLeft(2, '0')}-'
        '${day.day.toString().padLeft(2, '0')}';
    final res = await _api.get(
      'v1/distributor/salesman-track',
      query: {'user_id': userId, 'from': d, 'to': d},
    );
    final data = res['data'];
    if (data is Map && data['days'] is List && (data['days'] as List).isNotEmpty) {
      return DayTrack.fromJson(
          Map<String, dynamic>.from((data['days'] as List).first as Map));
    }
    throw ApiException('Unexpected server response.');
  }

  /// GET v1/salesman/addresses?salesman_id=<salesman.id>  (distributor allowed)
  /// Every address assigned to that salesman (pages of 100).
  static Future<List<SalesmanAddress>> getAssignedAddresses(
      int salesmanId) async {
    final all = <SalesmanAddress>[];
    var page = 1;
    while (true) {
      final res = await _api.get('v1/salesman/addresses',
          query: {'salesman_id': salesmanId, 'page': page, 'limit': 100});
      final data = res['data'];
      if (data is! Map) throw ApiException('Unexpected server response.');
      final p = SalesmanAddressPage.fromJson(Map<String, dynamic>.from(data));
      all.addAll(p.addresses);
      if (!p.hasMore || p.addresses.isEmpty || page >= 10) break;
      page++;
    }
    return all;
  }

  // ───────────── Orders (pending POs / tracking / detail) ─────────────

  static String? _ymd(DateTime? d) => d == null
      ? null
      : '${d.year.toString().padLeft(4, '0')}-'
          '${d.month.toString().padLeft(2, '0')}-'
          '${d.day.toString().padLeft(2, '0')}';

  /// GET v1/distributor/pending-orders
  static Future<PendingPoPage> getPendingOrders({
    int page = 1,
    int limit = 15,
    String search = '',
    DateTime? start,
    DateTime? end,
  }) async {
    final res = await _api.get('v1/distributor/pending-orders', query: {
      'page': page,
      'limit': limit,
      'search': search.trim(),
      'start_date': _ymd(start),
      'end_date': _ymd(end),
    });
    final data = res['data'];
    if (data is Map) {
      return PendingPoPage.fromJson(Map<String, dynamic>.from(data));
    }
    throw ApiException('Unexpected server response.');
  }

  /// POST v1/distributor/pending-orders  { po_id, action: approve|reject }
  static Future<PoActionResult> actOnPo(int poId, {required bool approve}) async {
    final res = await _api.post('v1/distributor/pending-orders', body: {
      'po_id': poId,
      'action': approve ? 'approve' : 'reject',
    });
    final data = res['data'];
    if (data is Map) {
      return PoActionResult.fromJson(Map<String, dynamic>.from(data));
    }
    throw ApiException('Unexpected server response.');
  }

  /// GET v1/distributor/order-tracking  (tab: all | approved | dispatched)
  static Future<TrackingPage> getOrderTracking({
    String tab = 'all',
    int page = 1,
    int limit = 15,
    String search = '',
    DateTime? start,
    DateTime? end,
  }) async {
    final res = await _api.get('v1/distributor/order-tracking', query: {
      'tab': tab,
      'page': page,
      'limit': limit,
      'search': search.trim(),
      'start_date': _ymd(start),
      'end_date': _ymd(end),
    });
    final data = res['data'];
    if (data is Map) {
      return TrackingPage.fromJson(Map<String, dynamic>.from(data));
    }
    throw ApiException('Unexpected server response.');
  }

  /// GET v1/distributor/order-detail
  /// [isPo] true  -> id is purchase_orders.id  (type=po)
  /// [isPo] false -> id is retailer_orders.id  (type=retailer)
  static Future<OrderDetail> getOrderDetail(int id, {required bool isPo}) async {
    final res = await _api.get('v1/distributor/order-detail', query: {
      'order_id': id,
      'type': isPo ? 'po' : 'retailer',
    });
    final data = res['data'];
    if (data is Map) {
      return OrderDetail.fromJson(Map<String, dynamic>.from(data));
    }
    throw ApiException('Unexpected server response.');
  }

  /// GET v1/distributor/dashboard  (summary, quick actions, latest approved
  /// orders, pending payments)
  static Future<DistributorDashboard> getDashboard({int limit = 5}) async {
    final res = await _api.get('v1/distributor/dashboard', query: {
      'limit': limit,
    });
    final data = res['data'];
    if (data is Map) {
      return DistributorDashboard.fromJson(Map<String, dynamic>.from(data));
    }
    throw ApiException('Unexpected server response.');
  }

  // ───────────── Approved orders + Dispatch (v1/distributor/orders|dispatch) ─────────────

  /// GET v1/distributor/orders
  /// [status]: approved | pending | completed | rejected | all
  static Future<FulfillPage> getApprovedOrders({
    String status = 'approved',
    int page = 1,
    int limit = 15,
    String search = '',
  }) async {
    final res = await _api.get('v1/distributor/orders', query: {
      'status': status,
      'page': page,
      'limit': limit,
      'search': search.trim(),
    });
    final data = res['data'];
    if (data is Map) {
      return FulfillPage.fromJson(Map<String, dynamic>.from(data));
    }
    throw ApiException('Unexpected server response.');
  }

  /// GET v1/distributor/dispatch-orders  (status: pending | dispatched | all, search)
  static Future<FulfillPage> getDispatchOrders({
    String status = 'pending',
    int page = 1,
    int limit = 15,
    String search = '',
  }) async {
    final res = await _api.get('v1/distributor/dispatch-orders', query: {
      'status': status,
      'page': page,
      'limit': limit,
      if (search.trim().isNotEmpty) 'search': search.trim(),
    });
    final data = res['data'];
    if (data is Map) {
      return FulfillPage.fromJson(Map<String, dynamic>.from(data));
    }
    throw ApiException('Unexpected server response.');
  }

  /// POST v1/distributor/dispatch-orders (falls back to v1/distributor/dispatch
  /// if the server only exposes POST on the legacy route).
  /// Either [invoiceVerified] = true (use saved PDF) or [manualInvoice] bytes.
  static Future<DispatchResult> dispatchOrder({
    required int orderId,
    required String warehouse,
    required String carrier,
    required String trackingNo,
    required DateTime eta,
    bool invoiceVerified = false,
    List<int>? manualInvoice,
    String manualInvoiceName = 'invoice.pdf',
  }) async {
    final etaStr = '${eta.year.toString().padLeft(4, '0')}-'
        '${eta.month.toString().padLeft(2, '0')}-'
        '${eta.day.toString().padLeft(2, '0')} '
        '${eta.hour.toString().padLeft(2, '0')}:'
        '${eta.minute.toString().padLeft(2, '0')}:00';
    final fields = <String, dynamic>{
      'order_id': orderId,
      'warehouse': warehouse.trim(),
      'carrier': carrier.trim(),
      'tracking_no': trackingNo.trim(),
      'eta': etaStr,
      'invoice_verified': invoiceVerified ? '1' : '0',
    };

    Future<Map<String, dynamic>> send(String route) {
      if (manualInvoice != null) {
        final form = FormData.fromMap({
          ...fields,
          'manual_invoice': MultipartFile.fromBytes(
            manualInvoice,
            filename: manualInvoiceName,
          ),
        });
        return _api.post(route, formData: form);
      }
      return _api.post(route, body: fields);
    }

    Map<String, dynamic> res;
    try {
      res = await send('v1/distributor/dispatch-orders');
    } on ApiException catch (e) {
      if (e.statusCode == 404 || e.statusCode == 405 || e.statusCode == 501) {
        res = await send('v1/distributor/dispatch');
      } else {
        rethrow;
      }
    }
    final data = res['data'];
    if (data is Map) {
      return DispatchResult.fromJson(Map<String, dynamic>.from(data));
    }
    throw ApiException('Unexpected server response.');
  }

  /// GET v1/distributor/received-history  (orders marked Received)
  static Future<DistReceivedPage> getReceivedHistory({
    String search = '',
    int page = 1,
    int limit = 15,
  }) async {
    final query = <String, dynamic>{'page': page, 'limit': limit};
    if (search.isNotEmpty) query['search'] = search;
    final res = await _api.get('v1/distributor/received-history', query: query);
    final data = res['data'];
    if (data is Map) {
      return DistReceivedPage.fromJson(Map<String, dynamic>.from(data));
    }
    throw ApiException('Unexpected server response.');
  }

  /// GET v1/distributor/whatsapp-reports
  /// statusFilter: all|delivered|failed|received|outbound
  /// channelFilter: all|campaign|chat|voice
  /// datePreset: all|today|7days|this_month
  static Future<WaReportPage> getWhatsappReport({
    String statusFilter = 'all',
    String channelFilter = 'all',
    String datePreset = 'all',
    String search = '',
    int page = 1,
    int limit = 15,
  }) async {
    final query = <String, dynamic>{
      'status_filter': statusFilter,
      'channel_filter': channelFilter,
      'date_preset': datePreset,
      'page': page,
      'limit': limit,
    };
    if (search.isNotEmpty) query['search'] = search;
    final res = await _api.get('v1/distributor/whatsapp-reports', query: query);
    final data = res['data'];
    if (data is Map) {
      return WaReportPage.fromJson(Map<String, dynamic>.from(data));
    }
    throw ApiException('Unexpected server response.');
  }
}
