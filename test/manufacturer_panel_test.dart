import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'package:ozie/core/api_client.dart';
import 'package:ozie/core/models.dart';
import 'package:ozie/core/router.dart';
import 'package:ozie/screens/manufacturer/manufacturer_admin_models.dart';
import 'package:ozie/screens/manufacturer/manufacturer_admin_screens.dart';
import 'package:ozie/screens/manufacturer/manufacturer_home_tab.dart';
import 'package:ozie/screens/manufacturer/manufacturer_models.dart';
import 'package:ozie/screens/manufacturer/manufacturer_report_models.dart';
import 'package:ozie/screens/manufacturer/manufacturer_reports_tab.dart';
import 'package:ozie/screens/manufacturer/manufacturer_returns_models.dart';
import 'package:ozie/screens/manufacturer/manufacturer_returns_screen.dart';
import 'package:ozie/screens/manufacturer/manufacturer_screens.dart';
import 'package:ozie/screens/manufacturer/manufacturer_service.dart';
import 'package:ozie/screens/manufacturer/manufacturer_shell.dart';

void main() {
  const session = Session(
    user: AppUser(
      id: 41,
      name: 'Zebronics India Pvt Ltd',
      email: 'zebronics@example.com',
      userType: 'manufacturer',
    ),
    nextScreen: 'dashboard',
    inquirySubmitted: false,
    retailerFormFilled: 0,
  );

  test('screenFor routes manufacturer userType to ManufacturerShell', () {
    final w = screenFor(session);
    expect(w, isA<ManufacturerShell>());
  });

  test('ManufacturerReportData parses summary, products, orders, and trends',
      () {
    final report = ManufacturerReportData.fromResponse({
      'success': true,
      'data': {
        'filters': {'period_label': 'Last 3 Months'},
        'summary': {
          'total_orders': 18,
          'total_sales': 245000,
          'total_units_sold': 76,
          'outstanding_amount': 12000,
        },
        'top_products': [
          {
            'product_name': 'Acer Monitor',
            'brand': 'Acer',
            'total_quantity': 12,
            'total_revenue': 54000,
          },
        ],
        'recent_orders': [
          {
            'invoice_number': 'INV-2026-001',
            'distributor_name': 'North Distributor',
            'amount': 15000,
            'order_status': 'Received',
          },
        ],
        'monthly_sales': [
          {'month': '2026-10', 'sales': 80000, 'orders': 6},
        ],
      },
    });

    expect(report.periodLabel, 'Last 3 Months');
    expect(report.totalOrders, 18);
    expect(report.totalSales, 245000);
    expect(report.unitsSold, 76);
    expect(report.outstandingAmount, 12000);
    expect(report.topProducts.single.name, 'Acer Monitor');
    expect(report.topProducts.single.quantity, 12);
    expect(report.recentOrders.single.number, 'INV-2026-001');
    expect(report.months.single.label, '2026-10');
  });

  test(
      'ManufacturerService.getDashboard hydrates stock and brand totals from manage/products fallback on 404',
      () async {
    final d = await ManufacturerService.getDashboard(
      fallbackName: 'Zebronics India Pvt Ltd',
      fetchDashboard: () async {
        throw ApiException('Endpoint not found.', statusCode: 404);
      },
      fetchInventory: () async => (
        ownerName: 'Zebronics India Pvt Ltd',
        ownerCode: 'ZEB01',
        items: const [
          ManufacturerInventoryItem(
            id: 1,
            name: 'Acer Monitor 24"',
            brand: 'Acer',
            stock: 100,
            billingCase: 142188.19,
          ),
          ManufacturerInventoryItem(
            id: 2,
            name: 'ASUS Router AX',
            brand: 'ASUS',
            stock: 100,
            billingCase: 88625.08,
          ),
        ],
      ),
    );

    expect(d.manufacturerName, 'Zebronics India Pvt Ltd');
    expect(d.businessOverview.manufacturerStockUnits, 200);
    expect(d.brands.length, 2);
    expect(d.brands.first.name, 'Acer');
    expect(d.brands.last.name, 'ASUS');
  });

  test(
      'ManufacturerDashboardData.fromResponse parses live v1/manufacturer/dashboard payload',
      () {
    final parsed = ManufacturerDashboardData.fromResponse({
      'success': true,
      'data': {
        'manufacturer': {
          'manufacturer_id': 1,
          'name': 'Zebronics India Pvt Ltd',
          'manufacturer_code': 'ZEB',
        },
        'greeting': 'Good afternoon',
        'business_overview': {
          'total_orders': 1,
          'total_order_value': 0,
          'today_orders': 0,
          'today_order_value': 0,
          'ready_for_dispatch': 0,
          'dispatched_orders': 0,
          'received_orders': 1,
          'manufacturer_stock_units': 2450,
          'manufacturer_stock_value': 89464916,
        },
        'mapped_network': {
          'counts': {
            'retailers': 1,
            'distributors': 1,
            'salesmen': 1,
            'total_users': 3,
          },
        },
        'brands_inventory': [
          {
            'name': 'Acer',
            'manufacturer_stock': {'units': 451, 'value': 14218819},
            'total_inventory_value': 14218819,
            'color': '#F4F7FB',
          },
          {
            'name': 'ASUS',
            'manufacturer_stock': {'units': 223, 'value': 8862508},
            'total_inventory_value': 8862508,
            'color': '#E8F5E9',
          },
        ],
        'recent_orders': [
          {
            'id': 4,
            'invoice_number_display': 'INV-N-1234-00002',
            'distributor_name': 'Karma Bhutia',
            'order_date_display': '25 Aug 2026, 03:59 PM',
            'amount': 0,
            'order_status': 'Received',
            'payment_status': 'Paid',
          },
        ],
      },
    });

    expect(parsed.manufacturerName, 'Zebronics India Pvt Ltd');
    expect(parsed.greeting, 'Good afternoon');
    expect(parsed.businessOverview.receivedOrders, 1);
    expect(parsed.businessOverview.manufacturerStockUnits, 2450);
    expect(parsed.businessOverview.manufacturerStockValue, 89464916);
    expect(parsed.mappedNetwork.mappedRetailers, 1);
    expect(parsed.mappedNetwork.mappedDistributors, 1);
    expect(parsed.mappedNetwork.mappedSalesmen, 1);
    expect(parsed.mappedNetwork.totalMappedUsers, 3);
    expect(parsed.brands.length, 2);
    expect(parsed.brands.first.name, 'Acer');
    expect(parsed.brands.first.stockUnits, 451);
    expect(parsed.brands.first.colorHex, '#F4F7FB');
    expect(parsed.recentOrders.length, 1);
    expect(parsed.recentOrders.first.displayCode, '#INV-N-1234-00002');
    expect(parsed.recentOrders.first.createdAt, '25 Aug 2026, 03:59 PM');
  });

  test(
      'ManufacturerOrdersPage, ManufacturerOrderDetailData, and ManufacturerDispatchPage parse live API payloads',
      () {
    final ordersPage = ManufacturerOrdersPage.fromResponse({
      'success': true,
      'data': {
        'summary': {
          'total_invoices': 1,
          'total_cases': 2,
          'paid_invoices': 1,
          'realized_value': 29998,
        },
        'filters': [
          {'key': 'all', 'title': 'All', 'count': 1},
          {'key': 'paid', 'title': 'Paid', 'count': 1},
          {'key': 'pending', 'title': 'Pending', 'count': 0},
        ],
        'table': {
          'rows': [
            {
              'id': 4,
              'invoice_number': 'INV-N-1234-00002',
              'display_number': 'INV-N-1234-00002',
              'party_name': 'Karma Bhutia',
              'city': 'Delhi',
              'order_date_display': '25 Aug 2026, 03:59 PM',
              'total_cases': 2,
              'amount': 29998,
              'order_status': 'Received',
              'payment_status': 'Paid',
              'invoice_url': 'https://demo.orderezee.com/generate-invoice-pdf.php?inv=INV-N-1234-00002',
            },
          ],
        },
        'pagination': {'page': 1, 'total': 1, 'has_more': false},
      },
    });

    expect(ordersPage.totalInvoices, 1);
    expect(ordersPage.realizedValue, 29998);
    expect(ordersPage.filterCounts['paid'], 1);
    expect(ordersPage.orders.first.city, 'Delhi');
    expect(ordersPage.orders.first.invoiceUrl, contains('INV-N-1234-00002'));

    final detail = ManufacturerOrderDetailData.fromResponse({
      'success': true,
      'data': {
        'order': {
          'id': 4,
          'display_number': 'INV-N-1234-00002',
          'party_name': 'Karma Bhutia',
          'amount': 29998,
        },
        'items': [
          {
            'id': '4',
            'product_name': 'Hammer (ZEB BT 702RUCF)',
            'product_code': 'PRD-0084',
            'display_quantity': 1,
            'display_unit_price': 0,
            'display_line_total': 0,
          },
        ],
      },
    });
    expect(detail.items.length, 1);
    expect(detail.items.first.productName, 'Hammer (ZEB BT 702RUCF)');

    final dispatchPage = ManufacturerDispatchPage.fromResponse({
      'success': true,
      'data': {
        'selected_tab': 'retailer',
        'tabs': [
          {'key': 'distributor', 'title': 'Distributor Orders', 'count': 0},
          {'key': 'retailer', 'title': 'Retailer Orders', 'count': 195},
          {'key': 'schemes', 'title': 'Paper Schemes', 'count': 0},
        ],
        'summary': {
          'open_orders': 195,
          'total_cases': 280,
          'order_value': 6512256.7,
          'paid_orders': 37,
        },
        'table': {
          'rows': [
            {
              'id': 979,
              'display_number': 'ORDER-979',
              'party_name': 'Jibby Kollanoor',
              'city': 'New Delhi',
              'order_date_display': '14 Dec 2026, 10:52 AM',
              'amount': 6499,
              'order_status': 'Pending',
              'payment_status': 'Unpaid',
              'actions': [
                {'key': 'dispatch', 'enabled': true},
              ],
            },
          ],
        },
        'pagination': {'page': 1, 'total': 195, 'has_more': true},
      },
    });
    expect(dispatchPage.selectedTab, 'retailer');
    expect(dispatchPage.tabs.length, 3);
    expect(dispatchPage.openOrders, 195);
    expect(dispatchPage.orders.first.canDispatch, isTrue);
    expect(dispatchPage.orders.first.displayCode, '#ORDER-979');
    expect(dispatchPage.hasMore, isTrue);
  });

  testWidgets(
      'ManufacturerShell keeps standard Ozie header/footer and ManufacturerHomeTab places Quick Actions at the very top',
      (tester) async {
    const dashboard = ManufacturerDashboardData(
      manufacturerName: 'Zebronics India Pvt Ltd',
      businessOverview: ManufacturerBusinessOverview(
        totalOrders: 1,
        totalOrderValue: 0,
        todaysOrders: 0,
        todaysOrderValue: 0,
        readyForDispatch: 0,
        dispatchedOrders: 0,
        receivedOrders: 1,
        manufacturerStockUnits: 2450,
        manufacturerStockValue: 89464916,
      ),
      mappedNetwork: ManufacturerMappedNetwork(
        mappedRetailers: 1,
        mappedDistributors: 1,
        mappedSalesmen: 1,
        totalMappedUsersOverride: 3,
      ),
      brands: [
        ManufacturerBrandSummary(name: 'Acer', inventoryValue: 14218819),
        ManufacturerBrandSummary(name: 'ASUS', inventoryValue: 8862508),
      ],
      recentOrders: [
        ManufacturerDistributorOrder(
          orderId: 2,
          invoiceNumber: 'INV-N-1234-00002',
          amount: 0,
          createdAt: '2026-08-25 15:59:00',
          orderStatus: 'Received',
          paymentStatus: 'Paid',
          distributorName: 'Karma Bhutia',
        ),
      ],
    );

    tester.view.physicalSize = const Size(412, 915);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      const MaterialApp(
        home: ManufacturerShell(
          session: session,
          initialDashboard: dashboard,
        ),
      ),
    );
    await tester.pump();

    // Standard header & bottom nav footer
    expect(find.text('Ozie'), findsOneWidget);
    expect(find.text('Home'), findsOneWidget);
    expect(find.text('Reports'), findsOneWidget);
    expect(find.text('Schemes'), findsWidgets);
    expect(find.text('Settings'), findsOneWidget);

    // Workspace Header Card must appear ABOVE Quick Actions
    final workspaceFinder = find.text('MANUFACTURER WORKSPACE');
    final quickActionsFinder = find.text('Quick Actions');
    expect(workspaceFinder, findsOneWidget);
    expect(quickActionsFinder, findsOneWidget);
    expect(
      tester.getTopLeft(workspaceFinder).dy <
          tester.getTopLeft(quickActionsFinder).dy,
      isTrue,
    );

    // Quick Action tiles
    expect(find.text('Distributor Orders'), findsOneWidget);
    expect(find.text('Ready to Dispatch'), findsOneWidget);
    expect(find.text('Inventory'), findsOneWidget);
    expect(find.text('Returns'), findsOneWidget);
    expect(find.text('Stock Transfers'), findsOneWidget);

    final homeScroll = find
        .descendant(
          of: find.byType(ManufacturerHomeTab),
          matching: find.byType(Scrollable),
        )
        .first;

    // Scroll down to verify Business Overview, Mapped Network, Brands, and Recent Orders
    await tester.drag(homeScroll, const Offset(0, -500));
    await tester.pump();
    expect(find.text('Business Overview'), findsOneWidget);
    expect(find.text('Total Orders'), findsOneWidget);
    expect(find.text('Manufacturer Stock'), findsOneWidget);
    expect(find.text('2,450'), findsOneWidget);

    await tester.drag(homeScroll, const Offset(0, -450));
    await tester.pump();
    expect(find.text('Mapped Network'), findsOneWidget);
    expect(find.text('Mapped Retailers'), findsOneWidget);
    expect(find.text('Mapped Distributors'), findsOneWidget);
    expect(find.text('Mapped Salesmen'), findsOneWidget);
    expect(find.text('Total Mapped Users'), findsOneWidget);

    await tester.drag(homeScroll, const Offset(0, -450));
    await tester.pump();
    expect(find.text('Your Brands & Inventory'), findsOneWidget);
    expect(find.text('Acer'), findsOneWidget);
    expect(find.text('ASUS'), findsOneWidget);

    await tester.drag(homeScroll, const Offset(0, -350));
    await tester.pump();
    expect(find.text('Recent Distributor Orders'), findsOneWidget);
    expect(find.text('#INV-N-1234-00002'), findsOneWidget);
    expect(find.text('Received'), findsOneWidget);
    expect(find.text('Paid'), findsOneWidget);
    expect(find.text('• Karma Bhutia'), findsOneWidget);

    // Greeting message disappears after 7 seconds
    await tester.pump(const Duration(seconds: 7));
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.text('MANUFACTURER WORKSPACE'), findsNothing);

    await tester.pump(const Duration(seconds: 24));
  });

  testWidgets('every brand inventory card opens its matching overview',
      (tester) async {
    const dashboard = ManufacturerDashboardData(
      manufacturerName: 'Zebronics India Pvt Ltd',
      brands: [
        ManufacturerBrandSummary(name: 'Acer', inventoryValue: 14218819),
        ManufacturerBrandSummary(name: 'ASUS', inventoryValue: 8332618),
      ],
    );
    tester.view.physicalSize = const Size(412, 915);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      const MaterialApp(
        home: ManufacturerShell(
          session: session,
          initialDashboard: dashboard,
        ),
      ),
    );
    await tester.pump();
    final homeScroll = find
        .descendant(
          of: find.byType(ManufacturerHomeTab),
          matching: find.byType(Scrollable),
        )
        .first;
    await tester.drag(homeScroll, const Offset(0, -1800));
    await tester.pump();

    await tester.ensureVisible(find.text('Acer'));
    await tester.drag(homeScroll, const Offset(0, 100));
    await tester.pump();
    await tester.tap(
      find.ancestor(of: find.text('Acer'), matching: find.byType(InkWell)).first,
    );
    await tester.pump();
    expect(find.text('Acer Overview'), findsOneWidget);
    expect(find.text('DISTRIBUTOR INV.'), findsOneWidget);
    expect(find.text('MANUFACTURER INV.'), findsOneWidget);

    await tester.tap(find.byTooltip('Close'));
    await tester.pump();
    await tester.ensureVisible(find.text('ASUS'));
    await tester.drag(homeScroll, const Offset(0, 100));
    await tester.pump();
    await tester.tap(
      find.ancestor(of: find.text('ASUS'), matching: find.byType(InkWell)).first,
    );
    await tester.pump();
    expect(find.text('ASUS Overview'), findsOneWidget);
    await tester.pump(const Duration(seconds: 35));
    await tester.pump();
  });

  testWidgets('Reports navigation opens the manufacturer report page',
      (tester) async {
    const dashboard = ManufacturerDashboardData(
      manufacturerName: 'Zebronics India Pvt Ltd',
      businessOverview: ManufacturerBusinessOverview(
        totalOrders: 18,
        totalOrderValue: 245000,
        manufacturerStockUnits: 76,
        manufacturerStockValue: 500000,
      ),
    );
    tester.view.physicalSize = const Size(412, 915);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      const MaterialApp(
        home: ManufacturerShell(
          session: session,
          initialDashboard: dashboard,
        ),
      ),
    );
    await tester.pump();
    await tester.tap(find.text('Reports'));
    await tester.pump();

    expect(find.text('Business Reports'), findsOneWidget);
    expect(find.text('Overview'), findsOneWidget);
    expect(find.text('Monthly Sales Trend'), findsOneWidget);
    expect(find.text('Last 3 Months'), findsOneWidget);
    expect(find.text('TOTAL SALES'), findsOneWidget);

    await tester.pump(const Duration(seconds: 35));
    await tester.pump();
  });

  testWidgets(
      'ManufacturerOrdersScreen renders video-matched Distributor Purchase Orders header, 2x2 KPI grid, filters, and horizontal table',
      (tester) async {
    tester.view.physicalSize = const Size(412, 915);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      const MaterialApp(
        home: ManufacturerOrdersScreen(
          initialOrders: [
            ManufacturerDistributorOrder(
              orderId: 4,
              invoiceNumber: 'INV-N-1234-00002',
              distributorName: 'Karma Bhutia',
              city: 'Delhi',
              createdAt: '25 Aug 2026, 03:59 PM',
              totalCases: 2,
              amount: 29998,
              orderStatus: 'Received',
              paymentStatus: 'Paid',
              invoiceUrl:
                  'https://demo.orderezee.com/generate-invoice-pdf.php?inv=INV-N-1234-00002',
            ),
          ],
        ),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    expect(find.text('Distributor Purchase Orders'), findsOneWidget);
    expect(find.text('Dashboard'), findsNothing);
    expect(find.text('TOTAL INVOICES'), findsOneWidget);
    expect(find.text('TOTAL CASES'), findsOneWidget);
    expect(find.text('PAID INVOICES'), findsOneWidget);
    expect(find.text('REALIZED VALUE'), findsOneWidget);
    expect(find.text('Received Orders & Invoices'), findsOneWidget);
    expect(find.text('All'), findsOneWidget);
    expect(find.text('Paid'), findsOneWidget);
    expect(find.text('Pending'), findsOneWidget);
    expect(find.text('Invoice Number'), findsOneWidget);
    expect(find.text('Distributor'), findsOneWidget);
    expect(find.text('INV-N-1234-00002'), findsOneWidget);
    expect(find.text('Karma Bhutia'), findsOneWidget);

    await tester.pump(const Duration(seconds: 31));
  });

  test(
      'ManufacturerInventoryPage.fromResponse parses full v1/manufacturer/inventory payload',
      () {
    final page = ManufacturerInventoryPage.fromResponse({
      'success': true,
      'data': {
        'summary': {
          'total_products': 2,
          'total_units': 140,
          'total_value': 250000,
        },
        'filters': [
          {'key': 'all', 'title': 'All', 'count': 2},
          {'key': 'available', 'title': 'Available', 'count': 1},
          {'key': 'hidden', 'title': 'Hidden', 'count': 1},
        ],
        'brands': ['Acer', 'ASUS'],
        'categories': [
          {'id': 10, 'name': 'Monitors'},
          {'id': 11, 'name': 'Routers'},
        ],
        'products': [
          {
            'id': 55,
            'sku': 'PROD-0055',
            'name': 'Acer Nitro 27"',
            'brand': 'Acer',
            'category_id': 10,
            'category_name': 'Monitors',
            'availability_status': 'Available',
            'stock': 40,
            'price': 5000,
            'billing_case': 5000,
            'mrp_case': 6500,
            'mrp_bottle': 650,
            'units': 10,
            'packing_type': 'Units per Case',
            'unit_size': '27 inch',
            'photo': 'nitro.jpg',
            'photo_url': 'https://demo.orderezee.com/uploads/nitro.jpg',
            'details': 'Full HD 165Hz IPS display',
          },
        ],
        'pagination': {
          'page': 1,
          'limit': 50,
          'total': 2,
          'total_pages': 1,
          'has_more': false,
        },
        'permissions': {
          'can_create': true,
          'can_update': true,
          'can_delete': true,
          'can_toggle_status': true,
          'can_add_category': true,
        },
      },
    });

    expect(page.total, 2);
    expect(page.totalStockUnits, 140);
    expect(page.totalStockValue, 250000);
    expect(page.brands, ['Acer', 'ASUS']);
    expect(page.categories.length, 2);
    expect(page.statusCounts['available'], 1);
    expect(page.items.length, 1);
    final item = page.items.first;
    expect(item.sku, 'PROD-0055');
    expect(item.categoryId, 10);
    expect(item.photoUrl, 'https://demo.orderezee.com/uploads/nitro.jpg');
    expect(item.mrpCase, 6500);
    expect(item.units, 10);
    expect(item.unitSize, '27 inch');
    expect(item.details, 'Full HD 165Hz IPS display');
    expect(page.permissions.canCreate, isTrue);
  });

  test(
      'manufacturer inventory response supplies low-stock alerts and stock transfers',
      () {
    final page = ManufacturerInventoryPage.fromResponse({
      'success': true,
      'data': {
        'products': [
          {'id': 1, 'name': 'In-stock Item', 'stock': 80},
        ],
        'low_stock': {
          'count': 1,
          'products': [
            {
              'id': 2,
              'name': 'Low-stock Item',
              'sku': 'LOW-002',
              'stock': 3,
              'is_low_stock': true,
            },
          ],
        },
        'stock_transfers': {
          'items': [
            {
              'transfer_id': 9,
              'transfer_number': 'ST-0009',
              'destination_name': 'Delhi Hub',
              'cases': 12,
              'transfer_status': 'Pending',
              'transfer_date': '2026-12-20',
            },
          ],
        },
      },
    });

    expect(page.lowStockCount, 1);
    expect(page.lowStockItems.single.name, 'Low-stock Item');
    expect(page.stockTransfers, hasLength(1));
    expect(page.stockTransfers.single.title, 'ST-0009');
    expect(page.stockTransfers.single.subtitle, 'Delhi Hub');
    expect(page.stockTransfers.single.quantity, 12);
    expect(page.stockTransfers.single.status, 'Pending');
    expect(
      ManufacturerService.stockTransfersRoute,
      ManufacturerService.stockTransferRoute,
    );
    expect(
      ManufacturerService.stockTransferRoute,
      'v1/manufacturer/stock-transfer',
    );
    expect(
      ManufacturerNetworkAccount.fromJson(
        {'distributor_id': 27, 'company_name': 'Mapped Distributor'},
        defaultRole: 'distributor',
      ).id,
      27,
    );
  });

  testWidgets('low-stock alert applies the low-stock inventory filter',
      (tester) async {
    var requestedLowStockOnly = false;
    const lowStockProduct = ManufacturerInventoryItem(
      id: 33,
      sku: 'LOW-0033',
      name: 'Low Stock Speaker',
      stock: 2,
      isLowStock: true,
    );

    await tester.pumpWidget(
      MaterialApp(
        home: ManufacturerInventoryScreen(
          initialPage: const ManufacturerInventoryPage(),
          inventoryLoader: ({
            String inventoryType = 'manufacturer',
            int page = 1,
            int limit = 50,
            String search = '',
            String brand = '',
            int categoryId = 0,
            String availabilityStatus = '',
            bool lowStockOnly = false,
          }) async {
            requestedLowStockOnly = lowStockOnly;
            return const ManufacturerInventoryPage(
              items: [lowStockProduct],
              lowStockItems: [lowStockProduct],
            );
          },
        ),
      ),
    );
    await tester.pump();

    await tester.tap(find.text('Low Stock Alert'));
    await tester.pumpAndSettle();

    expect(requestedLowStockOnly, isTrue);
    expect(find.text('Low Stock Products'), findsNothing);
    expect(find.text('Low Stock Speaker'), findsOneWidget);
    expect(find.text('Low Stock'), findsOneWidget);
    expect(find.text('1 items'), findsOneWidget);
    await tester.tap(find.text('Low Stock Alert'));
    await tester.pumpAndSettle();
    expect(find.text('Low Stock'), findsNothing);
  });

  testWidgets('stock transfer confirms selected products and quantities',
      (tester) async {
    tester.view.physicalSize = const Size(412, 915);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    const products = [
      ManufacturerInventoryItem(
        id: 21,
        sku: 'SKU-21',
        name: 'Transfer Product',
        stock: 8,
        billingCase: 6499,
      ),
      ManufacturerInventoryItem(
        id: 22,
        name: 'Another Product',
        stock: 4,
        billingCase: 1200,
      ),
    ];
    const distributors = [
      ManufacturerNetworkAccount(
        id: 27,
        name: 'Mapped Distributor',
        role: 'distributor',
      ),
    ];
    int? submittedDistributorId;
    List<ManufacturerStockTransferLine>? submittedItems;

    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => Scaffold(
            body: Center(
              child: TextButton(
                onPressed: () => Navigator.of(context).push<String>(
                  MaterialPageRoute<String>(
                    builder: (_) => ManufacturerStockTransferScreen(
                      products: products,
                      distributors: distributors,
                      onSubmit: ({
                        required int distributorId,
                        required List<ManufacturerStockTransferLine> items,
                      }) async {
                        submittedDistributorId = distributorId;
                        submittedItems = items;
                        return 'Transfer request sent.';
                      },
                    ),
                  ),
                ),
                child: const Text('Open transfer'),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Open transfer'));
    await tester.pumpAndSettle();

    expect(find.text('Request Stock Transfer'), findsOneWidget);
    await tester.tap(find.byType(DropdownButton<int>));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull, reason: 'distributor dropdown');
    await tester.tap(find.text('Mapped Distributor').last);
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull, reason: 'selected distributor');
    await tester.enterText(find.byType(TextField).at(1), '2');
    await tester.tap(find.byType(Checkbox).first);
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull, reason: 'selected products');
    expect(find.text('Products: 1'), findsOneWidget);
    expect(find.text('Total: ₹12,998.00'), findsOneWidget);

    await tester.tap(find.text('Continue'));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull, reason: 'confirm transfer dialog');
    expect(find.text('Confirm Transfer'), findsOneWidget);
    expect(find.text('Transfer Product (x2)'), findsOneWidget);
    await tester.tap(find.text('Proceed'));
    await tester.pumpAndSettle();

    expect(submittedDistributorId, 27);
    expect(submittedItems, hasLength(1));
    expect(submittedItems!.single.productId, 21);
    expect(submittedItems!.single.quantity, 2);
  });

  test('ManufacturerInventoryItem resolves image URLs across API formats', () {
    expect(
      ManufacturerInventoryItem.fromJson({
        'id': 1,
        'name': 'A',
        'photo_url': '',
        'image_url': 'uploads/download (3).jpg',
      }).photoUrl,
      'https://demo.orderezee.com/uploads/download%20(3).jpg',
    );
    expect(
      ManufacturerInventoryItem.fromJson({
        'id': 2,
        'name': 'B',
        'photo': 'uploads/products/laptop-78.jpg',
      }).photoUrl,
      'https://demo.orderezee.com/uploads/products/laptop-78.jpg',
    );
    expect(
      ManufacturerInventoryItem.fromJson({
        'id': 3,
        'name': 'C',
        'image': 'http://demo.orderezee.com/uploads/item%20one.jpg',
      }).photoUrl,
      'https://demo.orderezee.com/uploads/item%20one.jpg',
    );
    expect(
      ManufacturerInventoryItem.fromJson({
        'id': 4,
        'name': 'D',
        'image': 'https://demo.orderezee.com/uploads/item two.jpg',
      }).photoUrl,
      'https://demo.orderezee.com/uploads/item%20two.jpg',
    );
    expect(
      ManufacturerInventoryItem.fromJson({
        'id': 5,
        'name': 'E',
        'product_image': 'bare_file.jpg',
      }).photoUrl,
      'https://demo.orderezee.com/uploads/bare_file.jpg',
    );
    expect(
      ManufacturerInventoryItem.fromJson({
        'id': 6,
        'name': 'F',
        'media': {'url': '//demo.orderezee.com/uploads/pic.png'},
      }).photoUrl,
      'https://demo.orderezee.com/uploads/pic.png',
    );
    expect(
      ManufacturerInventoryItem.fromJson({
        'id': 7,
        'name': 'G',
        'images': [
          {'photo_url': 'upload/products/laptop-79.jpg'},
        ],
      }).photoUrl,
      'https://demo.orderezee.com/uploads/products/laptop-79.jpg',
    );
    expect(
      ManufacturerInventoryItem.fromJson({
        'id': 8,
        'name': 'H',
        'photo': 'products/laptop-78.jpg',
      }).photoUrl,
      'https://demo.orderezee.com/uploads/products/laptop-78.jpg',
    );
  });

  testWidgets(
      'ManufacturerInventoryScreen displays video-matched layout, filters, product image/details, and action buttons',
      (tester) async {
    const samplePage = ManufacturerInventoryPage(
      items: [
        ManufacturerInventoryItem(
          id: 153,
          sku: '0153',
          name: 'ASUS ROG 240W Ultra-Fast Gaming Power Supply Brick',
          brand: 'ASUS',
          manufacturerName: 'Zebronics India Pvt Ltd',
          categoryId: 10,
          categoryName: 'Accessories',
          availabilityStatus: 'Available',
          stock: 59,
          price: 6499,
          billingCase: 6499,
          mrpCase: 8499,
          units: 1,
          unitSize: '1 per case',
          details: '240W Ultra-Fast Gaming Power Supply Brick',
        ),
      ],
      brands: ['Acer', 'ASUS'],
      categories: [
        ManufacturerInventoryCategory(id: 10, name: 'Accessories'),
      ],
      statusCounts: {'all': 1, 'available': 1},
      lowStockCount: 1,
      lowStockItems: [
        ManufacturerInventoryItem(
          id: 84,
          sku: '0084',
          name: 'Hammer (ZEB BT 702RUCF)',
          stock: -7,
          isLowStock: true,
        ),
      ],
      total: 1,
      totalStockUnits: 59,
      totalStockValue: 383441,
    );

    String? requestedType;
    String? requestedBrand;
    var requestedLowStockOnly = false;

    tester.view.physicalSize = const Size(412, 915);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      MaterialApp(
        home: ManufacturerInventoryScreen(
          initialPage: samplePage,
          inventoryLoader: ({
            String inventoryType = 'manufacturer',
            int page = 1,
            int limit = 50,
            String search = '',
            String brand = '',
            int categoryId = 0,
            String availabilityStatus = '',
            bool lowStockOnly = false,
          }) async {
            requestedType = inventoryType;
            requestedBrand = brand;
            requestedLowStockOnly = lowStockOnly;
            if (inventoryType == 'distributor') {
              return const ManufacturerInventoryPage(
                inventoryType: 'distributor',
                brands: ['Zebronics'],
                lowStockCount: 1,
              );
            }
            if (lowStockOnly) {
              return const ManufacturerInventoryPage(
                items: [
                  ManufacturerInventoryItem(
                    id: 84,
                    sku: '0084',
                    name: 'Hammer (ZEB BT 702RUCF)',
                    stock: -7,
                    isLowStock: true,
                  ),
                ],
                lowStockCount: 1,
              );
            }
            return samplePage;
          },
        ),
      ),
    );
    await tester.pump();

    expect(find.text('Manufacturer Inventory'), findsOneWidget);
    expect(find.text('Stock Transfer'), findsOneWidget);
    expect(find.text('Add Product'), findsOneWidget);
    expect(find.text('Low Stock Alert'), findsOneWidget);
    expect(find.text('1 items'), findsOneWidget);
    expect(find.text('All Partners'), findsOneWidget);
    expect(find.text('Distributor'), findsOneWidget);
    expect(find.text('Manufacturer'), findsOneWidget);
    expect(find.text('ASUS ROG 240W Ultra-Fast Gaming Power Supply Brick'),
        findsOneWidget);
    expect(find.text('Stock: 59 cases'), findsOneWidget);
    expect(find.text('SKU: 0153'), findsOneWidget);
    expect(find.text('Zebronics India Pvt Ltd'), findsOneWidget);
    expect(find.text('View'), findsOneWidget);
    expect(find.text('Visible'), findsOneWidget);
    expect(find.text('Edit'), findsOneWidget);
    expect(find.text('Del'), findsOneWidget);
    expect(find.text('Alias'), findsOneWidget);

    // Tap View button on product card -> navigates to Product Details page
    await tester.tap(find.text('View'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.text('Product Details'), findsWidgets);
    expect(find.text('Dashboard'), findsOneWidget);
    expect(find.text('Inventory'), findsOneWidget);
    expect(find.text('SKU: 0153'), findsWidgets);
    expect(find.text('BRAND PARTNER'), findsOneWidget);
    expect(find.text('CURRENT STOCK'), findsOneWidget);
    expect(find.text('PACK SIZE'), findsOneWidget);
    expect(find.text('PACKING'), findsOneWidget);
    expect(find.text('PRICING DETAILS'), findsOneWidget);
    expect(find.text('Description'), findsOneWidget);
    expect(find.text('Back to Inventory'), findsOneWidget);
    expect(find.text('Edit Product'), findsOneWidget);
    await tester.ensureVisible(find.text('Back to Inventory'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Back to Inventory'));
    await tester.pumpAndSettle();
    expect(find.text('Manufacturer Inventory'), findsOneWidget);

    // Low-stock alert applies the endpoint filter and shows matching products.
    await tester.tap(find.text('Low Stock Alert'));
    await tester.pumpAndSettle();
    expect(requestedLowStockOnly, isTrue);
    expect(find.text('Low Stock Products'), findsNothing);
    expect(find.text('Low Stock'), findsOneWidget);
    expect(find.text('Hammer (ZEB BT 702RUCF)'), findsOneWidget);
    await tester.tap(find.text('Low Stock Alert'));
    await tester.pumpAndSettle();
    expect(find.text('Low Stock'), findsNothing);

    // Filter by Brand Partner (Acer)
    final brandBar = find.byWidgetPredicate(
      (w) => w is ListView && w.scrollDirection == Axis.horizontal,
    );
    await tester.scrollUntilVisible(
      find.text('Acer'),
      80,
      scrollable: find.descendant(of: brandBar, matching: find.byType(Scrollable)),
    );
    await tester.tap(find.text('Acer'));
    await tester.pumpAndSettle();
    expect(requestedBrand, 'Acer');

    // Switch to Distributor view
    await tester.tap(find.text('Distributor'));
    await tester.pumpAndSettle();
    expect(requestedType, 'distributor');
    expect(find.text('Distributor Inventory'), findsOneWidget);
    expect(find.text('Stock Transfer'), findsNothing);
    expect(find.text('Add Product'), findsNothing);
    expect(find.text('No products found.'), findsOneWidget);
  });

  testWidgets(
      'ManufacturerOrdersScreen and ManufacturerDispatchOrdersScreen reserve bottom gutter for horizontal table scrollbar',
      (tester) async {
    tester.view.physicalSize = const Size(412, 915);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    const sampleOrder = ManufacturerDistributorOrder(
      orderId: 1,
      invoiceNumber: 'INV-N-1234-00001',
      distributorName: 'Karma Bhutia',
      city: 'Delhi',
      createdAt: '18 Aug 2026, 04:58 PM',
      totalCases: 2,
      amount: 13978,
      orderStatus: 'Received',
      paymentStatus: 'Paid',
    );

    await tester.pumpWidget(
      const MediaQuery(
        data: MediaQueryData(
          size: Size(412, 915),
          padding: EdgeInsets.only(bottom: 48),
        ),
        child: MaterialApp(
          home: ManufacturerOrdersScreen(initialOrders: [sampleOrder]),
        ),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    final hScroll = find.byWidgetPredicate(
      (w) =>
          w is SingleChildScrollView &&
          w.scrollDirection == Axis.horizontal &&
          w.padding == const EdgeInsets.only(bottom: 14),
    );
    expect(hScroll, findsOneWidget);

    await tester.pump(const Duration(seconds: 31));
  });

  test(
      'ManufacturerApprovedReturn infers distributor role, STN labels, and merges detail',
      () {
    final distributorReturn = ManufacturerApprovedReturn.fromJson({
      'return_id': 123,
      'distributor_name': 'SAVEX2',
      'transfer_number': 'TRF-2026-01',
      'reason': 'PRODUCT DAMAGE',
      'credit_amount': '4,200.00',
      'settlement_type': 'Fresh Order / Resend',
      'status': 'Manufacturer Approved',
      'processed_at': '22 May 2026, 05:54 PM',
      'items': [
        {
          'product_name': 'Absolut Vodka',
          'return_quantity': 3,
          'unit_price': 1400,
          'total_value': 4200,
        },
      ],
    });

    expect(distributorReturn.id, 123);
    expect(distributorReturn.isDistributor, isTrue);
    expect(distributorReturn.retailerRole, 'Distributor');
    expect(distributorReturn.retailerName, 'SAVEX2');
    expect(distributorReturn.isStockTransfer, isTrue);
    expect(distributorReturn.documentLabel, 'View STN');
    expect(distributorReturn.displayTitle, 'Transfer Note: TRF-2026-01');
    expect(distributorReturn.isFreshOrderSettlement, isTrue);
    expect(distributorReturn.computedTotalValue, 4200);

    final merged = distributorReturn.mergeWithDetail(
      const ManufacturerApprovedReturn(
        id: 123,
        description: 'Outer carton damaged in transit',
        photoUrl: 'https://demo.orderezee.com/uploads/return-123.jpg',
      ),
    );
    expect(merged.retailerName, 'SAVEX2');
    expect(merged.description, 'Outer carton damaged in transit');
    expect(merged.photoUrl, 'https://demo.orderezee.com/uploads/return-123.jpg');
    expect(merged.items, hasLength(1));
  });

  test('ManufacturerService.classifyReturnDocument handles PDF, images, URLs, and JSON errors',
      () {
    final pdfDoc = ManufacturerService.classifyReturnDocument(
      [0x25, 0x50, 0x44, 0x46, 0x2D, 0x31],
      action: 'invoice_file',
    );
    expect(pdfDoc.isPdf, isTrue);
    expect(pdfDoc.fileExtension, 'pdf');

    final jpgDoc = ManufacturerService.classifyReturnDocument(
      [0xFF, 0xD8, 0xFF, 0xE0],
      action: 'photo',
    );
    expect(jpgDoc.isImage, isTrue);
    expect(jpgDoc.fileExtension, 'jpg');

    final urlDoc = ManufacturerService.classifyReturnDocument(
      utf8.encode(
        '{"success":true,"data":{"photo_url":"https://demo.orderezee.com/r/1.png"}}',
      ),
      contentType: 'application/json',
      action: 'photo',
    );
    expect(urlDoc.isUrl, isTrue);
    expect(urlDoc.url, 'https://demo.orderezee.com/r/1.png');

    expect(
      () => ManufacturerService.classifyReturnDocument(
        utf8.encode('{"success":false,"message":"Photo not found"}'),
        contentType: 'application/json',
        action: 'photo',
      ),
      throwsA(isA<ApiException>()),
    );
  });

  testWidgets(
      'ManufacturerApprovedReturnsScreen renders Returns Hub tabs, inline cards, search, and detail sheet without overflow',
      (tester) async {
    tester.view.physicalSize = const Size(360, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final inProgressItem = const ManufacturerApprovedReturn(
      id: 101,
      invoiceNumber: 'INV-2026-101',
      retailerName: 'ROHIT',
      retailerRole: 'Retailer',
      status: 'Distributor Approved',
      reason: 'Product Damage',
      createdAt: '23 May 2026',
      amount: 28128,
      settlement: 'FRESH ORDER / RESEND',
      items: [
        ManufacturerApprovedReturnLine(
          productName: 'M.T. VANDA London Dry Gin',
          quantity: 2,
          unitPrice: 14064,
          total: 28128,
        ),
      ],
    );

    final approvedItems = const [
      ManufacturerApprovedReturn(
        id: 123,
        invoiceNumber: 'R-2026-123',
        retailerName: 'ROHIT',
        retailerRole: 'Retailer',
        status: 'Manufacturer Approved',
        reason: 'Product Damage',
        description: 'Issue with Products',
        createdAt: '27 May 2026',
        amount: 28128,
        settlement: 'CREDIT NOTE',
        processedAt: '24 Oct 2026, 11:58 AM',
        items: [
          ManufacturerApprovedReturnLine(
            productName: 'M.T. VANDA London Dry Gin',
            quantity: 2,
            unitPrice: 14064,
            total: 28128,
          ),
        ],
      ),
      ManufacturerApprovedReturn(
        id: 124,
        recordTitle: 'TRF-2026-009',
        recordType: 'stock_transfer',
        retailerName: 'SAVEX2',
        retailerRole: 'Distributor',
        status: 'Approved',
        reason: 'Product Damage',
        createdAt: '22 May 2026',
        amount: 4200,
        settlement: 'FRESH ORDER / RESEND',
        processedAt: '22 May 2026, 05:54 PM',
        items: [
          ManufacturerApprovedReturnLine(
            productName: 'Absolut Vodka',
            quantity: 3,
            unitPrice: 1400,
            total: 4200,
          ),
        ],
      ),
    ];

    int? loadedDetailId;
    await tester.pumpWidget(
      MaterialApp(
        home: ManufacturerApprovedReturnsScreen(
          initialShowApproved: false,
          listLoader: ({required bool approved}) async =>
              approved ? approvedItems : [inProgressItem],
          detailLoader: (returnId) async {
            loadedDetailId = returnId;
            return ManufacturerApprovedReturn(
              id: returnId,
              description: 'Verified from detail API',
            );
          },
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Returns Hub'), findsWidgets);
    expect(find.text('In Progress (1)'), findsOneWidget);
    expect(find.text('Approved (2)'), findsOneWidget);
    expect(find.text('RETAILER: ROHIT'), findsOneWidget);
    expect(find.text('DISTRIBUTOR APPROVED'), findsOneWidget);
    expect(find.text('Photo'), findsOneWidget);
    expect(find.text('Document'), findsOneWidget);
    expect(find.text('REJECT'), findsOneWidget);
    expect(find.text('APPROVE'), findsOneWidget);

    await tester.tap(find.text('Approved (2)'));
    await tester.pumpAndSettle();

    expect(find.text('MANUFACTURER APPROVED'), findsOneWidget);
    expect(find.text('CREDIT NOTE'), findsOneWidget);
    expect(find.text('24 Oct 2026, 11:58 AM'), findsOneWidget);
    expect(find.text('DISTRIBUTOR: SAVEX2'), findsOneWidget);
    expect(find.text('View STN'), findsOneWidget);

    await tester.tap(find.text('Invoice R-2026-123'));
    await tester.pumpAndSettle();

    expect(loadedDetailId, 123);
    expect(find.text('Return Details'), findsOneWidget);
    expect(find.textContaining('Verified from detail API'), findsOneWidget);

    await tester.tap(find.byTooltip('Close'));
    await tester.pumpAndSettle();

    await tester.enterText(find.byType(TextField), 'SAVEX2');
    await tester.pump();
    expect(find.text('DISTRIBUTOR: SAVEX2'), findsOneWidget);
    expect(find.text('Invoice R-2026-123'), findsNothing);
  });

  test('ManufacturerReportData parses full v1/manufacturer/reports analytics payload', () {
    final report = ManufacturerReportData.fromResponse({
      'success': true,
      'data': {
        'filters': {'period': 3, 'period_label': 'Last 3 Months', 'limit': 10},
        'summary': {
          'total_orders': 42,
          'total_sales': 3200000,
          'average_order_value': 76190.47,
          'retailers_served': 8,
          'pending_invoices': 5,
          'outstanding_amount': 2573213,
        },
        'top_retailers_by_sales': [
          {
            'retailer_user_id': 7,
            'retailer_name': 'Rohit',
            'city': 'Delhi',
            'total_sales': 2735828,
            'order_count': 19,
            'average_order_value': 143990.9,
          },
        ],
        'top_retailers_by_outstanding': [
          {
            'retailer_user_id': 7,
            'retailer_name': 'Rohit',
            'city': 'Delhi',
            'outstanding_amount': 2573213,
            'unpaid_invoices': 4,
          },
        ],
        'fastest_selling_products': [
          {
            'product_id': 101,
            'product_name': "Mumma's LIFE Pedal Dustbin For Kitchen With Lid",
            'total_quantity': 130,
            'total_revenue': 195000,
            'order_count': 13,
          },
          {
            'product_id': 102,
            'product_name': 'HP Poly Blackwire 3325 Stereo USB-C Headset',
            'total_quantity': 100,
            'total_revenue': 350000,
            'order_count': 1,
          },
        ],
        'monthly_sales': {
          'labels': ['Oct 2026', 'Nov 2026', 'Dec 2026'],
          'values': [670000, 280000, 290000],
        },
        'monthly_sales_vs_outstanding': [
          {
            'month': '2026-10',
            'label': 'Oct 2026',
            'sales': 670000,
            'orders': 14,
            'outstanding': 210000,
          },
          {
            'month': '2026-11',
            'label': 'Nov 2026',
            'sales': 280000,
            'orders': 11,
            'outstanding': 180000,
          },
          {
            'month': '2026-12',
            'label': 'Dec 2026',
            'sales': 290000,
            'orders': 17,
            'outstanding': 150000,
          },
        ],
        'product_monthly_sales': [
          {
            'month_key': '2026-10',
            'product_id': 101,
            'product_name': "Mumma's LIFE Pedal Dustbin",
            'quantity': 50,
            'revenue': 75000,
          },
          {
            'month_key': '2026-11',
            'product_id': 101,
            'product_name': "Mumma's LIFE Pedal Dustbin",
            'quantity': 80,
            'revenue': 120000,
          },
        ],
        'campaign_summary': {
          'total': 1,
          'active': 1,
          'views': 1420,
          'revenue': 85000,
        },
        'campaign_revenue_by_brand': [
          {'brand': 'Zebronics', 'revenue': 85000, 'campaigns': 1},
        ],
        'top_campaigns': [
          {
            'id': 9,
            'title': 'Winter Fest Banner',
            'banner_type': 'Hero',
            'status': 'Active',
            'total_cost': 15000,
            'views': 1420,
            'revenue': 85000,
            'brand': 'Zebronics',
          },
        ],
        'salesforce_summary': {
          'total_salesmen': 3,
          'total_salesman_orders': 28,
          'total_salesman_revenue': 1250000,
          'total_visits': 64,
          'total_collection': 420000,
        },
        'top_salesmen': [
          {
            'salesman_user_id': 21,
            'salesman_name': 'Aarav Sharma',
            'total_orders': 14,
            'total_visits': 30,
            'total_revenue': 680000,
            'total_collection': 220000,
          },
        ],
        'monthly_salesman_performance': [
          {
            'month': '2026-10',
            'label': 'Oct 2026',
            'total_orders': 10,
            'total_revenue': 400000,
            'total_visits': 20,
            'total_collection': 140000,
          },
          {
            'month': '2026-11',
            'label': 'Nov 2026',
            'total_orders': 18,
            'total_revenue': 850000,
            'total_visits': 44,
            'total_collection': 280000,
          },
        ],
      },
    });

    expect(report.topRetailersBySales.single.name, 'Rohit');
    expect(report.topRetailersByOutstanding.single.unpaidInvoices, 4);
    expect(report.topProducts.length, 2);
    expect(report.months.length, 3);
    expect(report.months.first.outstanding, 210000);
    expect(report.productMonthlySales.length, 2);
    expect(report.activeCampaignCount, 1);
    expect(report.campaignRevenueByBrand.single.brand, 'Zebronics');
    expect(report.topCampaigns.single.displayName, 'Winter Fest Banner');
    expect(report.salesforce.totalVisits, 64);
    expect(report.topSalesmen.single.name, 'Aarav Sharma');
    expect(report.monthlySalesmanPerformance.length, 2);

    final mapOnlyMonths = ManufacturerReportData.fromResponse({
      'success': true,
      'data': {
        'monthly_sales': {
          'labels': ['Oct 2026', 'Nov 2026'],
          'values': [50000, 75000],
        },
      },
    });
    expect(mapOnlyMonths.months.length, 2);
    expect(mapOnlyMonths.months.last.sales, 75000);
  });

  testWidgets(
      'ManufacturerReportsTab renders Overview chart, KPIs, and switches across all 5 tabs',
      (tester) async {
    final report = ManufacturerReportData.fromResponse({
      'success': true,
      'data': {
        'filters': {'period_label': 'Last 3 Months'},
        'summary': {
          'total_orders': 28,
          'total_sales': 3200000,
          'retailers_served': 4,
          'pending_invoices': 3,
          'outstanding_amount': 2573213,
        },
        'top_retailers_by_sales': [
          {
            'retailer_user_id': 7,
            'retailer_name': 'Rohit',
            'city': 'Delhi',
            'total_sales': 2735828,
            'order_count': 19,
          },
        ],
        'top_retailers_by_outstanding': [
          {
            'retailer_user_id': 7,
            'retailer_name': 'Rohit',
            'city': 'Delhi',
            'outstanding_amount': 2573213,
            'unpaid_invoices': 4,
          },
        ],
        'fastest_selling_products': [
          {
            'product_id': 101,
            'product_name': "Mumma's LIFE Pedal Dustbin For Kitchen With Lid",
            'total_quantity': 130,
            'total_revenue': 195000,
            'order_count': 13,
          },
        ],
        'monthly_sales_vs_outstanding': [
          {
            'month': '2026-10',
            'label': 'Oct 2026',
            'sales': 670000,
            'orders': 14,
            'outstanding': 210000,
          },
          {
            'month': '2026-11',
            'label': 'Nov 2026',
            'sales': 280000,
            'orders': 11,
            'outstanding': 180000,
          },
          {
            'month': '2026-12',
            'label': 'Dec 2026',
            'sales': 290000,
            'orders': 17,
            'outstanding': 150000,
          },
        ],
        'product_monthly_sales': [
          {
            'month_key': '2026-10',
            'product_id': 101,
            'product_name': "Mumma's LIFE Pedal Dustbin",
            'quantity': 50,
            'revenue': 75000,
          },
          {
            'month_key': '2026-11',
            'product_id': 101,
            'product_name': "Mumma's LIFE Pedal Dustbin",
            'quantity': 80,
            'revenue': 120000,
          },
        ],
        'campaign_summary': {
          'total': 1,
          'active': 1,
          'views': 1420,
          'revenue': 85000,
        },
        'campaign_revenue_by_brand': [
          {'brand': 'Zebronics', 'revenue': 85000, 'campaigns': 1},
        ],
        'top_campaigns': [
          {
            'id': 9,
            'title': 'Winter Fest Banner',
            'banner_type': 'Hero',
            'status': 'Active',
            'views': 1420,
            'revenue': 85000,
            'brand': 'Zebronics',
          },
        ],
        'salesforce_summary': {
          'total_salesmen': 3,
          'total_salesman_orders': 28,
          'total_salesman_revenue': 1250000,
          'total_visits': 64,
          'total_collection': 420000,
        },
        'top_salesmen': [
          {
            'salesman_user_id': 21,
            'salesman_name': 'Aarav Sharma',
            'total_orders': 14,
            'total_visits': 30,
            'total_revenue': 680000,
            'total_collection': 220000,
          },
        ],
        'monthly_salesman_performance': [
          {
            'month': '2026-10',
            'label': 'Oct 2026',
            'total_orders': 10,
            'total_revenue': 400000,
            'total_visits': 20,
            'total_collection': 140000,
          },
          {
            'month': '2026-11',
            'label': 'Nov 2026',
            'total_orders': 18,
            'total_revenue': 850000,
            'total_visits': 44,
            'total_collection': 280000,
          },
        ],
      },
    });

    tester.view.physicalSize = const Size(412, 915);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    int? lastPeriod;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: ManufacturerReportsTab(
            dashboard: null,
            initialReport: report,
            onRefresh: () {},
            reportLoader: (period) async {
              lastPeriod = period;
              return report;
            },
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    // Overview tab
    expect(find.text('Business Reports'), findsOneWidget);
    expect(find.text('TOP RETAILER SALES'), findsOneWidget);
    expect(find.text('TOP OUTSTANDING'), findsOneWidget);
    expect(find.text('TOP PRODUCTS'), findsOneWidget);
    expect(find.text('ACTIVE CAMPAIGNS'), findsOneWidget);
    expect(find.text('Monthly Sales Trend'), findsOneWidget);
    expect(find.text('Fastest Selling Products'), findsOneWidget);
    expect(find.text('₹27,35,828'), findsOneWidget);
    expect(find.text('₹25,73,213'), findsOneWidget);
    expect(find.text('130'), findsWidgets);

    // Period switcher triggers reload
    await tester.tap(find.text('6M'));
    await tester.pumpAndSettle();
    expect(lastPeriod, 6);

    // Retailers tab
    await tester.ensureVisible(find.text('Retailers'));
    await tester.tap(find.text('Retailers'));
    await tester.pumpAndSettle();
    expect(find.text('Sales vs Outstanding'), findsOneWidget);
    expect(find.text('Top 10 Retailers by Sales'), findsOneWidget);
    expect(find.text('Top 10 Retailers by Outstanding'), findsOneWidget);

    // Products tab
    await tester.ensureVisible(find.text('Products'));
    await tester.tap(find.text('Products'));
    await tester.pumpAndSettle();
    expect(find.text('Product Sales Performance'), findsOneWidget);
    expect(find.text('Top 10 Products'), findsOneWidget);

    // Campaigns tab
    await tester.ensureVisible(find.text('Campaigns'));
    await tester.tap(find.text('Campaigns'));
    await tester.pumpAndSettle();
    expect(find.text('Campaign Revenue by Brand'), findsOneWidget);
    expect(find.text('Top 10 Active Campaigns'), findsOneWidget);
    expect(find.text('Winter Fest Banner'), findsOneWidget);

    // Salesforce tab
    await tester.ensureVisible(find.text('Salesforce'));
    await tester.tap(find.text('Salesforce'));
    await tester.pumpAndSettle();
    expect(find.text('Performance Trends'), findsOneWidget);
    expect(find.text('Top 10 Salesmen'), findsOneWidget);
    expect(find.text('Aarav Sharma'), findsOneWidget);

    // Switch Salesforce trend chart metric
    await tester.tap(find.text('Orders · Visits'));
    await tester.pumpAndSettle();
    expect(find.text('Orders'), findsWidgets);
    expect(find.text('Visits'), findsWidgets);
  });

  test('Stock transfer history, support tickets, and admin directory models parse API payloads', () {
    final transfers = ManufacturerTransferHistoryPage.fromResponse({
      'success': true,
      'data': {
        'summary': {'total_units': 45, 'total_amount': 125000},
        'transfers': [
          {
            'id': 12,
            'transfer_number': 'STN-2026-012',
            'distributor_name': 'North Distributors',
            'status': 'Approved',
            'total_items': 2,
            'total_units': 45,
            'total_amount': 125000,
            'created_at_display': '20 Dec 2026',
            'items': [
              {
                'product_id': 77,
                'product_name': 'Acer Aspire Mouse',
                'product_code': 'ACR-MOU-77',
                'brand': 'Acer',
                'quantity': 45,
                'unit_price': 500,
                'line_total': 22500,
              },
            ],
          },
        ],
        'pagination': {'page': 1, 'limit': 12, 'total': 15, 'total_pages': 2},
      },
    });
    expect(transfers.items.single.displayNumber, 'STN-2026-012');
    expect(transfers.items.single.items.single.productName, 'Acer Aspire Mouse');
    expect(transfers.pagination.hasMore, isTrue);

    final tickets = ManufacturerSupportTicketsPage.fromResponse({
      'success': true,
      'data': {
        'summary': {
          'total': 10,
          'open_count': 4,
          'pending_count': 3,
          'solved_count': 3,
        },
        'tickets': [
          {
            'id': 5,
            'ticket_number': 'TK-908123',
            'user_name': 'Rohit Store',
            'user_type': 'retailer',
            'ticket_type': 'Order Issue',
            'subject': 'Missing units in box',
            'description': '2 units missing from invoice INV-100',
            'status': 'Open',
          },
        ],
        'pagination': {'page': 1, 'limit': 20, 'total': 10, 'total_pages': 1},
      },
    });
    expect(tickets.summary.open, 4);
    expect(tickets.tickets.single.displayNumber, 'TK-908123');
    expect(tickets.canUpdateStatus, isTrue);

    final retailers = ManufacturerDirectoryPage.fromResponse({
      'success': true,
      'data': {
        'summary': {'total': 25, 'active': 20, 'inactive': 5},
        'retailers': [
          {
            'id': 9,
            'shop_name': 'Rohit Electronics',
            'name': 'Rohit Kumar',
            'retailer_code': 'RET-009',
            'mobile': '9876543210',
            'city': 'Delhi',
            'status': 'active',
            'total_orders': 14,
            'lifetime_order_value': 450000,
          },
        ],
        'pagination': {'page': 1, 'limit': 20, 'total': 25, 'total_pages': 2},
      },
    }, ManufacturerDirectoryType.retailer);
    expect(retailers.items.single.displayTitle, 'Rohit Electronics');
    expect(retailers.items.single.ownerSubtitle, 'Rohit Kumar');
    expect(retailers.pagination.hasMore, isTrue);

    final salesmen = ManufacturerDirectoryPage.fromResponse({
      'success': true,
      'data': {
        'salesmen': [
          {'id': 3, 'name': 'Aarav Sharma', 'mobile': '9999988888', 'status': 'active', 'total_visits': 18},
        ],
      },
    }, ManufacturerDirectoryType.salesman);
    expect(salesmen.items.single.visits, 18);

    final distributors = ManufacturerDirectoryPage.fromResponse({
      'success': true,
      'data': {
        'distributors': [
          {'id': 4, 'company_name': 'Savex India', 'city': 'Mumbai', 'status': 'active'},
        ],
      },
    }, ManufacturerDirectoryType.distributor);
    expect(distributors.items.single.displayTitle, 'Savex India');
  });

  testWidgets('ManufacturerStockTransferHistoryScreen renders history and View Details sheet', (tester) async {
    int? requestedLimit;
    int? detailRequestedId;
    const summaryRecord = ManufacturerTransferRecord(
      id: 12,
      transferNumber: 'STN-2026-012',
      distributorName: 'North Distributors',
      status: 'Approved',
      totalItems: 1,
      totalUnits: 20,
      totalAmount: 10000,
      createdAt: '20 Dec 2026',
    );
    const detailRecord = ManufacturerTransferRecord(
      id: 12,
      transferNumber: 'STN-2026-012',
      distributorName: 'North Distributors',
      manufacturerName: 'Zebronics India Pvt Ltd',
      status: 'Approved',
      totalItems: 1,
      totalUnits: 20,
      totalAmount: 10000,
      remarks: 'Urgent dispatch',
      createdAt: '20 Dec 2026',
      items: [
        ManufacturerTransferItem(
          productId: 77,
          productName: 'Acer Aspire Mouse',
          productCode: 'ACR-MOU-77',
          brand: 'Acer',
          quantity: 20,
          unitPrice: 500,
          lineTotal: 10000,
        ),
      ],
    );

    tester.view.physicalSize = const Size(412, 915);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      MaterialApp(
        home: ManufacturerStockTransferHistoryScreen(
          pageLoader: ({required int page, required int limit, required String search, required String status}) async {
            requestedLimit = limit;
            return const ManufacturerTransferHistoryPage(
              items: [summaryRecord],
              pagination: ManufacturerPager(page: 1, limit: 12, total: 1),
            );
          },
          detailLoader: (id) async {
            detailRequestedId = id;
            return detailRecord;
          },
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(requestedLimit, 12);
    expect(find.text('Stock Transfer History'), findsOneWidget);
    expect(find.byType(ChoiceChip), findsNothing);
    expect(find.widgetWithText(ChoiceChip, 'All'), findsNothing);
    expect(find.widgetWithText(ChoiceChip, 'Pending'), findsNothing);
    expect(find.widgetWithText(ChoiceChip, 'Completed'), findsNothing);
    expect(find.text('Go'), findsOneWidget);
    expect(find.text('#STN-2026-012'), findsOneWidget);
    expect(find.text('North Distributors'), findsOneWidget);
    expect(find.text('View Items'), findsOneWidget);
    expect(find.text('Note'), findsOneWidget);

    await tester.tap(find.text('View Items'));
    await tester.pumpAndSettle();

    expect(detailRequestedId, 12);
    expect(find.text('Transferred Items (1)'), findsOneWidget);
    expect(find.text('Acer Aspire Mouse'), findsOneWidget);
    expect(find.text('Urgent dispatch'), findsOneWidget);

    // Close View Items sheet and open Transfer Note sheet.
    await tester.tap(find.byTooltip('Close'));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Note'));
    await tester.pumpAndSettle();
    expect(find.text('Stock Transfer Note'), findsOneWidget);
    expect(find.text('Items Summary (1)'), findsOneWidget);
    expect(find.text('Acer Aspire Mouse'), findsOneWidget);
  });

  testWidgets('ManufacturerSupportTicketsScreen and ManufacturerDirectoryScreen render lists and details', (tester) async {
    tester.view.physicalSize = const Size(412, 915);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    String? updatedStatus;
    await tester.pumpWidget(
      MaterialApp(
        home: ManufacturerSupportTicketsScreen(
          pageLoader: ({required int page, required int limit, required String search, required String status}) async {
            expect(limit, 20);
            return const ManufacturerSupportTicketsPage(
              summary: ManufacturerSupportSummary(total: 1, open: 1),
              tickets: [
                ManufacturerSupportTicket(
                  id: 5,
                  ticketNumber: 'TK-908123',
                  userName: 'Rohit Store',
                  userType: 'retailer',
                  ticketType: 'Order Issue',
                  subject: 'Missing units in box',
                  description: '2 units missing',
                  status: 'Open',
                ),
              ],
            );
          },
          statusUpdater: ({required int ticketId, required String status, required String solutionComment}) async {
            updatedStatus = status;
            return 'Ticket updated.';
          },
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Support Tickets'), findsOneWidget);
    expect(find.text('TK-908123'), findsOneWidget);
    await tester.tap(find.text('Missing units in box'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Solved').last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Save Update'));
    await tester.pumpAndSettle();
    expect(updatedStatus, 'Solved');

    await tester.pumpWidget(
      MaterialApp(
        home: ManufacturerDirectoryScreen(
          type: ManufacturerDirectoryType.retailer,
          detailLoader: (_) async => null,
          pageLoader: ({required int page, required int limit, required String search, required String status}) async {
            expect(limit, 20);
            return const ManufacturerDirectoryPage(
              summary: ManufacturerDirectorySummary(total: 1, active: 1),
              items: [
                ManufacturerDirectoryItem(
                  id: 9,
                  shopName: 'Rohit Electronics',
                  name: 'Rohit Kumar',
                  code: 'RET-009',
                  mobile: '9876543210',
                  city: 'Delhi',
                  status: 'active',
                  totalOrders: 14,
                  orderValue: 450000,
                ),
              ],
            );
          },
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Manage Retailers'), findsOneWidget);
    expect(find.text('Bulk Onboarding'), findsOneWidget);
    expect(find.text('Add Retailer'), findsOneWidget);
    expect(find.text('Go'), findsOneWidget);
    expect(find.text('View'), findsOneWidget);
    expect(find.text('Edit'), findsOneWidget);
    expect(find.text('Del'), findsOneWidget);
    expect(find.text('Rohit Electronics'), findsOneWidget);
    await tester.tap(find.text('View'));
    await tester.pumpAndSettle();
    expect(find.text('Call'), findsOneWidget);
    expect(find.text('9876543210'), findsWidgets);
    expect(find.text('CREDIT & ORDERS'), findsOneWidget);
  });

  testWidgets('ManufacturerDirectoryScreen falls back to login_history filtering when Inactive returns empty', (tester) async {
    tester.view.physicalSize = const Size(412, 915);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final allItems = [
      ManufacturerDirectoryItem.fromJson({
        'id': 1,
        'name': 'abhishek',
        'retailer_code': 'XXAB-004/2026/0001',
        'mobile': '99******76',
        'category': 'A',
        'status': 'active',
        'has_logged_in': false,
        'credit_limit': 20000,
        'discount': 0,
      }),
      ManufacturerDirectoryItem.fromJson({
        'id': 2,
        'name': 'Avinash',
        'retailer_code': 'XXAV-001/2026/0002',
        'mobile': '83******60',
        'category': 'D',
        'status': 'active',
        'has_logged_in': true,
        'credit_limit': 300000,
        'discount': 0,
      }),
    ];

    await tester.pumpWidget(
      MaterialApp(
        home: ManufacturerDirectoryScreen(
          type: ManufacturerDirectoryType.retailer,
          detailLoader: (_) async => null,
          pageLoader: ({required int page, required int limit, required String search, required String status}) async {
            if (status == 'inactive') {
              // Reproduce live server mismatch: summary reports 1 inactive, list is empty.
              return const ManufacturerDirectoryPage(
                summary: ManufacturerDirectorySummary(total: 2, active: 1, inactive: 1),
                items: [],
              );
            }
            return ManufacturerDirectoryPage(
              summary: const ManufacturerDirectorySummary(total: 2, active: 1, inactive: 1),
              items: allItems,
            );
          },
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('abhishek'), findsOneWidget);
    expect(find.text('Avinash'), findsOneWidget);
    expect(find.text('CAT A'), findsOneWidget);
    expect(find.text('ACTIVE'), findsOneWidget);
    expect(find.text('INACTIVE'), findsOneWidget);

    await tester.tap(find.text('Inactive').last);
    await tester.pumpAndSettle();

    expect(find.text('abhishek'), findsOneWidget);
    expect(find.text('Avinash'), findsNothing);
    expect(find.text('No retailer records found.'), findsNothing);
  });

  testWidgets('ManufacturerDirectoryScreen renders portal layout for Distributor', (tester) async {
    tester.view.physicalSize = const Size(412, 915);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    int? deletedId;
    await tester.pumpWidget(
      MaterialApp(
        home: ManufacturerDirectoryScreen(
          type: ManufacturerDirectoryType.distributor,
          pageLoader: ({required int page, required int limit, required String search, required String status}) async {
            return ManufacturerDirectoryPage(
              summary: const ManufacturerDirectorySummary(total: 3, active: 3, inactive: 0),
              items: [
                ManufacturerDirectoryItem.fromJson({
                  'id': 4,
                  'company_name': 'Savex2',
                  'name': 'Ramesh',
                  'email': 'karmabhutia@gmail.com',
                  'mobile': '99******53',
                  'city': 'Delhi',
                  'status': 'active',
                  'has_logged_in': true,
                }),
              ],
            );
          },
          onDelete: (id) async {
            deletedId = id;
            return 'Distributor deleted.';
          },
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Manage Distributor'), findsWidgets);
    expect(find.text('TOTAL DISTRIBUTORS'), findsOneWidget);
    expect(find.text('ACTIVE DISTRIBUTORS'), findsOneWidget);
    expect(find.text('INACTIVE DISTRIBUTORS'), findsOneWidget);
    expect(find.text('Add Distributor'), findsNothing);
    expect(find.text('Bulk Onboarding'), findsNothing);
    expect(find.text('Savex2'), findsOneWidget);
    expect(find.text('karmabhutia@gmail.com'), findsOneWidget);
    expect(find.text('99******53'), findsOneWidget);
    expect(find.text('Delhi'), findsOneWidget);
    expect(find.text('ACTIVE'), findsOneWidget);
    expect(find.text('Call'), findsOneWidget);
    expect(find.text('DSR'), findsNothing);
    expect(find.text('Edit'), findsOneWidget);
    expect(find.text('Del'), findsOneWidget);

    await tester.tap(find.text('Del'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Delete'));
    await tester.pumpAndSettle();
    expect(deletedId, 4);
  });

  testWidgets('Manage Distributor shows clear empty state or recovers inactive rows from unfiltered list', (tester) async {
    tester.view.physicalSize = const Size(360, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    var hasHiddenInactive = false;
    await tester.pumpWidget(
      MaterialApp(
        home: ManufacturerDirectoryScreen(
          type: ManufacturerDirectoryType.distributor,
          pageLoader: ({required int page, required int limit, required String search, required String status}) async {
            if (status == 'inactive') {
              return const ManufacturerDirectoryPage(
                summary: ManufacturerDirectorySummary(total: 3, active: 3, inactive: 0),
                items: [],
              );
            }
            return ManufacturerDirectoryPage(
              summary: const ManufacturerDirectorySummary(total: 3, active: 3, inactive: 0),
              items: [
                ManufacturerDirectoryItem.fromJson({
                  'id': 1,
                  'name': 'Active Dist',
                  'status': 'active',
                  'has_logged_in': true,
                }),
                ManufacturerDirectoryItem.fromJson({
                  'id': 2,
                  'name': 'Dormant Dist',
                  'status': hasHiddenInactive ? 'inactive' : 'active',
                  'has_logged_in': true,
                }),
              ],
            );
          },
        ),
      ),
    );
    await tester.pumpAndSettle();

    // Tap INACTIVE DISTRIBUTORS when truly 0 inactive
    await tester.tap(find.text('INACTIVE DISTRIBUTORS'));
    await tester.pumpAndSettle();
    expect(find.text('No inactive distributors found.'), findsOneWidget);
    expect(find.text('All 3 distributors are currently active.'), findsOneWidget);
    expect(find.text('Show All'), findsOneWidget);

    await tester.tap(find.text('Show All'));
    await tester.pumpAndSettle();
    expect(find.text('Active Dist'), findsOneWidget);

    // Now simulate backend hiding an inactive distributor behind status=active/login_history
    hasHiddenInactive = true;
    await tester.tap(find.text('INACTIVE DISTRIBUTORS'));
    await tester.pumpAndSettle();
    expect(find.text('Dormant Dist'), findsOneWidget);
    expect(find.text('Active Dist'), findsNothing);
  });

  testWidgets('ManufacturerDirectoryScreen renders portal table layout and DSR for Salesman', (tester) async {
    tester.view.physicalSize = const Size(900, 700);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      MaterialApp(
        home: ManufacturerDirectoryScreen(
          type: ManufacturerDirectoryType.salesman,
          detailLoader: (_) async => null,
          pageLoader: ({required int page, required int limit, required String search, required String status}) async {
            return ManufacturerDirectoryPage(
              summary: const ManufacturerDirectorySummary(total: 26, active: 1, inactive: 25),
              items: [
                ManufacturerDirectoryItem.fromJson({
                  'id': 11,
                  'name': 'Umesh Thapa',
                  'email': 'umeshthapathapa48@gmail.com',
                  'mobile': '81******69',
                  'status': 'active',
                  'has_logged_in': false,
                  'visits': 5,
                }),
              ],
            );
          },
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Manage Salesmen'), findsOneWidget);
    expect(find.text('Salesforce'), findsOneWidget);
    expect(find.text('TOTAL SALESMEN'), findsOneWidget);
    expect(find.text('ACTIVE SALESMEN'), findsOneWidget);
    expect(find.text('INACTIVE SALESMEN'), findsOneWidget);
    expect(find.text('Add Salesman'), findsNothing);
    expect(find.text('Bulk Onboarding'), findsNothing);
    expect(find.text('Umesh Thapa'), findsOneWidget);
    expect(find.text('N/A'), findsOneWidget);
    expect(find.text('INACTIVE'), findsOneWidget);
    expect(find.text('Call'), findsOneWidget);
    expect(find.text('DSR'), findsOneWidget);
    expect(find.text('Edit'), findsOneWidget);
    expect(find.text('Del'), findsOneWidget);

    await tester.tap(find.text('DSR'));
    await tester.pumpAndSettle();
    expect(find.text('Umesh Thapa — DSR'), findsOneWidget);
    expect(find.text('Visits'), findsOneWidget);
    expect(find.text('5'), findsOneWidget);
  });

  testWidgets('ManufacturerSettingsTab lists Stock Transfers, Support Tickets, and Manage directory tiles', (tester) async {
    tester.view.physicalSize = const Size(412, 915);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: ManufacturerSettingsTab(
            session: session,
            onSelectTab: (_) {},
          ),
        ),
      ),
    );
    await tester.pump();

    expect(find.text('Stock Transfers'), findsOneWidget);
    await tester.drag(find.byType(ListView), const Offset(0, -400));
    await tester.pump();
    expect(find.text('Support Tickets'), findsOneWidget);
    expect(find.text('Manage Retailers'), findsOneWidget);
    expect(find.text('Manage Salesman'), findsOneWidget);
    expect(find.text('Manage Distributor'), findsOneWidget);

    await tester.pump(const Duration(seconds: 35));
    await tester.pump();
  });
}
