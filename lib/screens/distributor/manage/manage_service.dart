import 'package:dio/dio.dart';

import '../../../core/api_client.dart';
import 'manage_models.dart';
import 'pending_payments_models.dart';
import 'retailer_form_models.dart';

/// Distributor management APIs (retailers, payments, support, notifications,
/// salesmen). Every call is scoped to the logged-in distributor by the server.
class DistributorManageService {
  DistributorManageService._();

  static final ApiClient _api = ApiClient.instance;

  static Map<String, dynamic> _data(Map<String, dynamic> res) {
    final data = res['data'];
    if (data is Map) return Map<String, dynamic>.from(data);
    throw ApiException('Unexpected server response.');
  }

  static Map<String, dynamic> _q(Map<String, dynamic> q) => {
        for (final e in q.entries)
          if (e.value != null && '${e.value}'.isNotEmpty) e.key: e.value,
      };

  // ───────── Retailer form history: v1/distributor/retailer-form-history ─────────

  static Future<RetailerFormPage> getRetailerForms({
    int page = 1,
    int limit = 5,
    String search = '',
  }) async {
    final res = await _api.get('v1/distributor/retailer-form-history',
        query: _q({'page': page, 'limit': limit, 'search': search.trim()}));
    final rawData = res['data'];
    if (rawData is List) {
      return RetailerFormPage.fromJson({'forms': rawData});
    }
    if (rawData is Map) {
      return RetailerFormPage.fromJson(Map<String, dynamic>.from(rawData));
    }
    if (res.containsKey('forms') ||
        res.containsKey('retailer_forms') ||
        res.containsKey('history') ||
        res.containsKey('items')) {
      return RetailerFormPage.fromJson(res);
    }
    return RetailerFormPage.fromJson(_data(res));
  }

  // ───────── Retailers: v1/distributor/retailers ─────────

  static Future<RetailerPage> getRetailers({
    int page = 1,
    int limit = 20,
    String search = '',
    String status = '',
    String category = '',
  }) async {
    final res = await _api.get('v1/distributor/retailers',
        query: _q({
          'page': page,
          'limit': limit,
          'search': search.trim(),
          'status': status,
          'category': category,
        }));
    return RetailerPage.fromJson(_data(res));
  }

  static Future<RetailerItem> getRetailer(int id) async {
    final res = await _api
        .get('v1/distributor/retailers', query: {'retailer_id': id});
    final r = _data(res)['retailer'];
    if (r is Map) return RetailerItem.fromJson(Map<String, dynamic>.from(r));
    throw ApiException('Unexpected server response.');
  }

  /// POST v1/distributor/retailers (action=create). Edit / delete are not
  /// allowed by the server.
  static Future<void> createRetailer({
    required String name,
    required String mobile,
    required String password,
    String shopName = '',
    String email = '',
    String address = '',
    String city = '',
    String state = '',
    String pincode = '',
    String gst = '',
    String pan = '',
    String category = 'D',
    String status = 'active',
    double creditLimit = 0,
    int creditDuration = 0,
    double discount = 0,
    int? salesmanId,
  }) async {
    await _api.post('v1/distributor/retailers', body: {
      'action': 'create',
      'name': name.trim(),
      'shop_name': shopName.trim(),
      'mobile': mobile.trim(),
      'password': password,
      'email': email.trim(),
      'address': address.trim(),
      'city': city.trim(),
      'state': state.trim(),
      'pincode': pincode.trim(),
      'gst': gst.trim(),
      'pan': pan.trim(),
      'category': category,
      'status': status,
      'credit_limit': creditLimit,
      'credit_duration': creditDuration,
      'discount': discount,
      if (salesmanId != null && salesmanId > 0) 'salesman_id': salesmanId,
    });
  }

  // ───────── Pending Payments: v1/distributor/pending-payments ─────────

