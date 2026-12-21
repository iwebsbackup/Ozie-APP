import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'package:ozie/core/api_client.dart';
import 'package:ozie/core/models.dart';
import 'package:ozie/core/router.dart';
import 'package:ozie/screens/manufacturer/manufacturer_home_tab.dart';
import 'package:ozie/screens/manufacturer/manufacturer_models.dart';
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
}
