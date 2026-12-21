import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'package:ozie/core/models.dart';
import 'package:ozie/core/voice_order_service.dart';
import 'package:ozie/screens/distributor/core/distributor_cart_models.dart';
import 'package:ozie/screens/distributor/distributor_shell.dart';
import 'package:ozie/screens/distributor/manage/manage_models.dart';
import 'package:ozie/screens/orderbox_screen.dart';
import 'package:ozie/screens/salesman_leader/leader_salesman_detail_screen.dart';
import 'package:ozie/screens/salesman_leader/leader_salesmen_screen.dart';
import 'package:ozie/screens/salesman_leader/salesman_leader_models.dart';

void main() {
  test('VoiceOrderService distributor route and confirm result parse correctly',
      () {
    expect(VoiceOrderService.distributorPath, 'v1/distributor/voice-order');

    final cartResult = DistributorVoiceConfirmResult.fromResponse({
      'success': true,
      'message': 'Added to distributor cart.',
      'data': {
        'cart': {
          'items_count': 2,
          'subtotal': 4200.0,
        },
        'message': 'The order was saved to your cart.',
      },
    });
    expect(cartResult.isOrderPlaced, isFalse);
    expect(cartResult.hasCartSummary, isTrue);
    expect(cartResult.cartItemsCount, 2);
    expect(cartResult.cartTotal, 4200.0);
    expect(cartResult.message, 'The order was saved to your cart.');

    final orderResult = DistributorVoiceConfirmResult.fromResponse({
      'success': true,
      'message': 'Voice order placed successfully.',
      'data': {
        'order_id': 77,
        'order_number': 'PO-DIST-77',
        'total_amount': 8400.0,
        'items_count': 4,
        'order_status': 'Pending',
      },
    });
    expect(orderResult.isOrderPlaced, isTrue);
    expect(orderResult.orderId, 77);
    expect(orderResult.orderNumber, 'PO-DIST-77');
    expect(orderResult.totalAmount, 8400.0);
    expect(orderResult.itemsCount, 4);
    expect(orderResult.status, 'Pending');
  });

  test(
      'confirmDistributorOrder adds missing voice items to distributor cart and avoids duplicates',
      () async {
    final addedCalls = <(int, int)>[];
    var cartReads = 0;

    final items = [
      VoiceItem({
        'product_id': 31,
        'product_name': 'Golden Reserve',
        'quantity': 4,
        'price': 1100,
        'matched': true,
      }),
    ];

    final res = await VoiceOrderService.confirmDistributorOrder(
      items,
      confirmPost: (_, {
        String promoCode = '',
        String orderNotes = '',
        String transcript = '',
      }) async =>
          {
        'success': true,
        'data': {
          'cart': {'items_count': 0, 'subtotal': 0.0},
          'message': 'Processed.',
        },
      },
      refreshCart: () async {
        cartReads++;
        if (cartReads <= 2) {
          return const DistributorCart(items: [], totalCases: 0, subtotal: 0);
        }
        return const DistributorCart(
          items: [
            DistributorCartItem(
              cartItemId: 1,
              productId: 31,
              name: 'Golden Reserve',
              quantity: 4,
              billingCase: 1100,
              lineTotal: 4400,
            ),
          ],
          totalCases: 4,
          subtotal: 4400,
        );
      },
      setCartQty: (productId, qty) async {
        addedCalls.add((productId, qty));
      },
    );

    expect(addedCalls, [(31, 4)]);
    expect(res.isOrderPlaced, isFalse);
    expect(res.cartItemsCount, 1);
    expect(res.cartTotal, 4400);
  });

  testWidgets(
      'DistributorShell center mic opens OrderboxScreen in distributor mode (no Coming Soon)',
      (tester) async {
    const session = Session(
      user: AppUser(id: 9, name: 'Dist', userType: 'distributor'),
      nextScreen: 'dashboard',
      inquirySubmitted: false,
      retailerFormFilled: 1,
    );

    await tester.pumpWidget(
      const MaterialApp(home: DistributorShell(session: session)),
    );
    await tester.pump();

    await tester.tap(find.byIcon(Icons.mic_rounded));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 350));

    expect(find.byType(OrderboxScreen), findsOneWidget);
    final screen = tester.widget<OrderboxScreen>(find.byType(OrderboxScreen));
    expect(screen.isDistributor, isTrue);
    expect(screen.isSalesman, isFalse);
    expect(
      find.text('— AI VOICE ORDERING AGENT FOR DISTRIBUTORS —'),
      findsOneWidget,
    );
    expect(find.text('Coming Soon'), findsNothing);

    await tester.tap(find.byTooltip('Close'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 350));
    await tester.pump(const Duration(seconds: 31));
  });

  testWidgets(
      'OrderboxScreen.distributor Add to Cart calls callback and opens destination cart',
      (tester) async {
    var confirmed = 0;
    final draft = VoiceDraft.fromJson({
      'transcript': 'Char case Golden Reserve',
      'items': [
        {
          'product_id': 31,
          'product_name': 'Golden Reserve',
          'spoken_name': 'golden reserve',
          'quantity': 4,
          'price': 1100,
          'matched': true,
        },
      ],
    });

    await tester.pumpWidget(
      MaterialApp(
        home: OrderboxScreen.distributor(
          initialDraft: draft,
          onConfirmDistributorOrder: (items) async {
            confirmed = items.length;
            return const DistributorVoiceConfirmResult(
              isOrderPlaced: false,
              cartItemsCount: 1,
              cartTotal: 4400,
              hasCartSummary: true,
              message: 'Added to cart.',
            );
          },
          distributorCartScreenBuilder: (_) => const Scaffold(
            body: Center(child: Text('Distributor Cart Destination')),
          ),
        ),
      ),
    );
    await tester.pump();

    await tester.tap(find.text('Add to Cart'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));

    expect(confirmed, 1);
    expect(find.text('Distributor Cart Destination'), findsOneWidget);
  });

  test('LeaderSalesmanDetail parses v1/leader/salesman payload', () {
    final detail = LeaderSalesmanDetail.fromJson({
      'salesman': {
        'id': 14,
        'user_id': 114,
        'salesmanid': 'SM-014',
        'name': 'Rohan Kulkarni',
        'mobile': '9811223344',
        'email': 'rohan@example.com',
        'address': 'MG Road, Sector 4',
        'city': 'Pune',
        'state': 'Maharashtra',
        'pincode': '411001',
        'post_name': 'Senior Sales Executive',
        'beat_route_code': 'RT-PUNE-02',
        'route_days': 'Mon, Thu',
        'status': 'active',
        'has_logged_in': true,
        'assigned_retailers': 24,
        'today_visits': 6,
        'today_collections': 19500,
      },
      'stats': {
        'total_visits': 120,
        'total_orders': 45,
        'total_collections': 240000,
        'pending_tasks': 3,
      },
    });

    expect(detail.salesman.id, 14);
    expect(detail.salesman.code, 'SM-014');
    expect(detail.salesman.address, 'MG Road, Sector 4');
    expect(detail.salesman.beatRoute, 'RT-PUNE-02');
    expect(detail.pincode, '411001');
    expect(detail.totalVisits, 120);
    expect(detail.totalOrders, 45);
    expect(detail.totalCollections, 240000);
    expect(detail.pendingTasks, 3);
  });

  testWidgets(
      'LeaderSalesmenScreen supports Create Salesman and opening Salesman Details with Update',
      (tester) async {
    int? savedId;
    String? savedName;
    String? savedMobile;

    const existing = SalesmanItem(
      id: 14,
      code: 'SM-014',
      name: 'Rohan Kulkarni',
      mobile: '9811223344',
      city: 'Pune',
      state: 'Maharashtra',
      status: 'active',
      assignedRetailers: 24,
      todayVisits: 6,
      todayCollections: 19500,
    );

    await tester.pumpWidget(
      MaterialApp(
        home: LeaderSalesmenScreen(
          initialPage: const SalesmanPage(
            total: 1,
            teamTotal: 1,
            active: 1,
            inactive: 0,
            items: [existing],
          ),
          loader: ({int page = 1, int limit = 50, String search = '', String status = ''}) async =>
              const SalesmanPage(
            total: 1,
            teamTotal: 1,
            active: 1,
            inactive: 0,
            items: [existing],
          ),
          detailLoader: (id) async => const LeaderSalesmanDetail(
            salesman: existing,
            totalVisits: 50,
            totalOrders: 18,
            pendingTasks: 2,
          ),
          onSaveSalesman: ({
            int? salesmanId,
            required String name,
            required String mobile,
            String email = '',
            String password = '',
            String address = '',
            String city = '',
            String state = '',
            String postName = '',
            String beatRouteCode = '',
            String routeDays = '',
            String status = 'active',
          }) async {
            savedId = salesmanId;
            savedName = name;
            savedMobile = mobile;
            return 'Saved';
          },
        ),
      ),
    );
    await tester.pump();

    // 1. Create salesman via Add button
    await tester.tap(find.byTooltip('Add Salesman'));
    await tester.pumpAndSettle();
    expect(find.text('Add Salesman'), findsOneWidget);

    await tester.enterText(
      find.byType(TextFormField).at(0),
      'Amit Deshpande',
    );
    await tester.enterText(
      find.byType(TextFormField).at(1),
      '9876543219',
    );
    await tester.enterText(
      find.byType(TextFormField).at(3),
      'secret123',
    );
    await tester.scrollUntilVisible(
      find.text('Create Salesman'),
      200,
      scrollable: find.byType(Scrollable).last,
    );
    await tester.tap(find.text('Create Salesman'));
    await tester.pumpAndSettle();

    expect(savedId, isNull);
    expect(savedName, 'Amit Deshpande');
    expect(savedMobile, '9876543219');

    // 2. Open Salesman Details by tapping the salesman card
    await tester.tap(find.text('Rohan Kulkarni'));
    await tester.pumpAndSettle();

    expect(find.byType(LeaderSalesmanDetailScreen), findsOneWidget);
    expect(find.text('Salesman Details'), findsOneWidget);
    expect(find.text('50'), findsOneWidget);

    // 3. Edit salesman from Details screen
    await tester.tap(find.byTooltip('Edit Salesman'));
    await tester.pumpAndSettle();
    expect(find.text('Update Salesman'), findsAtLeastNWidgets(1));

    await tester.enterText(
      find.byType(TextFormField).at(0),
      'Rohan K. Updated',
    );
    await tester.scrollUntilVisible(
      find.text('Update Salesman').last,
      200,
      scrollable: find.byType(Scrollable).last,
    );
    await tester.tap(find.text('Update Salesman').last);
    await tester.pumpAndSettle();

    expect(savedId, 14);
    expect(savedName, 'Rohan K. Updated');
  });
}
