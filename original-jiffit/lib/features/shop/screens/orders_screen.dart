import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import '../../../core/theme.dart';
import '../../../core/app_language.dart';
import '../providers/orders_provider.dart';

/// The hero's own shop orders.
///
/// This screen used to render three hardcoded examples — a delivered jacket, a
/// dispatched pair of gloves — so every hero was shown the same deliveries
/// that had never happened, against a shop that could not take an order at
/// all. It reads their real orders now.
class OrdersScreen extends ConsumerWidget {
  const OrdersScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final orders = ref.watch(shopOrdersProvider);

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
          context.l10n.text('My Orders'),
          style: TextStyle(color: context.jf.textPrimary, fontWeight: FontWeight.w700, fontSize: 18),
        ),
        centerTitle: false,
      ),
      body: orders.when(
        loading: () => Center(child: CircularProgressIndicator(color: context.jf.brand)),
        error: (_, __) => _Empty(
          icon: Icons.wifi_off_rounded,
          message: context.l10n.text('Could not load your orders. Pull down to try again.'),
          onRefresh: () => ref.invalidate(shopOrdersProvider),
        ),
        data: (list) {
          if (list.isEmpty) {
            return _Empty(
              icon: Icons.shopping_bag_outlined,
              message: context.l10n.text('You have not ordered anything yet.'),
              onRefresh: () => ref.invalidate(shopOrdersProvider),
            );
          }
          return RefreshIndicator(
            color: context.jf.brand,
            onRefresh: () async => ref.invalidate(shopOrdersProvider),
            child: ListView.builder(
              padding: const EdgeInsets.all(16),
              itemCount: list.length,
              itemBuilder: (_, i) => _OrderCard(order: list[i]),
            ),
          );
        },
      ),
    );
  }
}

class _Empty extends StatelessWidget {
  const _Empty({required this.icon, required this.message, required this.onRefresh});
  final IconData icon;
  final String message;
  final VoidCallback onRefresh;

  @override
  Widget build(BuildContext context) {
    return RefreshIndicator(
      color: context.jf.brand,
      onRefresh: () async => onRefresh(),
      child: ListView(
        children: [
          const SizedBox(height: 120),
          Icon(icon, size: 46, color: context.jf.textSecondary),
          const SizedBox(height: 14),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 40),
            child: Text(
              message,
              textAlign: TextAlign.center,
              style: TextStyle(color: context.jf.textSecondary, height: 1.5),
            ),
          ),
        ],
      ),
    );
  }
}

class _OrderCard extends ConsumerWidget {
  const _OrderCard({required this.order});
  final ShopOrder order;

  (Color, String) _status(BuildContext context) => switch (order.status) {
        'PLACED' => (context.jf.warning, 'Placed'),
        'CONFIRMED' => (context.jf.brand, 'Confirmed'),
        'DISPATCHED' => (Colors.indigo, 'On the way'),
        'DELIVERED' => (context.jf.success, 'Delivered'),
        'CANCELLED' => (context.jf.danger, 'Cancelled'),
        _ => (context.jf.textSecondary, order.status),
      };

  Future<void> _cancel(BuildContext context, WidgetRef ref) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(ctx.l10n.text('Cancel this order?')),
        content: Text(ctx.l10n.text('The items go back into stock and nothing is deducted.')),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text(ctx.l10n.text('Keep it'))),
          TextButton(onPressed: () => Navigator.pop(ctx, true), child: Text(ctx.l10n.text('Cancel order'))),
        ],
      ),
    );
    if (confirmed != true) return;
    try {
      await cancelShopOrder(order.id);
      ref.invalidate(shopOrdersProvider);
    } on ShopOrderFailure catch (e) {
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(e.message), backgroundColor: Colors.red),
      );
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final (statusColor, statusLabel) = _status(context);

    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: context.jf.surface,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: context.jf.divider),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  order.orderNo,
                  style: TextStyle(fontWeight: FontWeight.w800, color: context.jf.textPrimary),
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration: BoxDecoration(
                  color: statusColor.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(6),
                ),
                child: Text(
                  l10n.text(statusLabel),
                  style: TextStyle(color: statusColor, fontSize: 11, fontWeight: FontWeight.w600),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          for (final item in order.items)
            Padding(
              padding: const EdgeInsets.only(bottom: 4),
              child: Text(
                '${item.quantity} × ${item.name}'
                '${item.size != null && item.size!.isNotEmpty ? ' (${item.size})' : ''}',
                style: TextStyle(fontSize: 13, color: context.jf.textSecondary),
              ),
            ),
          const SizedBox(height: 8),
          Row(
            children: [
              Icon(Icons.calendar_today_outlined, size: 14, color: context.jf.textSecondary),
              const SizedBox(width: 6),
              Text(
                DateFormat('dd MMM yyyy').format(order.placedAt),
                style: TextStyle(fontSize: 12, color: context.jf.textSecondary),
              ),
              const Spacer(),
              Text(
                '₹${order.itemsTotal.toStringAsFixed(0)}',
                style: TextStyle(fontWeight: FontWeight.w800, color: context.jf.textPrimary),
              ),
            ],
          ),
          const SizedBox(height: 6),
          // Said on every order, because it is the part a hero will ask about:
          // nothing was paid at the till, it comes out of the month's pay.
          Text(
            order.paymentMethod == 'CASH'
                ? l10n.text('Pay at your hub')
                : l10n.text('Deducted from your pay once delivered'),
            style: TextStyle(fontSize: 12, color: context.jf.textSecondary),
          ),
          if (order.cancelReason != null) ...[
            const SizedBox(height: 6),
            Text(
              order.cancelReason!,
              style: TextStyle(fontSize: 12, color: context.jf.danger),
            ),
          ],
          if (order.isCancellable) ...[
            const SizedBox(height: 8),
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton(
                onPressed: () => _cancel(context, ref),
                child: Text(l10n.text('Cancel order'), style: TextStyle(color: context.jf.danger)),
              ),
            ),
          ],
        ],
      ),
    );
  }
}
