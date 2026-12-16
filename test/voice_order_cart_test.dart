import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'package:ozie/core/models.dart';
import 'package:ozie/core/voice_order_service.dart';
import 'package:ozie/screens/cart_screen.dart';
import 'package:ozie/screens/orderbox_screen.dart';
import 'package:ozie/screens/tabs/catalog_tab.dart';

void main() {
  test('RetailerVoiceConfirmResult.fromResponse parses cart totals and message',
      () {
    final result = RetailerVoiceConfirmResult.fromResponse({
      'success': true,
      'message': 'Voice order confirmed and saved to cart successfully.',
      'data': {
        'cart': {
          'items_count': 2,
          'net_payable': 2500.0,
        },
        'message': 'The order was saved to your cart.',
      },
    });

    expect(result.hasCartSummary, isTrue);
    expect(result.cartItemsCount, 2);
    expect(result.cartTotal, 2500.0);
    expect(result.message, 'The order was saved to your cart.');
  });

  testWidgets(
      'OrderboxScreen retailer Add to Cart updates cart count and opens CartScreen with items',
      (tester) async {
    CatalogTabState.cartCountNotifier.value = 0;
    var confirmedCount = 0;

    final draft = VoiceDraft.fromJson({
      'transcript': 'Do case Classic Malt',
      'items': [
        {
          'product_id': 11,
          'product_name': 'Classic Malt',
          'spoken_name': 'classic malt',
          'quantity': 2,
          'price': 1250,
          'matched': true,
        },
      ],
    });

    await tester.pumpWidget(
      MaterialApp(
        home: OrderboxScreen(
          initialDraft: draft,
          onConfirmRetailerOrder: (items) async {
            confirmedCount = items.length;
            return const RetailerVoiceConfirmResult(
              message: 'Added to Cart',
              cartItemsCount: 1,
              cartTotal: 2500,
              hasCartSummary: true,
            );
          },
          cartScreenBuilder: (_) => CartScreen(
            initialMessage: 'Added to Cart',
            fetchCart: () async => const RetailerCart(
              itemsCount: 1,
              items: [
                CartItem(
                  cartId: 101,
                  productId: 11,
                  productName: 'Classic Malt',
                  quantity: 2,
                  unitPrice: 1250,
                  itemGross: 2500,
                  itemFinal: 2500,
                  stock: 20,
                ),
              ],
              summary: CartSummary(
                grossTotal: 2500,
                netPayable: 2500,
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pump();

    expect(find.text('Add to Cart'), findsOneWidget);
    await tester.tap(find.text('Add to Cart'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));

    expect(confirmedCount, 1);
    expect(CatalogTabState.cartCountNotifier.value, 1);
    expect(find.byType(CartScreen), findsOneWidget);
    expect(find.text('Classic Malt'), findsOneWidget);
    expect(find.text('Proceed to Checkout'), findsOneWidget);
    expect(find.text('Added to Cart'), findsAtLeastNWidgets(1));
  });

  test(
      'confirmRetailerOrder falls back to addToCart when cart already has other items and voice item was not persisted',
      () async {
    final addedCalls = <(int, int)>[];
    var cartReads = 0;

    final items = [
      VoiceItem({
        'product_id': 22,
        'product_name': 'Amber Ale',
        'quantity': 3,
        'price': 900,
        'matched': true,
      }),
    ];

    final result = await VoiceOrderService.confirmRetailerOrder(
      items,
      confirmPost: (_, {String promoCode = ''}) async => {
        'success': true,
        'data': {
          // Server reports 1 existing item, not the new voice item #22.
          'cart': {'items_count': 1, 'net_payable': 500.0},
          'message': 'Voice order confirmed.',
        },
      },
      getCart: () async {
        cartReads++;
        if (cartReads <= 2) {
          // Before & immediately after confirm: only existing product #10.
          return const RetailerCart(
            itemsCount: 1,
            items: [
              CartItem(
                cartId: 1,
                productId: 10,
                productName: 'Existing Beer',
                quantity: 1,
                unitPrice: 500,
                itemGross: 500,
                itemFinal: 500,
              ),
            ],
            summary: CartSummary(grossTotal: 500, netPayable: 500),
          );
        }
        // After addToCart fallback: both #10 and #22 are in cart.
        return const RetailerCart(
          itemsCount: 2,
          items: [
            CartItem(
              cartId: 1,
              productId: 10,
              productName: 'Existing Beer',
              quantity: 1,
              unitPrice: 500,
              itemGross: 500,
              itemFinal: 500,
            ),
            CartItem(
              cartId: 2,
              productId: 22,
              productName: 'Amber Ale',
              quantity: 3,
              unitPrice: 900,
              itemGross: 2700,
              itemFinal: 2700,
            ),
          ],
          summary: CartSummary(grossTotal: 3200, netPayable: 3200),
        );
      },
      addToCart: (productId, {int quantity = 1}) async {
        addedCalls.add((productId, quantity));
        return AddToCartResult(productId: productId, cartCount: 2);
      },
    );

    expect(addedCalls, [(22, 3)]);
    expect(result.cartItemsCount, 2);
    expect(result.cartTotal, 3200.0);
  });

  test(
      'confirmRetailerOrder does not duplicate when server already added voice item to cart',
      () async {
    final addedCalls = <(int, int)>[];
    var cartReads = 0;

    final items = [
      VoiceItem({
        'product_id': 22,
        'product_name': 'Amber Ale',
        'quantity': 2,
        'price': 900,
        'matched': true,
      }),
    ];

    final result = await VoiceOrderService.confirmRetailerOrder(
      items,
      confirmPost: (_, {String promoCode = ''}) async => {
        'success': true,
        'data': {
          'cart': {'items_count': 1, 'net_payable': 1800.0},
          'message': 'Saved to cart.',
        },
      },
      getCart: () async {
        cartReads++;
        if (cartReads == 1) {
          return const RetailerCart(itemsCount: 0, items: []);
        }
        return const RetailerCart(
          itemsCount: 1,
          items: [
            CartItem(
              cartId: 2,
              productId: 22,
              productName: 'Amber Ale',
              quantity: 2,
              unitPrice: 900,
              itemGross: 1800,
              itemFinal: 1800,
            ),
          ],
          summary: CartSummary(grossTotal: 1800, netPayable: 1800),
        );
      },
      addToCart: (productId, {int quantity = 1}) async {
        addedCalls.add((productId, quantity));
        return AddToCartResult(productId: productId, cartCount: 1);
      },
    );

    expect(addedCalls, isEmpty);
    expect(result.cartItemsCount, 1);
    expect(result.cartTotal, 1800.0);
  });
}