  static Future<DistributorPendingPaymentsPage> getPendingPayments({
    int page = 1,
    int limit = 15,
    String search = '',
  }) async {
    final res = await _api.get('v1/distributor/pending-payments',
        query: _q({'page': page, 'limit': limit, 'search': search.trim()}));
    final rawData = res['data'];
    if (rawData is List) {
      return DistributorPendingPaymentsPage.fromJson(
          {'pending_payments': rawData});
    }
    if (rawData is Map) {
      return DistributorPendingPaymentsPage.fromJson(
          Map<String, dynamic>.from(rawData));
    }
    if (res.containsKey('pending_payments') ||
        res.containsKey('invoices') ||
        res.containsKey('payments') ||
        res.containsKey('items')) {
      return DistributorPendingPaymentsPage.fromJson(res);
    }
    return DistributorPendingPaymentsPage.fromJson(_data(res));
  }

  // ───────── Payments: v1/distributor/payments ─────────

  static Future<InvoicePage> getInvoices({
    int page = 1,
    int limit = 20,
    String status = '',
    String search = '',
  }) async {
    final res = await _api.get('v1/distributor/payments',
        query: _q({
          'view': 'invoices',
          'page': page,
          'limit': limit,
          'status': status,
          'search': search.trim(),
        }));
    return InvoicePage.fromJson(_data(res));
  }

  /// DSR collection logs. [mode]: cash | cheque. [collectionStatus]:
  /// paid | pending | unlinked. Cards totals come back in the same page.
  static Future<InvoicePage> getDsr({
    int page = 1,
    int limit = 20,
    String search = '',
    String mode = '',
    String collectionStatus = '',
  }) async {
    final res = await _api.get('v1/distributor/payments',
        query: _q({
          'view': 'dsr',
          'page': page,
          'limit': limit,
          'search': search.trim(),
          'mode': mode,
          'collection_status': collectionStatus,
        }));
    return InvoicePage.fromJson(_data(res));
  }

  /// POST v1/distributor/payments (action=reconcile_payment).
  /// [full] true collects the whole due amount, otherwise [amount] is used.
  static Future<void> reconcile({
    required int invoiceId,
    required bool full,
    double amount = 0,
    String mode = 'Cash',
  }) async {
    await _api.post('v1/distributor/payments', body: {
      'action': 'reconcile_payment',
      'invoice_id': invoiceId,
      'pay_type': full ? 'full' : 'partial',
      if (!full) 'reconcile_amount': amount,
      'payment_mode': mode,
    });
  }

  // ───────── Support: v1/distributor/support-tickets ─────────

  static Future<TicketPage> getTickets({
    int page = 1,
    int limit = 20,
    String status = '',
  }) async {
    final res = await _api.get('v1/distributor/support-tickets',
        query: _q({'page': page, 'limit': limit, 'status': status}));
    return TicketPage.fromJson(_data(res));
  }

  static Future<Ticket> getTicket(int id) async {
    final res = await _api
        .get('v1/distributor/support-tickets', query: {'ticket_id': id});
    final t = _data(res)['ticket'];
    if (t is Map) return Ticket.fromJson(Map<String, dynamic>.from(t));
    throw ApiException('Unexpected server response.');
  }

  /// Returns the new ticket number.
  static Future<String> createTicket({
    required String type,
    required String subject,
    required String description,
    String orderId = '',
    List<int>? attachment,
    String attachmentName = 'attachment',
  }) async {
    final fields = <String, dynamic>{
      'action': 'submit_ticket',
      'ticket_type': type,
      'subject': subject.trim(),
      'description': description.trim(),
      if (orderId.trim().isNotEmpty) 'order_id': orderId.trim(),
    };
    final Map<String, dynamic> res;
    if (attachment != null) {
      // multipart: API reads $_FILES['attachment'] (pdf/jpg/png/webp, 5 MB)
      final form = FormData.fromMap({
        ...fields,
        'attachment': MultipartFile.fromBytes(attachment, filename: attachmentName),
      });
      res = await _api.post('v1/distributor/support-tickets', formData: form);
    } else {
      res = await _api.post('v1/distributor/support-tickets', body: fields);
    }
    return '${_data(res)['ticket_number'] ?? ''}';
  }

