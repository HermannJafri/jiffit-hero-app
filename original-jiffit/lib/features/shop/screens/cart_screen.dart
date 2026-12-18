import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/theme.dart';
import '../providers/cart_provider.dart';
import '../providers/orders_provider.dart';
import '../../../core/app_language.dart';

class CartScreen extends ConsumerStatefulWidget {
  const CartScreen({super.key});

  @override
  ConsumerState<CartScreen> createState() => _CartScreenState();
}

class _CartScreenState extends ConsumerState<CartScreen> {
  bool _placing = false;

  /// Sends the basket as an order.
  ///
  /// Nothing is charged here. The office confirms and dispatches it, and the
  /// cost reaches the hero as a deduction on the payslip once it has actually
  /// been handed over — so the confirmation says that rather than "paid".
  Future<void> _placeOrder(BuildContext context, WidgetRef ref) async {
    final cart = ref.read(cartProvider);
    if (cart.isEmpty) return;
    setState(() => _placing = true);
    try {
      final order = await placeShopOrder(cart);
      ref.read(cartProvider.notifier).clear();
      ref.invalidate(shopOrdersProvider);
      if (!context.mounted) return;
      Navigator.of(context).pop();
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            '${context.l10n.text('Order placed')} · ${order.orderNo}',
          ),
        ),
      );
    } on ShopOrderFailure catch (e) {
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(e.message), backgroundColor: Colors.red),
      );
    } finally {
      if (mounted) setState(() => _placing = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final cart = ref.watch(cartProvider);
    final notifier = ref.read(cartProvider.notifier);

    return Scaffold(
      backgroundColor: context.jf.bg,
      appBar: AppBar(
        backgroundColor: context.jf.surface,
        elevation: 0,
        leading: IconButton(
          icon: Icon(Icons.arrow_back_ios_new, size: 20, color: context.jf.textPrimary),
          onPressed: () => Navigator.of(context).pop(),
        ),
        title: Text(
          'Cart (${notifier.itemCount})',
          style: TextStyle(color: context.jf.textPrimary, fontWeight: FontWeight.w700, fontSize: 18),
        ),
        centerTitle: false,
        bottom: PreferredSize(
          preferredSize: Size.fromHeight(1),
          child: Divider(height: 1, color: context.jf.divider),
        ),
      ),
      body: cart.isEmpty
          ? const _EmptyCart()
          : Column(
              children: [
                Expanded(
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      children: [
                        // ── Cart items ─────────────────────────────────────
                        ...cart.map((item) => _CartItemCard(
                              item: item,
                              onIncrement: () => ref.read(cartProvider.notifier).increment(item.id),
                              onDecrement: () => ref.read(cartProvider.notifier).decrement(item.id),
                              onRemove: () => ref.read(cartProvider.notifier).remove(item.id),
                            )),

                        const SizedBox(height: 16),

                        // ── Price Details ──────────────────────────────────
                        Container(
                          width: double.infinity,
                          padding: const EdgeInsets.all(18),
                          decoration: BoxDecoration(
                            color: context.jf.surface,
                            borderRadius: BorderRadius.circular(14),
                            border: Border.all(color: context.jf.divider),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(context.l10n.text('Price Details'),
                                style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700, color: context.jf.textPrimary),
                              ),
                              const SizedBox(height: 14),
                              Divider(color: context.jf.divider, height: 1),
                              const SizedBox(height: 14),
                              _PriceRow(
                                label: 'Subtotal',
                                value: '₹${notifier.subtotal.toStringAsFixed(0)}',
                              ),
                              const SizedBox(height: 10),
                              _PriceRow(
                                label: 'Discount (5%)',
                                value: '- ₹${notifier.discount.toStringAsFixed(0)}',
                                valueColor: context.jf.success,
                              ),
                              const SizedBox(height: 10),
                              Row(
                                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                children: [
                                  Row(
                                    children: [
                                      Text(context.l10n.text('Platform Fee'), style: TextStyle(fontSize: 14, color: context.jf.textSecondary)),
                                      const SizedBox(width: 4),
                                      Tooltip(
                                        message: 'A small fee to maintain the platform',
                                        child: Icon(Icons.info_outline, size: 14, color: context.jf.textSecondary),
                                      ),
                                    ],
                                  ),
                                  Text(
                                    '₹${notifier.platformFee.toStringAsFixed(0)}',
                                    style: TextStyle(fontSize: 14, color: context.jf.textSecondary),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 14),
                              Divider(color: context.jf.divider, height: 1),
                              const SizedBox(height: 14),
                              Row(
                                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                children: [
                                  Text(context.l10n.text('Total Amount'),
                                    style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700, color: context.jf.textPrimary),
                                  ),
                                  Text(
                                    '₹${notifier.total.toStringAsFixed(0)}',
                                    style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800, color: context.jf.brand),
                                  ),
                                ],
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 16),
                      ],
                    ),
                  ),
                ),

                // ── Checkout button ──────────────────────────────────────
                Container(
                  padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
                  color: context.jf.surface,
                  child: Column(
                    children: [
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Text(
                            '₹${notifier.total.toStringAsFixed(0)}',
                            style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800, color: context.jf.brand),
                          ),
                          Text(context.l10n.text('${notifier.itemCount} item${notifier.itemCount == 1 ? '' : 's'}'),
                            style: TextStyle(fontSize: 13, color: context.jf.textSecondary),
                          ),
                        ],
                      ),
                      const SizedBox(height: 10),
                      SizedBox(
                        width: double.infinity,
                        child: ElevatedButton(
                          onPressed: _placing ? null : () => _placeOrder(context, ref),
                          style: ElevatedButton.styleFrom(
                            backgroundColor: context.jf.brandFill,
                            foregroundColor: Colors.white,
                            minimumSize: const Size(double.infinity, 52),
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                            textStyle: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
                          ),
                          child: _placing
                              ? const SizedBox(
                                  width: 22,
                                  height: 22,
                                  child: CircularProgressIndicator(
                                      color: Colors.white, strokeWidth: 2.5),
                                )
                              : Text(context.l10n.text('Place Order')),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
    );
  }
}

class _CartItemCard extends StatelessWidget {
  final CartItem item;
  final VoidCallback onIncrement;
  final VoidCallback onDecrement;
  final VoidCallback onRemove;

  const _CartItemCard({
    required this.item,
    required this.onIncrement,
    required this.onDecrement,
    required this.onRemove,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: context.jf.surface,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: context.jf.divider),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Product image
          Container(
            width: 70,
            height: 70,
            decoration: BoxDecoration(
              color: context.jf.brand.withAlpha(15),
              borderRadius: BorderRadius.circular(10),
            ),
            child: Icon(Icons.inventory_2_outlined, size: 32, color: context.jf.brand),
          ),

          const SizedBox(width: 14),

          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            item.name,
                            style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: context.jf.textPrimary),
                          ),
                          const SizedBox(height: 3),
                          Text(item.size, style: TextStyle(fontSize: 12, color: context.jf.textSecondary)),
                          const SizedBox(height: 4),
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                            decoration: BoxDecoration(
                              color: context.jf.successSoft,
                              borderRadius: BorderRadius.circular(4),
                            ),
                            child: Text(context.l10n.text('In Stock'), style: TextStyle(fontSize: 10, color: context.jf.success, fontWeight: FontWeight.w600)),
                          ),
                        ],
                      ),
                    ),
                    // Remove button
                    GestureDetector(
                      onTap: onRemove,
                      child: Icon(Icons.close, size: 18, color: context.jf.textSecondary),
                    ),
                  ],
                ),

                const SizedBox(height: 10),

                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      '₹${(item.price * item.quantity).toStringAsFixed(0)}',
                      style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700, color: context.jf.brand),
                    ),
                    // Qty controls
                    Row(
                      children: [
                        _QtyButton(icon: Icons.remove, onTap: onDecrement),
                        Container(
                          width: 36,
                          height: 32,
                          alignment: Alignment.center,
                          decoration: BoxDecoration(
                            border: Border.symmetric(horizontal: BorderSide(color: context.jf.divider)),
                          ),
                          child: Text('${item.quantity}', style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w700)),
                        ),
                        _QtyButton(icon: Icons.add, onTap: onIncrement),
                      ],
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _QtyButton extends StatelessWidget {
  final IconData icon;
  final VoidCallback onTap;

  const _QtyButton({required this.icon, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        width: 32,
        height: 32,
        decoration: BoxDecoration(
          border: Border.all(color: context.jf.divider),
          borderRadius: BorderRadius.circular(6),
        ),
        child: Icon(icon, size: 16, color: context.jf.brand),
      ),
    );
  }
}

class _PriceRow extends StatelessWidget {
  final String label;
  final String value;
  final Color? valueColor;

  const _PriceRow({required this.label, required this.value, this.valueColor});

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Text(context.l10n.text(label), style: TextStyle(fontSize: 14, color: context.jf.textSecondary)),
        Text(value, style: TextStyle(fontSize: 14, color: valueColor ?? context.jf.textSecondary, fontWeight: FontWeight.w500)),
      ],
    );
  }
}

class _EmptyCart extends StatelessWidget {
  const _EmptyCart();

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(Icons.shopping_cart_outlined, size: 72, color: context.jf.brand.withAlpha(100)),
          const SizedBox(height: 16),
          Text(context.l10n.text('Your cart is empty'), style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700, color: context.jf.textPrimary)),
          const SizedBox(height: 8),
          Text(context.l10n.text('Add items from the shop'), style: TextStyle(fontSize: 14, color: context.jf.textSecondary)),
          const SizedBox(height: 24),
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: Text(context.l10n.text('Browse Shop'), style: TextStyle(color: context.jf.brand, fontWeight: FontWeight.w600)),
          ),
        ],
      ),
    );
  }
}
