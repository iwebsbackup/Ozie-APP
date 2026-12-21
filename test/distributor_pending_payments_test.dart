import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'package:ozie/screens/distributor/manage/distributor_pending_payments_screen.dart';
import 'package:ozie/screens/distributor/manage/pending_payments_models.dart';

void main() {
  test('DistributorPendingPaymentsPage parses pending_payments payload', () {
    final page = DistributorPendingPaymentsPage.fromJson({
      'summary': {
        'total_pending_amount': 12500.5,
        'total_pending_count': 3,
        'overdue_count': 1,
        'overdue_amount': 4500.0,
      },
      'pagination': {
        'page': 1,
        'limit': 15,
        'total': 3,
        'total_pages': 1,
      },
      'pending_payments': [
        {
          'invoice_id': 101,
          'order_id': 501,
          'invoice_number': 'INV-101',
          'retailer_name': 'Sharma Kirana',
          'retailer_mobile': '9876543210',
          'city': 'Pune',
          'invoice_total': 6000.0,
          'paid_amount': 1500.0,
          'due_amount': 4500.0,
          'due_date': '2026-11-20',
          'is_overdue': true,
          'status_label': 'Overdue',
          'payment_status': 'Pending',
          'payment_method': 'Credit',
        },
      ],
    });

    expect(page.totalAmount, 12500.5);
    expect(page.totalCount, 3);
    expect(page.overdueCount, 1);
    expect(page.overdueAmount, 4500.0);
    expect(page.items, hasLength(1));
    final item = page.items.first;
    expect(item.id, 101);
    expect(item.orderId, 501);
    expect(item.title, 'INV-101');
    expect(item.retailer, 'Sharma Kirana');
    expect(item.dueAmount, 4500.0);
    expect(item.isOverdue, isTrue);
    expect(item.canCollect, isTrue);
  });

  test('DistributorPendingPaymentsPage parses invoices & nested retailer payload',
      () {
    final page = DistributorPendingPaymentsPage.fromJson({
      'summary': {
        'outstanding_total': 3200.0,
        'pending_invoice_count': 2,
      },
      'pagination': {
        'current_page': 2,
        'total_pages': 2,
      },
      'invoices': [
        {
          'id': 77,
          'invoice_number': 'INV-077',
          'subtotal': 3200.0,
          'paid_amount': 0,
          'payment_status': 'Pending',
          'retailer': {
            'shop_name': 'Patel Mart',
            'city': 'Surat',
            'mobile': '9988776655',
          },
        },
      ],
    });

    expect(page.page, 2);
    expect(page.totalPages, 2);
    expect(page.totalAmount, 3200.0);
    expect(page.totalCount, 2);
    expect(page.items.first.retailer, 'Patel Mart');
    expect(page.items.first.dueAmount, 3200.0);
    expect(page.items.first.retailerCity, 'Surat');
  });

  testWidgets('DistributorPendingPaymentsScreen renders app bar and search',
      (tester) async {
    await tester.pumpWidget(
      const MaterialApp(home: DistributorPendingPaymentsScreen()),
    );
    await tester.pump();

    expect(find.text('Pending Payments'), findsOneWidget);
    expect(find.byTooltip('Search'), findsOneWidget);

    await tester.pump(const Duration(seconds: 31));
  });
}