  static Future<void> rateTicket(int id, {required bool satisfied}) async {
    await _api.post('v1/distributor/support-tickets', body: {
      'action': 'rate_ticket',
      'ticket_id': id,
      'rating': satisfied ? 'satisfied' : 'unsatisfied',
    });
  }

  // ───────── Notifications: v1/distributor/notifications ─────────

  static Future<NoticePage> getNotifications({
    int page = 1,
    int limit = 20,
    bool unreadOnly = false,
  }) async {
    final res = await _api.get('v1/distributor/notifications',
        query: {
          'page': page,
          'limit': limit,
          if (unreadOnly) 'unread_only': 1,
        });
    return NoticePage.fromJson(_data(res));
  }

  static Future<void> markRead(List<int> ids) async {
    await _api.post('v1/distributor/notifications',
        body: {'action': 'mark_read', 'notification_ids': ids});
  }

  static Future<void> markAllRead() async {
    await _api.post('v1/distributor/notifications',
        body: {'action': 'mark_all_read'});
  }

  static Future<void> deleteNotifications(List<int> ids) async {
    await _api.post('v1/distributor/notifications',
        body: {'action': 'delete', 'notification_ids': ids});
  }

  static Future<void> deleteAllNotifications() async {
    await _api.post('v1/distributor/notifications',
        body: {'action': 'delete_all'});
  }

  // ───────── Salesmen: v1/distributor/salesmen ─────────

  static Future<SalesmanPage> getSalesmen({
    int page = 1,
    int limit = 20,
    String search = '',
    String status = '',
  }) async {
    final res = await _api.get('v1/distributor/salesmen',
        query: _q({
          'page': page,
          'limit': limit,
          'search': search.trim(),
          'status': status,
        }));
    return SalesmanPage.fromJson(_data(res));
  }

  // ───────── Create invoice: v1/distributor/create_invoice ─────────

  /// Retailers + products for the invoice form.
  static Future<InvoiceFormData> getInvoiceForm() async {
    final res = await _api.get('v1/distributor/create_invoice');
    return InvoiceFormData.fromJson(_data(res));
  }

  /// [items] = [{product_id, quantity, price}]. Dates are YYYY-MM-DD.
  static Future<CreatedInvoice> createInvoice({
    required int retailerId,
    required List<Map<String, dynamic>> items,
    int? salesmanId,
    String invoiceDate = '',
    String dueDate = '',
    String paymentDate = '',
    String paymentMethod = 'Credit',
    String paymentStatus = 'pending',
    String billAddress = '',
    String billCity = '',
    String billState = '',
    String billPincode = '',
    String billContact = '',
  }) async {
    final body = <String, dynamic>{
      'retailer_id': retailerId,
      'items': items,
      'payment_method': paymentMethod,
      'payment_status': paymentStatus,
      if (salesmanId != null && salesmanId > 0) 'salesman_id': salesmanId,
      if (invoiceDate.isNotEmpty) 'invoice_date': invoiceDate,
      if (dueDate.isNotEmpty) 'due_date': dueDate,
      if (paymentDate.isNotEmpty) 'payment_date': paymentDate,
      if (billAddress.trim().isNotEmpty) 'bill_address': billAddress.trim(),
      if (billCity.trim().isNotEmpty) 'bill_city': billCity.trim(),
      if (billState.trim().isNotEmpty) 'bill_state': billState.trim(),
      if (billPincode.trim().isNotEmpty) 'bill_pincode': billPincode.trim(),
      if (billContact.trim().isNotEmpty)
        'bill_contactnumber': billContact.trim(),
    };
    final res = await _api.post('v1/distributor/create_invoice', body: body);
    return CreatedInvoice.fromJson(_data(res));
  }

