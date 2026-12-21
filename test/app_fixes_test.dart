import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:ozie/core/debug_log.dart';
import 'package:ozie/core/models.dart';
import 'package:ozie/screens/distributor/core/distributor_fulfillment_models.dart';
import 'package:ozie/screens/distributor/distributor_settings_tab.dart';
import 'package:ozie/screens/distributor/distributor_shell.dart';
import 'package:ozie/screens/distributor/manage/manage_models.dart';
import 'package:ozie/screens/distributor/manage/manage_schemes_screen.dart';
import 'package:ozie/screens/distributor/manage/retailer_form_models.dart';
import 'package:ozie/screens/distributor/order_tracking_tab.dart';

void main() {
  setUp(DebugLog.clear);

  testWidgets('DebugBoxOverlay hides LOG pill by default', (tester) async {
    expect(kShowDebugBox, isFalse);

    await tester.pumpWidget(
      const MaterialApp(
        home: DebugBoxOverlay(
          child: Scaffold(body: Center(child: Text('App screen'))),
        ),
      ),
    );

    DebugLog.log('startup message', tag: 'APP');
    await tester.pump();

    expect(find.text('App screen'), findsOneWidget);
    expect(find.textContaining('LOG'), findsNothing);
  });

  test('BroadcastOverview.fromJson parses broadcasts and pagination', () {
    final ov = BroadcastOverview.fromJson({
      'category_counts': {'ALL': 12, 'A': 5},
      'broadcasts': [
        {
          'id': 42,
          'target_mode': 'category',
          'target_categories': 'A,B',
          'recipient_count': 7,
          'title': 'Scheme Alert',
          'body': 'Special offer this week',
          'created_at': '2026-12-01 10:30:00',
        },
      ],
      'pagination': {'page': 2, 'limit': 20, 'total': 35, 'total_pages': 2},
    });

    expect(ov.categoryCounts['ALL'], 12);
    expect(ov.categoryCounts['A'], 5);
    expect(ov.page, 2);
    expect(ov.totalPages, 2);
    expect(ov.total, 35);
    expect(ov.items, hasLength(1));
    expect(ov.items.first.title, 'Scheme Alert');
    expect(ov.items.first.recipientCount, 7);
  });

  testWidgets(
      'DistributorSettingsTab shows Broadcast Report instead of Whatsapp Report',
      (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: DistributorSettingsTab(onOpenDispatch: () {}),
        ),
      ),
    );
    await tester.pump();

    expect(find.text('Broadcast Report'), findsOneWidget);
    expect(find.text('Whatsapp Report'), findsNothing);
    expect(find.text('WhatsApp Report'), findsNothing);

    // Let Dio's connect/receive timers settle in FakeAsync.
    await tester.pump(const Duration(seconds: 31));
  });

  test('BroadcastItem.fromJson normalizes category and individual modes', () {
    final catUpper = BroadcastItem.fromJson({
      'id': 1,
      'target_mode': 'CATEGORY',
      'target_categories': 'A,B',
      'title': 'Cat msg',
      'body': 'Hello',
    });
    expect(catUpper.targetMode, 'category');
    expect(catUpper.isCategory, isTrue);
    expect(catUpper.isIndividual, isFalse);

    final catInferred = BroadcastItem.fromJson({
      'id': 2,
      'target_mode': '',
      'categories': ['C'],
      'title': 'Cat inferred',
      'body': 'Hello',
    });
    expect(catInferred.targetMode, 'category');
    expect(catInferred.targetCategories, 'C');

    final indInferred = BroadcastItem.fromJson({
      'id': 3,
      'target_mode': '',
      'target_retailer_ids': '101,102',
      'title': 'Ind msg',
      'body': 'Hi',
    });
    expect(indInferred.targetMode, 'individual');
    expect(indInferred.isIndividual, isTrue);
    expect(indInferred.isCategory, isFalse);

    final indExplicit = BroadcastItem.fromJson({
      'id': 4,
      'target_mode': 'INDIVIDUAL',
      'retailer_id': 55,
      'title': 'Ind single',
      'body': 'Hi',
    });
    expect(indExplicit.targetMode, 'individual');
    expect(indExplicit.targetRetailerIds, '55');
  });

  test('RetailerFormPage.fromJson parses retailer-form-history response', () {
    final page = RetailerFormPage.fromJson({
      'summary': {'total': 1},
      'forms': [
        {
          'id': 9,
          'shop_name': 'Shree Traders',
          'license_vendor_name': 'Ramesh',
          'contact_number': '9876543210',
          'city': 'Pune',
          'state': 'MH',
          'final_status': 'approved',
        },
      ],
      'pagination': {'page': 1, 'limit': 5, 'total': 1, 'total_pages': 1},
    });
    expect(page.total, 1);
    expect(page.forms, hasLength(1));
    expect(page.forms.first.title, 'Shree Traders');
    expect(page.forms.first.finalStatus, 'approved');
  });

  testWidgets('ManageSchemesScreen does not render Add Scheme button',
      (tester) async {
    await tester.pumpWidget(
      const MaterialApp(home: ManageSchemesScreen()),
    );
    await tester.pump();

    expect(find.text('Add Scheme'), findsNothing);
    expect(find.byType(FloatingActionButton), findsNothing);

    await tester.pump(const Duration(seconds: 31));
  });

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

  testWidgets('Tapping Dispatch button in DistributorShell opens Dispatch Orders',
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
