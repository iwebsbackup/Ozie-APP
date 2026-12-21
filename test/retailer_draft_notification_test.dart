import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'package:ozie/core/models.dart';
import 'package:ozie/core/notification_router.dart';
import 'package:ozie/screens/notifications_screen.dart';
import 'package:ozie/screens/tabs/orders_tab.dart';

void main() {
  test('extracts draft order id and resolves retailer draft notification link',
      () {
    expect(
      isDraftOrderReviewNotification(
        title: 'Orderezee',
        message: 'New draft order #973 submitted for your review.',
      ),
      isTrue,
    );
    expect(
      extractDraftOrderId('New draft order #973 submitted for your review.'),
      973,
    );
    expect(
      extractDraftOrderId('Order ready for review', relatedId: 456),
      456,
    );
    expect(
      resolveRetailerNotificationLink(
        title: 'Orderezee',
        message: 'New draft order #973 submitted for your review.',
      ),
      'review_orders',
    );
    expect(
      resolveRetailerNotificationLink(
        link: 'https://example.com',
        title: 'Orderezee',
        message: 'New draft order #973 submitted for your review.',
      ),
      'https://example.com',
    );
    expect(
      resolveRetailerNotificationLink(
        title: 'Payment Update',
        message: 'Payment received for invoice #12.',
      ),
      isNull,
    );
  });

  test('AppNotification.fromJson preserves relatedId and copyWith', () {
    final n = AppNotification.fromJson({
      'id': 10,
      'title': 'Orderezee',
      'message': 'New draft order #973 submitted for your review.',
      'is_read': false,
      'related_id': 973,
    });
    expect(n.relatedId, 973);
    expect(n.isRead, isFalse);
    final read = n.copyWith(isRead: true);
    expect(read.isRead, isTrue);
    expect(read.relatedId, 973);
  });

  testWidgets(
      'Tapping retailer draft order notification opens ReviewOrdersScreen with order highlighted',
      (tester) async {
    int? markedReadId;
    await tester.pumpWidget(
      MaterialApp(
        home: NotificationsScreen(
          route: 'v1/retailer/notifications',
          fetchNotifications: ({int page = 1, int limit = 20}) async =>
              NotificationsPage(
            unreadCount: 1,
            notifications: [
              AppNotification(
                id: 1,
                title: 'Orderezee',
                message: 'New draft order #973 submitted for your review.',
                isRead: false,
                createdAt: '2026-12-12 14:00:00',
              ),
              AppNotification(
                id: 2,
                title: 'Orderezee',
                message: 'New draft order #972 submitted for your review.',
                isRead: true,
                link: 'review_orders',
                createdAt: '2026-12-12 11:33:00',
              ),
            ],
          ),
          onMarkRead: (id) async {
            markedReadId = id;
          },
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(
      find.text('New draft order #973 submitted for your review.'),
      findsOneWidget,
    );
    // Raw internal key should not be rendered as a chip sublabel.
    expect(find.text('review_orders'), findsNothing);

    await tester.tap(
      find.text('New draft order #973 submitted for your review.'),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    expect(markedReadId, 1);
    final reviewScreen =
        tester.widget<ReviewOrdersScreen>(find.byType(ReviewOrdersScreen));
    expect(reviewScreen.highlightOrderId, 973);
  });

  testWidgets(
      'Salesman NotificationsScreen does not route draft order text to retailer ReviewOrdersScreen',
      (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: NotificationsScreen(
          route: 'v1/salesman/notifications',
          fetchNotifications: ({int page = 1, int limit = 20}) async =>
              const NotificationsPage(
            notifications: [
              AppNotification(
                id: 5,
                title: 'Draft Update',
                message: 'New draft order #973 submitted for review.',
                isRead: true,
              ),
            ],
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('New draft order #973 submitted for review.'));
    await tester.pumpAndSettle();

    expect(find.byType(ReviewOrdersScreen), findsNothing);
  });

  testWidgets('ReviewOrdersScreen expands highlighted draft order',
      (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: ReviewOrdersScreen(
          highlightOrderId: 973,
          fetchReviewOrders: () async => const ReviewOrdersData(
            draftCount: 2,
            draftOrders: [
              DraftOrder(
                orderId: 973,
                orderNumber: '#ORD-973',
                salesmanName: 'Rahul',
                total: 1200,
                canApprove: true,
                totalItems: 2,
                items: [
                  DraftOrderItem(
                    id: 11,
                    productId: 101,
                    productName: 'Test Item A',
                    productPrice: 600,
                    productQuantity: 2,
                    productTotalprice: 1200,
                  ),
                ],
                summary: DraftOrderSummary(
                  totalPrice: 1200,
                  netPayable: 1200,
                ),
              ),
              DraftOrder(
                orderId: 972,
                orderNumber: '#ORD-972',
                salesmanName: 'Amit',
                total: 500,
                canApprove: true,
                totalItems: 1,
                items: [
                  DraftOrderItem(
                    id: 12,
                    productId: 102,
                    productName: 'Test Item B',
                    productPrice: 500,
                    productQuantity: 1,
                    productTotalprice: 500,
                  ),
                ],
                summary: DraftOrderSummary(
                  totalPrice: 500,
                  netPayable: 500,
                ),
              ),
            ],
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('View Orders'), findsOneWidget);
    expect(find.text('Review'), findsOneWidget);
    expect(find.text('Approved'), findsOneWidget);
    expect(find.text('#ORD-973'), findsOneWidget);
    expect(find.text('#ORD-972'), findsOneWidget);
    // Highlighted order #973 is expanded so its item & Approve button are visible.
    expect(find.text('Test Item A'), findsOneWidget);
    expect(find.text('Approve'), findsOneWidget);
    // Non-highlighted order #972 remains collapsed.
    expect(find.text('Test Item B'), findsNothing);
  });
}