  // ───────── Broadcast: v1/distributor/broadcast-notifications ─────────

  static Future<BroadcastOverview> getBroadcastOverview({
    int page = 1,
    int limit = 20,
  }) async {
    final res = await _api.get('v1/distributor/broadcast-notifications',
        query: {'page': page, 'limit': limit});
    return BroadcastOverview.fromJson(_data(res));
  }

  static DioMediaType? _imageMediaType(String filename) {
    final lower = filename.toLowerCase();
    if (lower.endsWith('.png')) return DioMediaType('image', 'png');
    if (lower.endsWith('.webp')) return DioMediaType('image', 'webp');
    if (lower.endsWith('.gif')) return DioMediaType('image', 'gif');
    return DioMediaType('image', 'jpeg');
  }

  static Future<BroadcastSendResult> sendBroadcast({
    required String targetMode,
    List<String> categories = const [],
    List<int> retailerIds = const [],
    required String title,
    required String body,
    String url = '',
    String? photoPath,
    List<int>? photoBytes,
    String photoFilename = 'photo.jpg',
    String? videoPath,
    List<int>? videoBytes,
    String videoFilename = 'video.mp4',
    double? latitude,
    double? longitude,
    String locationAddress = '',
    String locationUrl = '',
  }) async {
    final normalizedMode = targetMode.trim().toLowerCase();
    final fields = <String, dynamic>{
      'target_mode': normalizedMode,
      if (categories.isNotEmpty) ...{
        'categories': categories.join(','),
        'category': categories.join(','),
      },
      if (retailerIds.isNotEmpty) ...{
        'retailer_ids': retailerIds.join(','),
        if (retailerIds.length == 1) 'retailer_id': '${retailerIds.first}',
      },
      'title': title.trim(),
      'body': body.trim(),
      'message': body.trim(),
      if (url.trim().isNotEmpty) 'url': url.trim(),
      if (latitude != null && longitude != null) ...{
        'latitude': latitude.toString(),
        'longitude': longitude.toString(),
      },
      if (locationAddress.trim().isNotEmpty)
        'location_address': locationAddress.trim(),
      if (locationUrl.trim().isNotEmpty) 'location_url': locationUrl.trim(),
    };

    final safePhotoName = photoFilename.trim().isEmpty ? 'photo.jpg' : photoFilename.trim();
    final photoMime = _imageMediaType(safePhotoName);
    if (photoPath != null && photoPath.isNotEmpty) {
      fields['photo'] = await MultipartFile.fromFile(
        photoPath,
        filename: safePhotoName,
        contentType: photoMime,
      );
    } else if (photoBytes != null) {
      fields['photo'] = MultipartFile.fromBytes(
        photoBytes,
        filename: safePhotoName,
        contentType: photoMime,
      );
    }
    if (videoPath != null && videoPath.isNotEmpty) {
      fields['video'] = await MultipartFile.fromFile(
        videoPath,
        filename: videoFilename,
      );
    } else if (videoBytes != null) {
      fields['video'] =
          MultipartFile.fromBytes(videoBytes, filename: videoFilename);
    }

    final hasMedia = (photoPath != null && photoPath.isNotEmpty) ||
        photoBytes != null ||
        (videoPath != null && videoPath.isNotEmpty) ||
        videoBytes != null;
    final res = await _api.post(
      'v1/distributor/broadcast-notifications',
      formData: hasMedia ? FormData.fromMap(fields) : null,
      body: hasMedia ? null : fields,
      receiveTimeout: const Duration(minutes: 2),
    );
    final d = _data(res);
    return BroadcastSendResult(
      broadcastId: int.tryParse('${d['broadcast_id'] ?? d['id'] ?? 0}') ?? 0,
      recipientCount: int.tryParse(
              '${d['recipient_count'] ?? d['sent_count'] ?? d['recipients'] ?? 0}') ??
          0,
      message: '${res['message'] ?? 'Broadcast sent.'}',
    );
  }
}