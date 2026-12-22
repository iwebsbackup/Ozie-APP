int _returnInt(dynamic value) {
  if (value is num) return value.toInt();
  return int.tryParse('${value ?? ''}') ?? 0;
}

double _returnDouble(dynamic value) {
  if (value is num) return value.toDouble();
  return double.tryParse('${value ?? ''}'.replaceAll(',', '')) ?? 0;
}

String _returnString(dynamic value) => (value ?? '').toString().trim();

class ManufacturerApprovedReturn {
  final int id;
  final String recordTitle;
  final String recordType;
  final String invoiceNumber;
  final String reason;
  final String description;
  final String status;
  final String retailerName;
  final String retailerRole;
  final String createdAt;
  final double amount;
  final String settlement;
  final String processedAt;
  final String photoUrl;
  final String documentUrl;
  final List<ManufacturerApprovedReturnLine> items;

  const ManufacturerApprovedReturn({
    required this.id,
    this.recordTitle = '',
    this.recordType = '',
    this.invoiceNumber = '',
    this.reason = '',
    this.description = '',
    this.status = '',
    this.retailerName = '',
    this.retailerRole = 'Retailer',
    this.createdAt = '',
    this.amount = 0,
    this.settlement = '',
    this.processedAt = '',
    this.photoUrl = '',
    this.documentUrl = '',
    this.items = const [],
  });

  factory ManufacturerApprovedReturn.fromJson(Map<String, dynamic> json) {
    final rawItems = json['items'] ?? json['return_items'] ?? json['products'];
    final explicitRetailer = _returnString(json['retailer_name']);
    final explicitDistributor = _returnString(json['distributor_name']);
    final fallbackCustomer = _returnString(
      json['customer_name'] ?? json['party_name'] ?? json['requester_name'],
    );
    final rawRole = _returnString(
      json['requester_type'] ??
          json['user_type'] ??
          json['requester_role'] ??
          json['role'],
    );
    final resolvedName = explicitRetailer.isNotEmpty
        ? explicitRetailer
        : explicitDistributor.isNotEmpty
            ? explicitDistributor
            : fallbackCustomer;
    final resolvedRole = rawRole.isNotEmpty
        ? rawRole
        : (explicitDistributor.isNotEmpty && explicitRetailer.isEmpty
            ? 'Distributor'
            : 'Retailer');

    final items = rawItems is List
        ? rawItems
            .whereType<Map>()
            .map(
              (item) => ManufacturerApprovedReturnLine.fromJson(
                Map<String, dynamic>.from(item),
              ),
            )
            .toList()
        : const <ManufacturerApprovedReturnLine>[];

    return ManufacturerApprovedReturn(
      id: _returnInt(json['return_id'] ?? json['id']),
      recordTitle: _returnString(
        json['title'] ??
            json['transfer_number'] ??
            json['transfer_no'] ??
            json['reference_no'] ??
            json['ref_no'],
      ),
      recordType: _returnString(
        json['record_type'] ??
            json['transaction_type'] ??
            json['document_type'] ??
            json['type'],
      ),
      invoiceNumber: _returnString(
        json['invoice_number'] ?? json['invoice_no'] ?? json['invoice'],
      ),
      reason: _returnString(json['reason'] ?? json['return_reason']),
      description: _returnString(
        json['description'] ?? json['notes'] ?? json['remarks'] ?? json['note'],
      ),
      status: _returnString(
        json['manufacturer_status'] ??
            json['manufacturer_approval_status'] ??
            json['approval_status'] ??
            json['distributor_approval_status'] ??
            json['distributor_status'] ??
            json['status'] ??
            json['return_status'],
      ),
      retailerName: resolvedName,
      retailerRole: resolvedRole,
      createdAt: _returnString(
        json['formatted_date'] ??
            json['request_date'] ??
            json['created_at'] ??
            json['return_date'],
      ),
      amount: _returnDouble(
        json['credit_amount'] ??
            json['refund_amount'] ??
            json['amount'] ??
            json['total_amount'] ??
            json['total_value'],
      ),
      settlement: _returnString(
        json['settlement_type'] ??
            json['resolution_type'] ??
            json['resolution'] ??
            json['settlement'],
      ),
      processedAt: _returnString(
        json['processed_at'] ??
            json['processed_on'] ??
            json['settled_at'] ??
            json['approved_at'] ??
            json['manufacturer_approved_at'],
      ),
      photoUrl: _returnString(
        json['photo_url'] ?? json['image_url'] ?? json['return_photo'],
      ),
      documentUrl: _returnString(
        json['invoice_url'] ??
            json['document_url'] ??
            json['stn_url'] ??
            json['file_url'] ??
            json['invoice_file_url'],
      ),
      items: items,
    );
  }

