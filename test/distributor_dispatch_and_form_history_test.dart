import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'package:ozie/core/models.dart';
import 'package:ozie/screens/distributor/core/distributor_fulfillment_models.dart';
import 'package:ozie/screens/distributor/distributor_received_tab.dart';
import 'package:ozie/screens/distributor/distributor_settings_tab.dart';
import 'package:ozie/screens/distributor/distributor_shell.dart';
import 'package:ozie/screens/distributor/manage/retailer_form_history_screen.dart';
import 'package:ozie/screens/distributor/manage/retailer_form_models.dart';
import 'package:ozie/screens/distributor/order_tracking_tab.dart';

void main() {
  test('FulfillPage.fromJson parses both dispatch and dispatch-orders payloads',
      () {
    final nested = FulfillPage.fromJson({
      'orders': [
        {
          'order_id': 42,
          'invoice_number': 'INV-0042',
          'invoice_status': 'Approved',
          'total': 4800.0,
          'retailer': {'name': 'Sharma Kirana', 'city': 'Pune'},
          'payment': {'status': 'Paid', 'method': 'UPI'},
          'dispatch': {'status': 'Pending'},
          'invoice': {'available': true, 'pdf_url': 'https://example.com/a.pdf'},
        },
      ],
      'pagination': {
        'page': 1,
        'limit': 15,
        'total': 1,
        'total_pages': 1,
        'has_more': false,
      },
    });
    expect(nested.orders, hasLength(1));
    expect(nested.orders.first.canDispatch, isTrue);
    expect(nested.orders.first.retailerName, 'Sharma Kirana');

    final flat = FulfillPage.fromJson({
      'orders': [
        {
          'order_id': 55,
          'invoice_number': 'INV-0055',
          'retailer_name': 'Patel Mart',
          'city': 'Surat',
          'total_amount': 3200.5,
          'payment_status': 'Pending',
          'payment_method': 'Credit',
          'invoice_pdf': 'https://example.com/b.pdf',
          'formatted_date': '10 Nov 2026, 08:15 PM',
        },
      ],
      'pagination': {
        'current_page': 2,
        'limit': 15,
        'total_items': 25,
        'total_pages': 2,
        'has_next': false,
      },
    });
    expect(flat.pagination.page, 2);
    expect(flat.pagination.total, 25);
    expect(flat.orders, hasLength(1));
    final fo = flat.orders.first;
    expect(fo.title, 'INV-0055');
    expect(fo.retailerName, 'Patel Mart');
    expect(fo.city, 'Surat');
    expect(fo.total, 3200.5);
    expect(fo.invoiceAvailable, isTrue);
    expect(fo.canDispatch, isTrue);
  });

  test('RetailerFormPage.fromJson parses alternative list and pagination keys',
      () {
    final page = RetailerFormPage.fromJson({
      'retailer_forms': [
        {
          'id': 12,
          'shop_name': 'Ganesh Stores',
          'salesman_name': 'Amit',
          'city': 'Nashik',
          'final_status': 'pending',
        },
      ],
      'pagination': {
        'current_page': 2,
        'total_items': 8,
        'total_pages': 2,
      },
    });
    expect(page.page, 2);
    expect(page.total, 8);
    expect(page.totalPages, 2);
    expect(page.forms.first.salesmanName, 'Amit');
  });

  testWidgets('OrderTrackingTab dispatch mode shows search and filter tabs',
      (tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(body: OrderTrackingTab(mode: 'dispatch')),
      ),
    );
    await tester.pump();

    expect(find.text('Invoice, retailer or city'), findsOneWidget);
    expect(find.text('All'), findsOneWidget);
    expect(find.text('Dispatched'), findsOneWidget);
    expect(find.text('Pending'), findsOneWidget);

    await tester.pump(const Duration(seconds: 31));
  });

  testWidgets('DistributorReceivedScreen and RetailerFormHistoryScreen render',
      (tester) async {
    await tester.pumpWidget(
      const MaterialApp(home: DistributorReceivedScreen()),
    );
    await tester.pump();
    expect(find.text('Received History'), findsOneWidget);

    await tester.pumpWidget(
      const MaterialApp(home: RetailerFormHistoryScreen()),
    );
    await tester.pump();
    expect(find.text('Retailer Form History'), findsOneWidget);

    await tester.pump(const Duration(seconds: 31));
  });

  testWidgets('DistributorSettingsTab shows Dispatch Orders History',
      (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: DistributorSettingsTab(onOpenDispatch: () {}),
        ),
      ),
    );
    await tester.pump();

    expect(find.text('Dispatch Orders History'), findsOneWidget);

    await tester.pump(const Duration(seconds: 31));
  });

  testWidgets('Tapping Dispatch in DistributorShell opens Dispatch Orders',
      (tester) async {
    const session = Session(
      user: AppUser(id: 1, name: 'Dist', userType: 'distributor'),
      nextScreen: 'dashboard',
      inquirySubmitted: false,
      retailerFormFilled: 1,
    );
    await tester.pumpWidget(
      const MaterialApp(home: DistributorShell(session: session)),
    );
    await tester.pump();

    await tester.tap(find.text('Dispatch'));
    await tester.pump();

    expect(find.text('Dispatch Orders'), findsOneWidget);
    expect(find.byType(OrderTrackingTab), findsOneWidget);

    await tester.pump(const Duration(seconds: 31));
  });
}
