import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ozie/core/api_client.dart';
import 'package:ozie/screens/distributor/core/distributor_catalog_models.dart';
import 'package:ozie/screens/distributor/distributor_catalog_screen.dart';
import 'package:ozie/screens/distributor/service/distributor_cart_service.dart';

void main() {
  final samplePage = CatalogPage(
    page: 1,
    totalPages: 1,
    total: 2,
    categories: const [
      CatalogOption(1, 'Power'),
      CatalogOption(2, 'Accessories'),
    ],
    brands: const ['Zebronics India Pvt Ltd'],
    products: const [
      CatalogProduct(
        id: 101,
        categoryId: 1,
        name: 'ASUS ROG 240W Ultra-Fast Gaming Power Supply Brick',
        brand: 'Zebronics India Pvt Ltd',
        unitsPerCase: 1,
        billingCase: 6499,
        mrpCase: 8499,
        stock: 35,
        availability: 'Available',
        isOrderable: true,
      ),
      CatalogProduct(
        id: 102,
        categoryId: 2,
        name: 'ASUS ProArt Mouse MD300 with Dial',
        brand: 'Zebronics India Pvt Ltd',
        unitsPerCase: 1,
        billingCase: 7499,
        mrpCase: 9499,
        stock: 22,
        availability: 'Available',
        isOrderable: true,
      ),
    ],
  );

  setUp(() {
    DistributorCartService.instance.resetForTest();
  });

  tearDown(() {
    DistributorCartService.instance.resetForTest();
  });

  test('CatalogProduct parses discountPct, cartQuantity, and isLowStock', () {
    final p = CatalogProduct.fromJson({
      'id': 10,
      'category_id': 1,
      'name': 'Adapter',
      'brand': 'Zebronics India Pvt Ltd',
      'billing_case': 6499,
      'mrp_case': 8499,
      'stock': 4,
      'availability_status': 'Available',
      'is_orderable': true,
      'cart_quantity': 2,
    });

    expect(p.discountPct, 24);
    expect(p.cartQuantity, 2);
    expect(p.isLowStock, isTrue);
  });

  test('DistributorCartService updates optimistically and coalesces rapid taps',
      () async {
    final cart = DistributorCartService.instance;
    final firstCompleter = Completer<Map<String, dynamic>>();
    final calls = <Map<String, dynamic>>[];

    cart.testPost = (path, {body}) async {
      calls.add(Map<String, dynamic>.from(body ?? const {}));
      if (calls.length == 1) {
        return firstCompleter.future;
      }
      final qty = body?['quantity'] ?? 0;
      return {
        'data': {
          'cart': {
            'total_cases': qty,
            'subtotal': 6499.0 * (qty as int),
            'total_mrp': 8499.0 * qty,
            'estimated_margin': 2000.0 * qty,
            'has_stock_issue': false,
            'items': [
              {
                'cart_item_id': 1,
                'product_id': 101,
                'product_name': 'Adapter',
                'brand': 'Zebronics India Pvt Ltd',
                'quantity': qty,
                'available_stock': 35,
                'billing_case': 6499,
                'mrp_case': 8499,
                'line_total': 6499 * qty,
                'stock_valid': true,
              },
            ],
          },
        },
      };
    };

    final product = samplePage.products.first;

    // Tap + three times rapidly before the first HTTP request finishes.
    final f1 = cart.add(101, product: product);
    expect(cart.qtyOf(101), 1);
    expect(cart.totalCases, 1);

    final f2 = cart.add(101, product: product);
    final f3 = cart.add(101, product: product);
    expect(cart.qtyOf(101), 3);
    expect(cart.totalCases, 3);

    firstCompleter.complete({
      'data': {
        'cart': {
          'total_cases': 1,
          'subtotal': 6499,
          'total_mrp': 8499,
          'estimated_margin': 2000,
          'has_stock_issue': false,
          'items': [
            {
              'cart_item_id': 1,
              'product_id': 101,
              'product_name': 'Adapter',
              'quantity': 1,
              'available_stock': 35,
              'billing_case': 6499,
              'mrp_case': 8499,
              'line_total': 6499,
              'stock_valid': true,
            },
          ],
        },
      },
    });

    await Future.wait([f1, f2, f3]);
    expect(calls.length, 2);
    expect(calls.first['quantity'], 1);
    expect(calls.last['quantity'], 3);
    expect(cart.qtyOf(101), 3);
    expect(cart.totalCases, 3);
  });

  test('DistributorCartService rolls back optimistic state on ApiException',
      () async {
    final cart = DistributorCartService.instance;
    cart.testPost = (path, {body}) async {
      throw ApiException('Only 0 case(s) are available for this product.',
          statusCode: 409);
    };

    await expectLater(
      cart.add(101, product: samplePage.products.first),
      throwsA(isA<ApiException>()),
    );
    expect(cart.qtyOf(101), 0);
    expect(cart.totalCases, 0);
  });

  testWidgets(
      'DistributorCatalogScreen(orderMode: true) matches Catalog UI and updates cart fast',
      (tester) async {
    final cart = DistributorCartService.instance;
    cart.testPost = (path, {body}) async {
      final action = body?['action'];
      final qty = action == 'remove' ? 0 : (body?['quantity'] as int? ?? 1);
      return {
        'data': {
          'cart': {
            'total_cases': qty,
            'subtotal': 6499 * qty,
            'total_mrp': 8499 * qty,
            'estimated_margin': 2000 * qty,
            'has_stock_issue': false,
            'items': qty <= 0
                ? []
                : [
                    {
                      'cart_item_id': 1,
                      'product_id': 101,
                      'product_name': 'ASUS ROG 240W',
                      'quantity': qty,
                      'available_stock': 35,
                      'billing_case': 6499,
                      'mrp_case': 8499,
                      'line_total': 6499 * qty,
                      'stock_valid': true,
                    },
                  ],
          },
        },
      };
    };

    await tester.pumpWidget(
      MaterialApp(
        home: DistributorCatalogScreen(
          orderMode: true,
          initialPage: samplePage,
          catalogLoader: ({
            required bool orderMode,
            int page = 1,
            int limit = 16,
            String search = '',
            int categoryId = 0,
            String brand = '',
            bool includeUnavailable = false,
            bool force = false,
          }) async =>
              samplePage,
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Place Order'), findsOneWidget);
    expect(find.byTooltip('Back'), findsOneWidget);
    expect(find.byTooltip('Search'), findsOneWidget);
    expect(find.byTooltip('Cart'), findsOneWidget);
    expect(find.text('All'), findsOneWidget);
    expect(find.text('Zebronics India Pvt Ltd'), findsWidgets);
    expect(find.byIcon(Icons.tune_rounded), findsOneWidget);

    expect(find.text('24% OFF'), findsOneWidget);
    expect(find.text('21% OFF'), findsOneWidget);
    expect(find.text('₹6,499'), findsOneWidget);
    expect(find.text('₹8,499'), findsOneWidget);
    expect(find.text('Stock 35'), findsOneWidget);
    expect(find.text('Stock 22'), findsOneWidget);

    // Tap '+' on first product -> turns into stepper with qty 1 and updates Cart badge.
    await tester.tap(find.byIcon(Icons.add).first);
    await tester.pump();
    expect(cart.qtyOf(101), 1);
    expect(find.text('1'), findsNWidgets(2)); // stepper qty + cart badge

    // Tap '+' again -> qty 2 immediately.
    await tester.tap(find.byIcon(Icons.add).first);
    await tester.pump();
    expect(cart.qtyOf(101), 2);
    expect(find.text('2'), findsNWidgets(2));

    // Open filter sheet and verify Category, Brand, Show out of stock, Apply.
    await tester.tap(find.byIcon(Icons.tune_rounded));
    await tester.pumpAndSettle();
    expect(find.text('Filters'), findsOneWidget);
    expect(find.text('Power'), findsOneWidget);
    expect(find.text('Show out of stock'), findsOneWidget);
    await tester.tap(find.text('Apply'));
    await tester.pumpAndSettle();
  });
}
