import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:ozie/core/api_client.dart';
import 'package:ozie/core/invoice_models.dart';
import 'package:ozie/core/models.dart';
import 'package:ozie/core/push_service.dart';
import 'package:ozie/core/retailer_service.dart';
import 'package:ozie/core/router.dart';
import 'package:ozie/screens/notifications_screen.dart';
import 'package:ozie/screens/salesman/salesman_collections_screen.dart';
import 'package:ozie/screens/salesman/salesman_dsr_tab.dart';
import 'package:ozie/screens/salesman/salesman_home_tab.dart';
import 'package:ozie/screens/salesman/salesman_models.dart';
import 'package:ozie/screens/salesman/salesman_orders_screen.dart';
import 'package:ozie/screens/salesman/salesman_place_order_screen.dart';
import 'package:ozie/screens/salesman/salesman_portfolio_screen.dart';
import 'package:ozie/screens/salesman/salesman_retailer_overview_section.dart';
import 'package:ozie/screens/salesman/salesman_service.dart';
import 'package:ozie/screens/salesman/salesman_settings_tab.dart';
import 'package:ozie/screens/salesman/salesman_shell.dart';
import 'package:ozie/screens/schemes_screen.dart';

void main() {
  const session = Session(
    user: AppUser(
      id: 7,
      name: 'Ravi Kumar',
      email: 'ravi@example.com',
      mobile: '9876543210',
      userType: 'salesman',
    ),
    nextScreen: 'dashboard',
    inquirySubmitted: false,
    retailerFormFilled: 0,
  );

  test('screenFor routes salesman userType to SalesmanShell', () {
    expect(screenFor(session), isA<SalesmanShell>());
    expect(PushService.notificationsRoute, SalesmanService.notificationsRoute);
  });

  testWidgets(
      'SalesmanShell renders Today Tasks strip, 5 default dashboard tiles, Today Overview, Latest Booked Orders, and Settings footer tab',
      (tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: SalesmanShell(session: session),
      ),
    );
    await tester.pump();

    // Header
    expect(find.text('Ozie'), findsOneWidget);

    // Top Today's Tasks section (replaces Active DSR card, no + Assign button)
    expect(find.text("Today's Tasks"), findsOneWidget);
    expect(find.text('+ Assign'), findsNothing);

    // 5 Default Dashboard Tiles (Voice Order and Notifications excluded)
    expect(find.text('Place Orders'), findsOneWidget);
    expect(find.text('View Orders'), findsOneWidget);
    expect(find.text('Portfolio'), findsOneWidget);
    expect(find.text('Collections'), findsOneWidget);
    expect(find.text('DSR & Visits'), findsOneWidget);
    expect(find.text('Voice Order'), findsNothing);
    expect(find.text('Notifications'), findsNothing);

    // Footer tabs: Home, DSR, Schemes, Settings (and NOT Profile)
    expect(find.text('Home'), findsOneWidget);
    expect(find.text('DSR'), findsOneWidget);
    expect(find.text('Schemes'), findsOneWidget);
    expect(find.text('Settings'), findsOneWidget);
    expect(find.text('Profile'), findsNothing);

    // Scroll down to verify Today's Overview and Latest Booked Orders
    await tester.drag(find.byType(ListView).first, const Offset(0, -400));
    await tester.pump();

    expect(find.text("Today's Overview"), findsOneWidget);
    expect(find.text('ORDERS'), findsOneWidget);
    expect(find.text('SALES'), findsOneWidget);
    expect(find.text('DUE PAY'), findsOneWidget);
    expect(find.text('Latest Booked Orders'), findsOneWidget);

    // Let pending Dio/plugin timers settle cleanly.
    await tester.pump(const Duration(seconds: 31));
  });

  testWidgets(
      'SalesmanDsrTab renders Daily Visit dashboard, Filter Tasks dropdowns, Record New Visit modes, Retailer Onboarding Form, and Assigned Outlets',
      (tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: SalesmanDsrTab(session: session),
        ),
      ),
    );
    await tester.pump();

    expect(find.text('Duty Offline'), findsOneWidget);
    expect(find.text('Daily Visit & Retailer Form'), findsOneWidget);
    expect(find.text('Daily Visit'), findsOneWidget);
    expect(find.text('Retailer Form'), findsOneWidget);
    expect(find.text('Assigned Outlets'), findsOneWidget);

    expect(find.text("TODAY'S VISITS"), findsOneWidget);
    expect(find.text("TODAY'S COLLECTION"), findsOneWidget);
    expect(find.text('Assigned Tasks'), findsOneWidget);
    expect(find.text('0 FOUND'), findsOneWidget);
    expect(find.text('Filter Tasks'), findsOneWidget);
    expect(
        find.text('No tasks found with the selected filters.'), findsOneWidget);

    // Expand Filter Tasks -> verify Date / Status / Priority dropdowns + Apply/Reset
    await tester.tap(find.text('Filter Tasks'));
    await tester.pump();
    expect(find.text('DATE'), findsOneWidget);
    expect(find.text('Today'), findsOneWidget);
    expect(find.text('STATUS'), findsOneWidget);
    expect(find.text('All Status'), findsOneWidget);
    expect(find.text('PRIORITY'), findsOneWidget);
    expect(find.text('All Priority'), findsOneWidget);
    expect(find.text('Apply'), findsOneWidget);
    expect(find.text('Reset'), findsOneWidget);

    // Scroll to Record New Visit
    await tester.drag(find.byType(ListView).first, const Offset(0, -700));
    await tester.pump();
    expect(find.text('Record New Visit'), findsOneWidget);
    expect(find.text('RELATION'), findsOneWidget);
    expect(find.text('ORDER'), findsOneWidget);
    expect(find.text('PAYMENT'), findsOneWidget);
    expect(find.text('Tap to Capture'), findsOneWidget);
    expect(find.text('Save Visit Data'), findsOneWidget);

    // Tap ORDER -> shows 2. SHOP TYPE + EXISTING
    await tester.ensureVisible(find.text('ORDER'));
    await tester.pump();
    await tester.tap(find.text('ORDER'));
    await tester.pump();
    expect(find.text('EXISTING'), findsOneWidget);

    // Tap PAYMENT -> hides EXISTING and shows Payment Mode, Amount Collected, Pending Invoice
    await tester.ensureVisible(find.text('PAYMENT'));
    await tester.pump();
    await tester.tap(find.text('PAYMENT'));
    await tester.pump();
    expect(find.text('EXISTING'), findsNothing);
    expect(find.text('Select Mode'), findsOneWidget);
    expect(find.text('-- Search and Select Retailer First --'), findsOneWidget);

    // Fill Retailer, Payment Mode, Amount Collected, Remarks and Save Visit Data
    await tester.enterText(
      find.widgetWithText(TextField, 'Search ID, Shop Name, or Name...'),
      'Sharma Kirana',
    );
    await tester.pump();

    await tester.ensureVisible(find.text('Select Mode'));
    await tester.pump();
    await tester.tap(find.text('Select Mode'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Cash').last);
    await tester.pumpAndSettle();

    await tester.enterText(
      find.widgetWithText(TextField, '0.00'),
      '1500',
    );
    await tester.enterText(
      find.widgetWithText(TextField, 'Visit notes...'),
      'Collected against invoice',
    );
    await tester.ensureVisible(find.text('Save Visit Data'));
    await tester.pump();
    await tester.tap(find.text('Save Visit Data'));
    await tester.pump();

    expect(find.text("Today's Recorded Visits"), findsOneWidget);
    expect(find.text('Sharma Kirana'), findsOneWidget);
    expect(find.text('1'), findsOneWidget);
    expect(find.text('₹1,500'), findsNWidgets(2));

    // Scroll back to top and switch to Retailer Form tab
    await tester.drag(find.byType(ListView).first, const Offset(0, 1200));
    await tester.pump();

    await tester.tap(find.text('Retailer Form'));
    await tester.pump();
    expect(find.text('Retailer Onboarding Form'), findsOneWidget);
    expect(find.text('Basic Details'), findsOneWidget);
    expect(find.text('Ravi Kumar'), findsOneWidget);

    // Verify Location, Photo Documentation, Business Info, Scoring, Submit are built
    await tester.drag(find.byType(ListView).first, const Offset(0, -900));
    await tester.pump();
    expect(find.text('USE CURRENT GPS LOCATION'), findsOneWidget);
    expect(find.text('SEARCH SHOP ADDRESS & FETCH GPS'), findsOneWidget);

    await tester.drag(find.byType(ListView).first, const Offset(0, -1400));
    await tester.pump();
    expect(find.text('Photo Documentation'), findsOneWidget);
    expect(find.text('Business Info'), findsOneWidget);
    expect(find.text('Scoring (1-5)'), findsOneWidget);
    expect(find.text('Stock Holding'), findsOneWidget);
    expect(find.text('Submit Retailer Form'), findsOneWidget);

    // Scroll back to top and switch to Assigned Outlets tab
    await tester.drag(find.byType(ListView).first, const Offset(0, 2600));
    await tester.pump();
    await tester.tap(find.text('Assigned Outlets').first);
    await tester.pump();
    expect(find.text('Search shop, owner, city or mobile...'), findsOneWidget);

    await tester.pump(const Duration(seconds: 31));
  });

  testWidgets(
      'SchemesScreen renders Active Offers & Schemes table, chips, search bar, and empty state',
      (tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: SchemesScreen(
            embedded: true,
            initialData: RetailerSchemesPage(totalOffers: 0, offers: []),
          ),
        ),
      ),
    );
    await tester.pump();

    expect(find.text('Dashboard'), findsOneWidget);
    expect(find.text('Active Offers'), findsOneWidget);
    expect(find.text('Active Offers & Schemes'), findsOneWidget);
    expect(
      find.text('Search product, offer, gift or brand...'),
      findsOneWidget,
    );

    expect(find.text('All'), findsOneWidget);
    expect(find.text('Credit'), findsOneWidget);
    expect(find.text('Flat/Case'), findsOneWidget);
    expect(find.text('Lifting Disc'), findsOneWidget);
    expect(find.text('Lifting Free'), findsOneWidget);

    expect(find.text('TYPE'), findsOneWidget);
    expect(find.text('OFFER NAME'), findsOneWidget);
    expect(find.text('BENEFIT'), findsOneWidget);
    expect(find.text('PRODUCT/BRAND'), findsOneWidget);
    expect(find.text('MIN QTY / AMT'), findsOneWidget);
    expect(find.text('EXPIRES'), findsOneWidget);
    expect(find.text('ACTION'), findsOneWidget);
    expect(find.text('No active offers currently'), findsOneWidget);
  });

  testWidgets(
      'SchemesScreen filters by chip and search and triggers Apply callback',
      (tester) async {
    int? appliedProductId;
    String? appliedProductName;

    const page = RetailerSchemesPage(
      totalOffers: 2,
      offers: [
        RetailerSchemeOffer(
          id: 1,
          schemeTitle: 'Winter Discount',
          schemeType: 'DISCOUNT',
          benefit: '5% OFF',
          productId: 12,
          productName: 'Classic Malt',
          minRequirement: '10 Cases',
          daysLeft: 6,
        ),
        RetailerSchemeOffer(
          id: 2,
          schemeTitle: 'Case Saver',
          schemeType: 'FLAT',
          benefit: '₹50/Case',
          productId: 24,
          productName: 'Premium Reserve',
          minRequirement: '5 Cases',
          daysLeft: 2,
          isExpiringSoon: true,
        ),
      ],
    );

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SchemesScreen(
            embedded: true,
            initialData: page,
            onApply: ({productId, productName}) {
              appliedProductId = productId;
              appliedProductName = productName;
            },
          ),
        ),
      ),
    );
    await tester.pump();

    expect(find.text('Winter Discount'), findsOneWidget);
    expect(find.text('Case Saver'), findsOneWidget);

    await tester.tap(find.text('Flat/Case').first);
    await tester.pump();
    expect(find.text('Winter Discount'), findsNothing);
    expect(find.text('Case Saver'), findsOneWidget);

    await tester.ensureVisible(find.text('Apply'));
    await tester.pump();
    await tester.tap(find.text('Apply'));
    await tester.pump();
    expect(appliedProductId, 24);
    expect(appliedProductName, 'Premium Reserve');
  });

  testWidgets(
      'Salesman notifications bell opens NotificationsScreen wired to v1/salesman/notifications',
      (tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: SalesmanShell(session: session),
      ),
    );
    await tester.pump();

    await tester.tap(find.byTooltip('Notifications'));
    await tester.pumpAndSettle();

    final screen =
        tester.widget<NotificationsScreen>(find.byType(NotificationsScreen));
    expect(screen.route, 'v1/salesman/notifications');

    final parsed = RetailerService.parseNotifications({
      'success': true,
      'data': {
        'summary': {'unread_count': 1},
        'notifications': [
          {
            'id': 101,
            'title': 'New Retailer Assigned',
            'message': 'Sharma Kirana has been assigned to your route.',
            'is_read': 0,
            'created_at': '2026-12-08 10:30:00',
          },
        ],
      },
    });
    expect(parsed.unreadCount, 1);
    expect(parsed.notifications, hasLength(1));
    expect(parsed.notifications.first.title, 'New Retailer Assigned');

    await tester.pump(const Duration(seconds: 31));
  });

  test('SalesmanDashboard.fromJson parses all six dashboard sections', () {
    final dashboard = SalesmanDashboard.fromJson({
      'assigned_outlets_count': 12,
      'today_overview': {
        'orders_count': 4,
        'sales_amount': 24500,
        'due_pay_amount': 6800,
        'date': '2026-12-08',
      },
      'daily_tasks': [
        {
          'id': 11,
          'title': 'Collect Invoice Payment',
          'shop_name': 'Sharma Kirana',
          'priority': 'high',
          'status': 'pending',
          'due_date': '2026-12-08',
        },
      ],
      'latest_booked_orders': [
        {
          'order_id': 201,
          'order_number': 'ORD-201',
          'retailer_name': 'Gupta Mart',
          'city': 'Delhi',
          'total': 12500,
          'status': 'Approved',
          'created_at': '2026-12-08',
        },
      ],
      'pending_payments_preview': {
        'total_amount': 6800,
        'total_count': 1,
        'items': [
          {
            'invoice_id': 301,
            'invoice_number': 'INV-301',
            'retailer_name': 'Verma Stores',
            'due_amount': 6800,
            'due_date': '2026-12-05',
            'is_overdue': true,
            'status_label': 'Overdue',
          },
        ],
      },
      'notifications': {'unread_count': 3, 'total_count': 9},
      'quick_actions': [
        {
          'key': 'place_order',
          'title': 'Book Order',
          'subtitle': 'Create New PO',
          'badge_count': 2,
        },
        {
          'key': 'portfolio',
          'title': 'My Outlets',
          'subtitle': 'Assigned Retailers',
        },
      ],
    });

    expect(dashboard.assignedOutletsCount, 12);
    expect(dashboard.todayOverview.ordersCount, 4);
    expect(dashboard.todayOverview.salesAmount, 24500);
    expect(dashboard.todayOverview.duePayAmount, 6800);
    expect(dashboard.dailyTasks, hasLength(1));
    expect(dashboard.dailyTasks.first.title, 'Collect Invoice Payment');
    expect(dashboard.latestBookedOrders, hasLength(1));
    expect(dashboard.latestBookedOrders.first.retailerName, 'Gupta Mart');
    expect(dashboard.pendingPaymentsPreview, hasLength(1));
    expect(dashboard.pendingPaymentsTotal, 6800);
    expect(dashboard.pendingPaymentsPreview.first.isOverdue, isTrue);
    expect(dashboard.notifications.unreadCount, 3);
    expect(dashboard.quickActions, hasLength(2));
  });

  testWidgets(
      'SalesmanHomeTab renders dashboard API data for overview, tasks, booked orders, pending payments, and quick actions',
      (tester) async {
    int unreadNotified = 0;
    final dashboard = SalesmanDashboard.fromJson({
      'assigned_outlets_count': 8,
      'today_overview': {
        'orders_count': 5,
        'sales_amount': 18500,
        'due_pay_amount': 4200,
      },
      'daily_tasks': [
        {
          'id': 1,
          'title': 'Follow up order',
          'shop_name': 'City Supermart',
          'status': 'pending',
          'priority': 'high',
        },
        {
          'id': 2,
          'title': 'Collect payment',
          'shop_name': 'Metro Traders',
          'status': 'completed',
          'priority': 'medium',
        },
      ],
      'latest_booked_orders': [
        {
          'order_id': 99,
          'order_number': 'ORD-99',
          'retailer_name': 'City Supermart',
          'total': 9500,
          'status': 'Booked',
        },
      ],
      'pending_payments_preview': [
        {
          'invoice_id': 55,
          'invoice_number': 'INV-55',
          'retailer_name': 'Metro Traders',
          'due_amount': 4200,
          'is_overdue': true,
          'status_label': 'Overdue',
        },
      ],
      'notifications': {'unread_count': 4},
      'quick_actions': [
        {
          'key': 'place_order',
          'title': 'Place Orders',
          'subtitle': 'Book Retailer Order',
        },
        {
          'key': 'portfolio',
          'title': 'Portfolio',
          'subtitle': 'Retailers & Outlets',
        },
      ],
    });

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SalesmanHomeTab(
            session: session,
            initialDashboard: dashboard,
            onOpenDsr: () {},
            onDashboardLoaded: (d) =>
                unreadNotified = d.notifications.unreadCount,
          ),
        ),
      ),
    );
    await tester.pump();

    expect(unreadNotified, 4);
    expect(find.text("Today's Tasks"), findsOneWidget);
    expect(find.byType(PageView), findsOneWidget);
    expect(find.text('Follow up order'), findsOneWidget);
    expect(find.text('5'), findsOneWidget);
    expect(find.text('₹18,500'), findsOneWidget);
    expect(find.text('₹4,200'), findsWidgets);

    await tester.drag(find.byType(ListView).first, const Offset(0, -500));
    await tester.pump();
    expect(find.text('City Supermart'), findsWidgets);
    expect(find.text('Booked'), findsOneWidget);

    await tester.drag(find.byType(ListView).first, const Offset(0, -500));
    await tester.pump();
    expect(find.text('Pending Payments'), findsOneWidget);
    expect(find.text('Metro Traders'), findsOneWidget);
    expect(find.text('Overdue'), findsOneWidget);
  });

  test(
      'SalesmanDashboard.fromJson parses formatted due pay strings and falls back from pending payments',
      () {
    final formattedOverview = SalesmanDashboard.fromJson({
      'today_overview': {
        'orders_count': '0',
        'sales_amount': '₹0',
        'due_pay': '₹18,750',
      },
    });
    expect(formattedOverview.todayOverview.duePayAmount, 18750);
    expect(formattedOverview.pendingPaymentsTotal, 18750);

    final fromPendingTotal = SalesmanDashboard.fromJson({
      'today_overview': {
        'orders_count': 0,
        'sales_amount': 0,
        'due_pay_amount': 0,
      },
      'pending_payments_total': '18,750.00',
    });
    expect(fromPendingTotal.todayOverview.duePayAmount, 18750);
    expect(fromPendingTotal.pendingPaymentsTotal, 18750);

    final fromPendingItems = SalesmanDashboard.fromJson({
      'today': {
        'orders': 0,
        'sales': 0,
      },
      'pending_payments_preview': [
        {
          'invoice_id': 971,
          'retailer_name': 'Retailer A',
          'invoice_total': '20,000',
          'paid_amount': '1,250',
        },
      ],
    });
    expect(fromPendingItems.todayOverview.duePayAmount, 18750);
    expect(fromPendingItems.pendingPaymentsTotal, 18750);
    expect(fromPendingItems.pendingPaymentsPreview.first.dueAmount, 18750);

    final nestedMapDue = SalesmanDashboard.fromJson({
      'summary': {
        'outstanding_amount': {'amount': '18,750'},
      },
    });
    expect(nestedMapDue.todayOverview.duePayAmount, 18750);
  });

  testWidgets(
      'SalesmanHomeTab displays DUE PAY from pendingPaymentsTotal fallback when today_overview due is 0',
      (tester) async {
    final dashboard = SalesmanDashboard.fromJson({
      'today_overview': {
        'orders_count': 0,
        'sales_amount': 0,
        'due_pay_amount': 0,
      },
      'pending_payments_preview': {
        'total_amount': '18,750',
        'total_count': 1,
        'items': [
          {
            'invoice_id': 971,
            'invoice_number': 'INV-971',
            'retailer_name': 'Sharma Kirana',
            'due_amount': '₹18,750',
          },
        ],
      },
    });

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SalesmanHomeTab(
            session: session,
            initialDashboard: dashboard,
            onOpenDsr: () {},
          ),
        ),
      ),
    );
    await tester.pump();

    await tester.drag(find.byType(ListView).first, const Offset(0, -400));
    await tester.pump();

    expect(find.text('DUE PAY'), findsOneWidget);
    expect(find.text('₹18,750'), findsWidgets);
  });

  test('Salesman place-order route and model parsing work', () {
    expect(SalesmanService.placeOrderRoute, 'v1/salesman/orders/place-order');

    final product = SalesmanOrderProduct.fromJson({
      'id': 12,
      'name': 'Classic Malt',
      'brand': 'Ozie',
      'unit_size': '750ml',
      'billing_case': '1,250.00',
      'mrp_case': '1,400.00',
      'available_stock': 20,
      'has_scheme': true,
    });
    expect(product.id, 12);
    expect(product.name, 'Classic Malt');
    expect(product.price, 1250);
    expect(product.mrp, 1400);
    expect(product.hasScheme, isTrue);

    final line = SalesmanOrderLine(product: product, quantity: 3);
    expect(line.lineTotal, 3750);
    expect(line.toOrderJson(), {
      'product_id': 12,
      'quantity': 3,
      'product_quantity': 3,
      'price': 1250.0,
      'unit_price': 1250.0,
    });

    final result = SalesmanPlaceOrderResult.fromResponse({
      'success': true,
      'message': 'Order booked for retailer.',
      'data': {
        'order_id': 501,
        'order_number': 'PO-N-0001-00501',
        'retailer_name': 'Sharma Kirana',
        'total_amount': '3,750.00',
        'items_count': 1,
        'payment_method': 'Credit',
        'order_status': 'Pending',
      },
    });
    expect(result.orderId, 501);
    expect(result.orderNumber, 'PO-N-0001-00501');
    expect(result.retailerName, 'Sharma Kirana');
    expect(result.totalAmount, 3750);
    expect(result.itemsCount, 1);
    expect(result.paymentMethod, 'Credit');
    expect(result.status, 'Pending');
  });

  testWidgets(
      'SalesmanHomeTab Place Orders tile opens SalesmanPlaceOrderScreen',
      (tester) async {
    const dashboard = SalesmanDashboard();
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SalesmanHomeTab(
            session: session,
            initialDashboard: dashboard,
            onOpenDsr: () {},
          ),
        ),
      ),
    );
    await tester.pump();

    await tester.tap(find.text('Place Orders'));
    await tester.pumpAndSettle();

    expect(find.byType(SalesmanPlaceOrderScreen), findsOneWidget);
    await tester.pump(const Duration(seconds: 31));
  });

  testWidgets(
      'SalesmanHomeTab excludes Voice Order and Notifications from dashboard quick actions',
      (tester) async {
    final dashboard = SalesmanDashboard.fromJson({
      'quick_actions': [
        {
          'key': 'place_order',
          'title': 'Place Orders',
          'subtitle': 'Book Retailer Order',
        },
        {
          'key': 'voice_order',
          'title': 'Voice Order',
          'subtitle': 'Speak & Order AI',
        },
        {
          'key': 'dsr_visits',
          'title': 'DSR & Visits',
          'subtitle': 'Daily Visit Report',
        },
        {
          'key': 'notifications',
          'title': 'Notifications',
          'subtitle': 'Alerts & Updates',
        },
      ],
    });

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SalesmanHomeTab(
            session: session,
            initialDashboard: dashboard,
            onOpenDsr: () {},
          ),
        ),
      ),
    );
    await tester.pump();

    expect(find.text('Place Orders'), findsOneWidget);
    expect(find.text('DSR & Visits'), findsOneWidget);
    expect(find.text('Voice Order'), findsNothing);
    expect(find.text('Speak & Order AI'), findsNothing);
    expect(find.text('Notifications'), findsNothing);
    expect(find.text('Alerts & Updates'), findsNothing);
  });

  testWidgets(
      'SalesmanPlaceOrderScreen renders Place Orders form layout, lets salesman pick retailer, add products via Add Product sheet, choose payment & notes, and place order',
      (tester) async {
    int? submittedRetailerId;
    List<SalesmanOrderLine>? submittedItems;
    String? submittedPaymentMethod;
    String? submittedOrderNotes;
    String? submittedBillAddress;

    const formData = SalesmanPlaceOrderFormData(
      retailers: [
        SalesmanAddress(
          retailerId: 42,
          shopName: 'Sharma Kirana',
          ownerName: 'Mukesh Sharma',
          contactNumber: '9876543210',
          fullAddress: '12 Main Road',
          areaLocality: 'Sector 4',
          city: 'Delhi',
          state: 'Delhi',
          pincode: '110001',
          latitude: 28.61,
          longitude: 77.20,
          outletType: 'Retailer',
          finalStatus: 'approved',
          tlReviewStatus: 'approved',
        ),
      ],
      categories: [
        ProductCategory(id: 3, name: 'Beverages'),
      ],
      products: [
        SalesmanOrderProduct(
          id: 9,
          name: 'Gold Reserve',
          brand: 'Ozie',
          categoryId: 3,
          unitSize: '1L',
          units: 1,
          price: 500,
          mrp: 550,
          discountPct: 9,
          availableStock: 15,
          isAvailable: true,
          hasScheme: true,
          schemes: [
            ProductScheme(id: 1, schemeTitle: 'Bulk Bonus', minQty: 7),
          ],
        ),
      ],
    );

    await tester.pumpWidget(
      MaterialApp(
        home: SalesmanPlaceOrderScreen(
          session: session,
          initialData: formData,
          onPlaceOrder: ({
            required retailerId,
            required items,
            required paymentMethod,
            required orderNotes,
            required billAddress,
            required billCity,
            required billState,
            required billPincode,
            required billContact,
            required shippingName,
            required shippingAddress,
            required shippingCity,
            required shippingState,
            required shippingPincode,
            required shippingContact,
          }) async {
            submittedRetailerId = retailerId;
            submittedItems = items;
            submittedPaymentMethod = paymentMethod;
            submittedOrderNotes = orderNotes;
            submittedBillAddress = billAddress;
            return const SalesmanPlaceOrderResult(
              orderId: 900,
              orderNumber: 'ORD-900',
              retailerName: 'Sharma Kirana',
              totalAmount: 1000,
              itemsCount: 1,
              paymentMethod: 'Cash',
              status: 'Pending',
              message: 'Order placed successfully.',
            );
          },
        ),
      ),
    );
    await tester.pump();

    // Header & initial empty state cards match Place Orders UI
    expect(find.text('Place Orders'), findsOneWidget);
    expect(find.byTooltip('Refresh'), findsOneWidget);
    expect(find.text('Retailer / Outlet'), findsOneWidget);
    expect(find.text('Select'), findsOneWidget);
    expect(find.text('Tap to select retailer or outlet'), findsOneWidget);
    expect(find.text('Order Items (0)'), findsOneWidget);
    expect(find.text('Add Product'), findsOneWidget);
    expect(find.text('No products added yet'), findsOneWidget);
    expect(find.text('Tap Add Product to pick items from catalog'),
        findsOneWidget);
    expect(find.text('Payment & Notes'), findsOneWidget);
    expect(find.text('Payment Method'), findsOneWidget);
    expect(find.text('Credit'), findsOneWidget);
    expect(find.text('Cash on Delivery'), findsOneWidget);
    expect(find.text('Cash'), findsOneWidget);
    expect(find.text('Online'), findsOneWidget);
    expect(find.text('Order Notes (Optional)'), findsOneWidget);
    expect(find.text('0 units · 0 items'), findsOneWidget);
    expect(find.text('₹0.00'), findsOneWidget);

    // Pick retailer
    await tester.tap(find.text('Tap to select retailer or outlet'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Sharma Kirana'));
    await tester.pumpAndSettle();

    expect(find.text('Sharma Kirana'), findsOneWidget);
    expect(find.text('Change'), findsOneWidget);

    // Open Add Product -> opens Catalog UI matching CatalogScreen + CatalogTab
    await tester.tap(find.text('Add Product'));
    await tester.pumpAndSettle();
    expect(find.text('Catalog'), findsOneWidget);
    expect(find.byTooltip('Search'), findsOneWidget);
    expect(find.byTooltip('Cart'), findsOneWidget);
    expect(find.text('All'), findsOneWidget);
  
    expect(find.text('Ozie'), findsWidgets);
    expect(find.byIcon(Icons.tune_rounded), findsOneWidget);
    expect(find.text('Gold Reserve'), findsOneWidget);
    expect(find.text('9% OFF'), findsOneWidget);
    expect(find.text('₹500'), findsOneWidget);
    expect(find.text('₹550'), findsOneWidget);
    expect(find.text('Stock 15'), findsOneWidget);

    // Filter sheet works inside Catalog picker
    await tester.tap(find.byIcon(Icons.tune_rounded));
    await tester.pumpAndSettle();
    expect(find.text('Filters'), findsOneWidget);
    expect(find.text('Beverages'), findsOneWidget);
    await tester.tap(find.text('Apply'));
    await tester.pumpAndSettle();

    // Add 2 units using ProductQtyButton (+)
    await tester.tap(find.byIcon(Icons.add));
    await tester.pumpAndSettle();
    await tester.tap(find.byIcon(Icons.add));
    await tester.pumpAndSettle();

    // Open Cart from top-right icon and tap Done to return to Place Orders
    await tester.tap(find.byTooltip('Cart'));
    await tester.pumpAndSettle();
    expect(find.text('Cart (1 item)'), findsOneWidget);
    await tester.tap(find.text('Done'));
    await tester.pumpAndSettle();

    expect(find.text('Order Items (1)'), findsOneWidget);
    expect(find.text('Gold Reserve'), findsOneWidget);
    expect(find.text('2 units · 1 item'), findsOneWidget);
    expect(find.text('₹1,000.00'), findsWidgets);

    // Choose Cash payment method & enter notes
    await tester.ensureVisible(find.text('Cash'));
    await tester.pump();
    await tester.tap(find.text('Cash'));
    await tester.pump();

    await tester.ensureVisible(find.byType(TextField));
    await tester.pump();
    await tester.enterText(find.byType(TextField), 'Deliver before 5 PM');
    await tester.pump();

    // Submit order
    await tester.tap(find.widgetWithText(FilledButton, 'Place Order'));
    await tester.pumpAndSettle();

    expect(submittedRetailerId, 42);
    expect(submittedItems?.length, 1);
    expect(submittedItems?.first.quantity, 2);
    expect(submittedPaymentMethod, 'Cash');
    expect(submittedOrderNotes, 'Deliver before 5 PM');
    expect(submittedBillAddress, '12 Main Road');
    expect(find.text('Order Placed!'), findsOneWidget);
    expect(find.text('ORD-900'), findsOneWidget);

    await tester.tap(find.text('Done'));
    await tester.pumpAndSettle();
  });

  test('SalesmanService.getDashboard recovers cleanly from 500 server error',
      () async {
    final dash = await SalesmanService.getDashboard(
      salesmanId: 7,
      fetchDashboard: () async {
        throw ApiException('Server error. Please try again.', statusCode: 500);
      },
      fetchTasks: () async => const [
        DsrAssignedTask(
          id: 11,
          title: 'Visit Metro Mart',
          shopName: 'Metro Mart',
          priority: 'high',
          status: 'pending',
        ),
      ],
      fetchOrders: () async => const SalesmanOrdersPage(
        orders: [
          SalesmanApprovedOrder(
            orderId: 901,
            orderNumber: 'ORD-901',
            retailerName: 'Metro Mart',
            total: 4500,
          ),
        ],
      ),
      fetchCollections: () async => const SalesmanCollectionsPage(
        summary: SalesmanCollectionsSummary(
          totalDue: 1200,
          pendingCount: 1,
        ),
        items: [
          SalesmanCollectionItem(
            orderId: 900,
            invoiceId: 50,
            invoiceNumber: 'INV-50',
            shopName: 'Metro Mart',
            dueAmount: 1200,
            paymentStatus: 'Pending',
          ),
        ],
      ),
      fetchAddresses: () async => const SalesmanAddressPage(
        salesmanId: 7,
        salesmanName: 'Ravi Kumar',
        total: 8,
        page: 1,
        limit: 1,
        addresses: [],
      ),
    );

    expect(dash.assignedOutletsCount, 8);
    expect(dash.dailyTasks.length, 1);
    expect(dash.dailyTasks.first.title, 'Visit Metro Mart');
    expect(dash.latestBookedOrders.length, 1);
    expect(dash.latestBookedOrders.first.orderNumber, 'ORD-901');
    expect(dash.pendingPaymentsPreview.length, 1);
    expect(dash.pendingPaymentsTotal, 1200);
    expect(dash.todayOverview.duePayAmount, 1200);
  });

  testWidgets('SalesmanHomeTab hides + Assign and renders without error banner on 500 fallback',
      (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SalesmanHomeTab(
            session: session,
            onOpenDsr: () {},
            dashboardLoader: () => SalesmanService.getDashboard(
              salesmanId: 7,
              fetchDashboard: () async {
                throw ApiException('Server error. Please try again.',
                    statusCode: 500);
              },
              fetchTasks: () async => const [
                DsrAssignedTask(
                  id: 11,
                  title: 'Visit Metro Mart',
                  shopName: 'Metro Mart',
                  priority: 'high',
                  status: 'pending',
                ),
              ],
              fetchOrders: () async => const SalesmanOrdersPage(),
              fetchCollections: () async => const SalesmanCollectionsPage(),
              fetchAddresses: () async => const SalesmanAddressPage(
                salesmanId: 7,
                salesmanName: 'Ravi Kumar',
                total: 4,
                page: 1,
                limit: 1,
                addresses: [],
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('+ Assign'), findsNothing);
    expect(find.text('Salesman Details'), findsNothing);
    expect(find.text('Server error. Please try again.'), findsNothing);
    expect(find.text('Visit Metro Mart'), findsOneWidget);

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SalesmanSettingsTab(
            session: session,
            onOpenDsr: () {},
            onOpenSchemes: () {},
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Salesman Details'), findsNothing);
    await tester.pump(const Duration(seconds: 31));
  });

  test('SalesmanService portfolio, orders, and collections recover from 500 errors',
      () async {
    final portfolio = await SalesmanService.getPortfolio(
      fetchPortfolio: () async {
        throw ApiException('Server error. Please try again.', statusCode: 500);
      },
      fetchAddresses: () async => {
        'success': true,
        'data': {
          'total': 1,
          'addresses': [
            {
              'retailer_id': 42,
              'shop_name': 'Metro Mart',
              'city': 'Delhi',
              'final_status': 'approved',
            },
          ],
        },
      },
    );
    expect(portfolio.items.length, 1);
    expect(portfolio.items.first.shopName, 'Metro Mart');

    final orders = await SalesmanService.getApprovedOrders(
      fetchOrders: () async {
        throw ApiException('Server error. Please try again.', statusCode: 500);
      },
      fetchInvoices: () async => const InvoicesPage(
        totalItems: 1,
        invoices: [
          InvoiceListItem(
            id: 77,
            invoiceNumber: 'INV-77',
            customerName: 'Metro Mart',
            subtotal: 3500,
            paymentStatus: 'Pending',
          ),
        ],
      ),
    );
    expect(orders.orders.length, 1);
    expect(orders.orders.first.invoiceNumber, 'INV-77');
    expect(orders.orders.first.total, 3500);

    final collections = await SalesmanService.getCollections(
      fetchCollections: () async {
        throw ApiException('Server error. Please try again.', statusCode: 500);
      },
      fetchInvoices: () async => const InvoicesPage(
        totalItems: 1,
        invoices: [
          InvoiceListItem(
            id: 77,
            invoiceNumber: 'INV-77',
            customerName: 'Metro Mart',
            subtotal: 3500,
            paymentStatus: 'Pending',
          ),
        ],
      ),
    );
    expect(collections.items.length, 1);
    expect(collections.items.first.dueAmount, 3500);
  });

  testWidgets(
      'Salesman Orders, Portfolio, and Collections screens hide Server error on 500',
      (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: SalesmanOrdersScreen(
          session: session,
          loader: ({
            int page = 1,
            int limit = 20,
            String search = '',
            String startDate = '',
            String endDate = '',
          }) async {
            throw ApiException('Server error. Please try again.',
                statusCode: 500);
          },
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Server error. Please try again.'), findsNothing);

    await tester.pumpWidget(
      MaterialApp(
        home: SalesmanPortfolioScreen(
          session: session,
          loader: ({
            int page = 1,
            int limit = 20,
            String search = '',
            String status = '',
            String category = '',
          }) async {
            throw ApiException('Server error. Please try again.',
                statusCode: 500);
          },
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Server error. Please try again.'), findsNothing);

    await tester.pumpWidget(
      MaterialApp(
        home: SalesmanCollectionsScreen(
          session: session,
          loader: ({
            int page = 1,
            int limit = 20,
            String search = '',
            String status = '',
            String startDate = '',
            String endDate = '',
          }) async {
            throw ApiException('Server error. Please try again.',
                statusCode: 500);
          },
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Server error. Please try again.'), findsNothing);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SalesmanDsrTab(session: session),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Assigned Tasks'), findsOneWidget);
    expect(find.text('Assign'), findsNothing);
  });

  test('SalesmanService.getRetailerOverview builds overview from API fallbacks',
      () async {
    final overview = await SalesmanService.getRetailerOverview(
      fetchOverview: () async {
        throw ApiException('Endpoint not found.', statusCode: 404);
      },
      fetchRetailers: () async => const [
        SalesmanPortfolioItem(
          retailerId: 2,
          shopName: 'Rohit and sons',
          mobile: '8178405377',
          city: 'Delhi',
          status: 'active',
          creditLimit: 50000,
          currentBalance: 12000,
          overdueAmount: 3000,
        ),
      ],
      fetchOrders: () async => const SalesmanOrdersPage(
        orders: [
          SalesmanApprovedOrder(
            orderId: 501,
            orderNumber: 'ORD-501',
            retailerId: 2,
            retailerName: 'Rohit and sons',
            total: 15000,
            orderStatus: 'Approved',
          ),
        ],
      ),
      fetchInvoices: () async => const InvoicesPage(
        totalItems: 1,
        invoices: [
          InvoiceListItem(
            id: 601,
            invoiceNumber: 'INV-601',
            customerName: 'Rohit and sons',
            subtotal: 15000,
            paymentStatus: 'Pending',
          ),
        ],
      ),
      fetchCollections: () async => const SalesmanCollectionsPage(
        items: [
          SalesmanCollectionItem(
            orderId: 501,
            invoiceId: 601,
            invoiceNumber: 'INV-601',
            retailerId: 2,
            shopName: 'Rohit and sons',
            dueAmount: 12000,
            paymentStatus: 'Pending',
          ),
        ],
      ),
    );

    expect(overview.mappedRetailers.length, 1);
    expect(overview.selectedRetailer?.shopName, 'Rohit and sons');
    expect(overview.creditLimit, 50000);
    expect(overview.availableCredit, 38000);
    expect(overview.orders.length, 1);
    expect(overview.invoices.length, 1);
    expect(overview.pendingPayments.length, 1);
    expect(overview.resolvedPeriodOrdersCount, 1);
    expect(overview.resolvedPeriodSalesAmount, 15000);
  });

  testWidgets(
      'DSR Retailer Overview tab renders video-matched layout, SHOW options, and Filters panel',
      (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SalesmanDsrTab(session: session),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('Retailer\nOverview'));
    await tester.pumpAndSettle();

    expect(find.text('SALESMAN ESSENTIALS'), findsOneWidget);
    expect(find.text('Retailer Business Overview'), findsOneWidget);
    expect(find.text('SELECT MAPPED RETAILER'), findsOneWidget);
    expect(find.text('Open retailer'), findsOneWidget);
    expect(find.text('Clear selection'), findsOneWidget);

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: ListView(
            children: [
              SalesmanRetailerOverviewSection(
                session: session,
                initialData: const SalesmanRetailerOverviewData(
                  mappedRetailers: [
                    SalesmanPortfolioItem(
                      retailerId: 2,
                      accountId: 9,
                      distributorName: 'Savex2',
                      shopName: 'Rohit and sons',
                      mobile: '8178405377',
                      city: 'Delhi',
                      status: 'active',
                      creditLimit: 250000,
                      creditDuration: 15,
                      currentBalance: 250000,
                      overdueAmount: 120000,
                    ),
                  ],
                  selectedRetailer: SalesmanPortfolioItem(
                    retailerId: 2,
                    accountId: 9,
                    distributorName: 'Savex2',
                    shopName: 'Rohit and sons',
                    mobile: '8178405377',
                    city: 'Delhi',
                    status: 'active',
                    creditLimit: 250000,
                    creditDuration: 15,
                    currentBalance: 250000,
                    overdueAmount: 120000,
                  ),
                  creditLimit: 250000,
                  currentBalance: 250000,
                  overdueAmount: 120000,
                  availableCredit: 0,
                  totalOrders: 170,
                  totalOrderValue: 5066367.45,
                  totalInvoices: 75,
                  totalPaid: 1308309.72,
                  pendingPaymentsCount: 103,
                  creditDurationDays: 15,
                  orders: [
                    SalesmanApprovedOrder(
                      orderId: 501,
                      orderNumber: 'ORD-501',
                      retailerId: 2,
                      retailerName: 'Rohit and sons',
                      total: 15000,
                    ),
                  ],
                  invoices: [
                    InvoiceListItem(
                      id: 601,
                      invoiceNumber: 'INV-601',
                      customerName: 'Rohit and sons',
                      subtotal: 15000,
                      paymentStatus: 'Pending',
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('1 mapped retailer'), findsOneWidget);
    expect(find.text('Retailer ID 2'), findsOneWidget);
    expect(find.text('Account 9'), findsOneWidget);
    expect(find.text('Savex2'), findsOneWidget);
    expect(find.text('Total orders'), findsOneWidget);
    expect(find.text('Total sales'), findsOneWidget);
    expect(find.text('Total paid'), findsOneWidget);
    expect(find.text('Outstanding'), findsOneWidget);
    expect(find.text('CREDIT LIMIT'), findsOneWidget);
    expect(find.text('AVAILABLE CREDIT'), findsOneWidget);
    expect(find.text('CREDIT DURATION'), findsOneWidget);
    expect(find.text('UTILISATION'), findsOneWidget);
    expect(find.text('100.0%'), findsOneWidget);
    expect(find.text('ORDERS IN PERIOD'), findsOneWidget);
    expect(find.text('Period: All dates'), findsOneWidget);
    // Default SHOW is "Overview only"
    expect(find.text('Overview only'), findsWidgets);
    expect(
      find.text(
        'Totals on this page are calculated from all matching records, not only the rows shown.',
      ),
      findsOneWidget,
    );

    // Expand Filters panel and verify presets & controls
    await tester.scrollUntilVisible(
      find.text('Filters'),
      300,
      scrollable: find.byType(Scrollable),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Filters'));
    await tester.pumpAndSettle();
    expect(
      find.text(
        'Filters change the record lists and period totals below. Account totals above always show all time.',
      ),
      findsOneWidget,
    );
    expect(find.text('Today'), findsOneWidget);
    expect(find.text('Last 7 days'), findsOneWidget);
    expect(find.text('Last 30 days'), findsOneWidget);
    expect(find.text('This month'), findsOneWidget);
    expect(find.text('Last month'), findsOneWidget);
    expect(find.text('Apply filters'), findsOneWidget);

    await tester.scrollUntilVisible(
      find.text('Close'),
      300,
      scrollable: find.byType(Scrollable),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Close'));
    await tester.pumpAndSettle();

    // Switch SHOW dropdown to "All records" to reveal transaction rows
    await tester.scrollUntilVisible(
      find.text('SHOW'),
      -300,
      scrollable: find.byType(Scrollable),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Overview only').first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('All records').last);
    await tester.pumpAndSettle();

    await tester.scrollUntilVisible(
      find.text('Orders (1)'),
      300,
      scrollable: find.byType(Scrollable),
    );
    await tester.pumpAndSettle();
    expect(find.text('Orders (1)'), findsOneWidget);
    expect(find.text('Invoices (1)'), findsOneWidget);
    expect(find.text('ORD-501'), findsOneWidget);
    expect(find.text('INV-601'), findsOneWidget);
  });

  test(
      'SalesmanRetailerOverviewData.fromResponse parses nested records and wrapped lists',
      () {
    final parsed = SalesmanRetailerOverviewData.fromResponse({
      'success': true,
      'data': {
        'mapped_retailers': [
          {
            'retailer_id': 2,
            'user_id': 9,
            'shop_name': 'Rohit and sons',
            'status': 'active',
          },
        ],
        'records': {
          'orders': {
            'items': [
              {
                'order_id': 701,
                'order_number': 'ORD-701',
                'invoice_number': 'INV-701',
                'retailer_id': 9,
                'retailer_name': 'Rohit and sons',
                'total_amount': 24000,
                'paid_amount': 10000,
                'due_amount': 14000,
                'order_status': 'Approved',
                'payment_status': 'Partial',
              },
            ],
          },
          'invoices': {
            'rows': [
              {
                'id': 801,
                'invoice_number': 'INV-701',
                'retailer_id': 9,
                'customer_name': 'Rohit and sons',
                'subtotal': 24000,
                'payment_status': 'Partial',
              },
            ],
          },
          'pending_and_overdue_payments': {
            'list': [
              {
                'order_id': 701,
                'invoice_id': 801,
                'invoice_number': 'INV-701',
                'retailer_id': 9,
                'shop_name': 'Rohit and sons',
                'total_amount': 24000,
                'paid_amount': 10000,
                'due_amount': 14000,
                'payment_status': 'Partial',
              },
            ],
          },
          'payments_history': {
            'records': [
              {
                'id': 901,
                'amount': 10000,
                'payment_mode': 'UPI',
                'payment_date': '2026-12-10',
                'invoice_number': 'INV-701',
                'status': 'Paid',
              },
            ],
          },
          'collections_list': [
            {
              'order_id': 701,
              'invoice_id': 801,
              'invoice_number': 'INV-701',
              'retailer_id': 9,
              'shop_name': 'Rohit and sons',
              'total_amount': 24000,
              'paid_amount': 10000,
              'due_amount': 14000,
              'payment_status': 'Partial',
            },
          ],
          'visits_history': [
            {
              'id': 11,
              'retailer_id': 2,
              'shop_name': 'Rohit and sons',
              'purpose': 'payment',
              'collection_amount': 10000,
              'visited_at': '2026-12-10 11:00',
            },
          ],
        },
      },
    });

    expect(parsed.orders.length, 1);
    expect(parsed.orders.first.orderNumber, 'ORD-701');
    expect(parsed.invoices.length, 1);
    expect(parsed.invoices.first.invoiceNumber, 'INV-701');
    expect(parsed.pendingPayments.length, 1);
    expect(parsed.pendingPayments.first.dueAmount, 14000);
    expect(parsed.paymentHistory.length, 1);
    expect(parsed.paymentHistory.first.amount, 10000);
    expect(parsed.myCollections.length, 1);
    expect(parsed.visitHistory.length, 1);
  });

  test(
      'SalesmanService.getRetailerOverview hydrates empty overview lists via accountId and derives invoices',
      () async {
    final overview = await SalesmanService.getRetailerOverview(
      fetchOverview: () async => {
        'success': true,
        'data': {
          'mapped_retailers': [
            {
              'retailer_id': 2,
              'account_id': 9,
              'shop_name': 'Rohit & Sons',
              'status': 'active',
              'credit_limit': 100000,
              'current_balance': 15000,
            },
          ],
          'selected_retailer': {
            'retailer_id': 2,
            'account_id': 9,
            'shop_name': 'Rohit & Sons',
            'status': 'active',
            'credit_limit': 100000,
            'current_balance': 15000,
          },
          'total_orders': 1,
          'total_invoices': 1,
        },
      },
      fetchOrders: () async => const SalesmanOrdersPage(
        orders: [
          SalesmanApprovedOrder(
            orderId: 502,
            orderNumber: 'ORD-502',
            invoiceNumber: 'INV-502',
            retailerId: 9,
            retailerName: 'Retailer #9',
            total: 25000,
            paidAmount: 10000,
            dueAmount: 15000,
            paymentStatus: 'Partial',
          ),
        ],
      ),
      fetchInvoices: () async => const InvoicesPage(),
      fetchCollections: () async => const SalesmanCollectionsPage(
        items: [
          SalesmanCollectionItem(
            orderId: 502,
            invoiceId: 602,
            invoiceNumber: 'INV-502',
            retailerId: 9,
            retailerName: 'Retailer #9',
            totalAmount: 25000,
            paidAmount: 10000,
            dueAmount: 15000,
            paymentStatus: 'Partial',
          ),
        ],
      ),
    );

    expect(overview.orders.length, 1);
    expect(overview.orders.first.orderNumber, 'ORD-502');
    expect(overview.invoices.length, 1);
    expect(overview.invoices.first.invoiceNumber, 'INV-502');
    expect(overview.pendingPayments.length, 1);
    expect(overview.pendingPayments.first.dueAmount, 15000);
    expect(overview.paymentHistory.length, 1);
    expect(overview.myCollections.length, 1);
  });

  test(
      'SalesmanRetailerOverviewData.fromResponse parses v1/salesman/retailer-info sections, summary, credit, period and visit collections',
      () {
    final parsed = SalesmanRetailerOverviewData.fromResponse({
      'success': true,
      'data': {
        'retailers': [
          {
            'id': 2,
            'user_id': 9,
            'shop_name': 'Rohit and sons',
            'mobile': '8178405377',
            'city': 'Delhi',
            'status': 'active',
            'credit_limit': '250000.00',
            'credit_duration': 15,
            'current_balance': '180662.82',
          },
        ],
        'selected_retailer_id': 2,
        'overview_scope': 'selected_retailer',
        'retailer': {
          'id': 2,
          'user_id': 9,
          'display_name': 'Rohit and sons',
          'mobile': '8178405377',
          'distributor_name': 'Savex2',
        },
        'credit': {
          'credit_limit': 250000,
          'credit_duration_days': 15,
          'used_or_outstanding': 3758057.73,
          'available_credit': 0,
          'utilization_percent': 100,
        },
        'summary': {
          'total_orders': 170,
          'total_sales': 5066367.45,
          'total_paid': 1308309.72,
          'total_outstanding': 3758057.73,
          'overdue_amount': 2389718.73,
          'pending_payment_count': 103,
          'invoice_count': 75,
        },
        'period': {
          'label': 'Last 30 days',
          'orders': {
            'count': 17,
            'amount': 278476,
            'paid': 0,
            'due': 278476,
          },
        },
        // Top-level unfiltered arrays should be superseded by filtered `sections.*.rows`.
        'orders': [
          {'id': 1, 'total_amount': 100},
          {'id': 2, 'total_amount': 200},
        ],
        'collections': [
          {
            'visit_id': 98,
            'amount': 1500,
            'payment_mode': 'cash',
            'date': '2026-07-15 16:12:33',
            'remarks': 'Done',
          },
        ],
        'sections': {
          'orders': {
            'matched_rows': 17,
            'page_count': 1,
            'rows': [
              {
                'id': 977,
                'order_id': 977,
                'created_at': '2026-12-13 23:28:48',
                'invoice_status': 'Draft',
                'total_amount': 6499,
                'paid_amount': 0,
                'due_amount': 6499,
                'payment_status_label': 'Pending',
              },
            ],
          },
          'invoices': {
            'matched_rows': 1,
            'page_count': 1,
            'rows': [
              {
                'id': 521,
                'order_id': 967,
                'invoice_number': 'PO-20261201-8760',
                'subtotal': '6999.00',
                'payment_status': 'pending',
                'created_at': '2026-12-01 18:13:18',
              },
            ],
          },
          'pending': {
            'matched_rows': 1,
            'page_count': 1,
            'rows': [
              {
                'order_id': 892,
                'invoice_number': 'INV-N-1234-00136',
                'order_date': '2026-09-24 17:48:36',
                'due_date': '2026-10-04',
                'total_amount': 799.92,
                'paid_amount': 0,
                'due_amount': 799.92,
                'payment_status': 'Requested',
                'is_overdue': true,
              },
            ],
          },
          'payments': {
            'matched_rows': 1,
            'page_count': 1,
            'rows': [
              {
                'order_id': 967,
                'invoice_number': 'PO-20261201-8760',
                'amount_paid': 0,
                'payment_status': 'Pending',
                'payment_method': 'Credit',
                'payment_date': '2026-12-01 18:13:18',
                'payment_done_by': 'retailer',
              },
            ],
          },
          'collections': {
            'matched_rows': 1,
            'page_count': 1,
            'rows': [
              {
                'visit_id': 98,
                'amount': 1500,
                'payment_mode': 'cash',
                'date': '2026-07-15 16:12:33',
                'remarks': 'Done',
              },
            ],
          },
          'visits': {
            'matched_rows': 1,
            'page_count': 1,
            'rows': [
              {
                'id': 98,
                'retailer_id': 2,
                'shop_name': 'Rohit and sons',
                'visit_purpose': 'collection',
                'collection_type': 'cash',
                'amount': '1500.00',
                'comments': 'Done',
                'visit_date': '2026-07-15 16:12:33',
              },
            ],
          },
        },
      },
    });

    expect(parsed.selectedRetailer?.retailerId, 2);
    expect(parsed.selectedRetailer?.distributorName, 'Savex2');
    expect(parsed.totalOrders, 170);
    expect(parsed.totalInvoices, 75);
    expect(parsed.totalOrderValue, 5066367.45);
    expect(parsed.totalPaid, 1308309.72);
    expect(parsed.currentBalance, 3758057.73);
    expect(parsed.overdueAmount, 2389718.73);
    expect(parsed.pendingPaymentsCount, 103);
    expect(parsed.creditDurationDays, 15);
    expect(parsed.resolvedCreditUtilisationPct, 100);
    expect(parsed.resolvedPeriodOrdersCount, 17);
    expect(parsed.resolvedPeriodSalesAmount, 278476);
    expect(parsed.resolvedPeriodPaidAmount, 0);
    expect(parsed.resolvedPeriodOutstandingAmount, 278476);
    expect(parsed.orders.length, 1);
    expect(parsed.orders.first.orderNumber, 'ORD-977');
    expect(parsed.orders.first.orderStatus, 'Draft');
    expect(parsed.invoices.length, 1);
    expect(parsed.pendingPayments.length, 1);
    expect(parsed.paymentHistory.length, 1);
    expect(parsed.paymentHistory.first.status, 'Pending');
    expect(parsed.myCollections.length, 1);
    expect(parsed.myCollections.first.displayTitle, 'Visit #98');
    expect(parsed.myCollections.first.paidAmount, 1500);
    expect(parsed.myCollections.first.paymentMethod, 'cash');
    expect(parsed.myCollections.first.isPaid, isTrue);
    expect(parsed.visitHistory.length, 1);
    expect(parsed.visitHistory.first.purposeLabel, 'Payment collection');
    expect(parsed.visitHistory.first.remarks, 'Done');
    expect(parsed.visitHistory.first.paymentMode, 'cash');
  });
}