  /// Merges fresh detail fields from `action=detail` without wiping list values
  /// that the detail endpoint might omit.
  ManufacturerApprovedReturn mergeWithDetail(
    ManufacturerApprovedReturn detail,
  ) =>
      ManufacturerApprovedReturn(
        id: detail.id > 0 ? detail.id : id,
        recordTitle:
            detail.recordTitle.isNotEmpty ? detail.recordTitle : recordTitle,
        recordType:
            detail.recordType.isNotEmpty ? detail.recordType : recordType,
        invoiceNumber: detail.invoiceNumber.isNotEmpty
            ? detail.invoiceNumber
            : invoiceNumber,
        reason: detail.reason.isNotEmpty ? detail.reason : reason,
        description:
            detail.description.isNotEmpty ? detail.description : description,
        status: detail.status.isNotEmpty ? detail.status : status,
        retailerName:
            detail.retailerName.isNotEmpty ? detail.retailerName : retailerName,
        retailerRole:
            detail.retailerRole.isNotEmpty ? detail.retailerRole : retailerRole,
        createdAt: detail.createdAt.isNotEmpty ? detail.createdAt : createdAt,
        amount: detail.amount > 0 ? detail.amount : amount,
        settlement:
            detail.settlement.isNotEmpty ? detail.settlement : settlement,
        processedAt:
            detail.processedAt.isNotEmpty ? detail.processedAt : processedAt,
        photoUrl: detail.photoUrl.isNotEmpty ? detail.photoUrl : photoUrl,
        documentUrl:
            detail.documentUrl.isNotEmpty ? detail.documentUrl : documentUrl,
        items: detail.items.isNotEmpty ? detail.items : items,
      );

  bool get isDistributor =>
      retailerRole.toLowerCase().contains('distributor');

  bool get isStockTransfer {
    final descriptor = '$recordType $recordTitle $invoiceNumber'.toLowerCase();
    return descriptor.contains('transfer') ||
        descriptor.contains('stn') ||
        descriptor.contains('trf-');
  }

  String get displayTitle {
    if (recordTitle.isNotEmpty) {
      if (isStockTransfer && !recordTitle.toLowerCase().contains('transfer')) {
        return 'Transfer Note: $recordTitle';
      }
      return recordTitle;
    }
    if (invoiceNumber.isNotEmpty) {
      return isStockTransfer
          ? 'Transfer Note: $invoiceNumber'
          : 'Invoice $invoiceNumber';
    }
    return 'Return #$id';
  }

  String get documentLabel => isStockTransfer ? 'View STN' : 'Document';

  double get computedTotalValue {
    if (amount > 0) return amount;
    return items.fold<double>(0, (sum, line) => sum + line.computedTotal);
  }

  bool get isFreshOrderSettlement {
    final s = settlement.toLowerCase();
    return s.contains('fresh') ||
        s.contains('resend') ||
        s.contains('replace');
  }

  String get settlementLabel {
    if (settlement.isNotEmpty) return settlement.toUpperCase();
    return isFreshOrderSettlement ? 'FRESH ORDER / RESEND' : 'CREDIT NOTE';
  }
}

class ManufacturerApprovedReturnLine {
  final String productName;
  final int quantity;
  final double unitPrice;
  final double total;

  const ManufacturerApprovedReturnLine({
    this.productName = '',
    this.quantity = 0,
    this.unitPrice = 0,
    this.total = 0,
  });

  factory ManufacturerApprovedReturnLine.fromJson(Map<String, dynamic> json) =>
      ManufacturerApprovedReturnLine(
        productName: _returnString(json['product_name'] ?? json['name']),
        quantity: _returnInt(
          json['return_quantity'] ?? json['quantity'] ?? json['qty'],
        ),
        unitPrice: _returnDouble(
          json['unit_price'] ?? json['price_each'] ?? json['price'],
        ),
        total: _returnDouble(
          json['total_value'] ?? json['line_total'] ?? json['total'],
        ),
      );

  double get computedTotal => total > 0 ? total : unitPrice * quantity;
}

/// Result of fetching `action=photo` or `action=invoice_file` from
/// `v1/manufacturer/approved-returns`. Handles raw bytes (image/PDF/HTML) as
/// well as JSON responses that return a signed URL.
class ManufacturerReturnDocument {
  final List<int>? bytes;
  final String mimeType;
  final String fileExtension;
  final String? url;

  const ManufacturerReturnDocument({
    this.bytes,
    this.mimeType = 'application/octet-stream',
    this.fileExtension = 'bin',
    this.url,
  });

  bool get isUrl => url != null && url!.isNotEmpty;
  bool get isImage => mimeType.startsWith('image/');
  bool get isPdf => mimeType == 'application/pdf';
  bool get isHtml => mimeType.contains('html');
}
