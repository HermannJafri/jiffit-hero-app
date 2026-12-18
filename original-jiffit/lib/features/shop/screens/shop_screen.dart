import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:cached_network_image/cached_network_image.dart';
import '../../../core/theme.dart';
import '../providers/cart_provider.dart';
import '../providers/products_provider.dart';
import '../../../core/app_language.dart';

class ShopScreen extends ConsumerStatefulWidget {
  const ShopScreen({super.key});

  @override
  ConsumerState<ShopScreen> createState() => _ShopScreenState();
}

class _ShopScreenState extends ConsumerState<ShopScreen> {
  String _query = '';
  String _activeFilter = 'All'; // 'All' | 'General' | 'For You'

  @override
  Widget build(BuildContext context) {
    final cart = ref.watch(cartProvider);
    final cartNotifier = ref.read(cartProvider.notifier);
    final cartCount = cartNotifier.itemCount;
    final productsAsync = ref.watch(shopProductsProvider);

    return Scaffold(
      backgroundColor: context.jf.bg,
      appBar: AppBar(
        backgroundColor: context.jf.surface,
        elevation: 0,
        leading: IconButton(
          icon: Icon(Icons.arrow_back_ios_new, size: 20, color: context.jf.textPrimary),
          onPressed: () => Navigator.of(context).pop(),
        ),
        title: Text(context.l10n.text('Jiffit Shop'),
            style: TextStyle(color: context.jf.textPrimary, fontWeight: FontWeight.w700, fontSize: 18)),
        centerTitle: false,
        actions: [
          Stack(children: [
            IconButton(
              icon: Icon(Icons.shopping_cart_outlined, color: context.jf.textPrimary),
              onPressed: () => context.push('/shop/cart'),
            ),
            if (cartCount > 0)
              Positioned(
                right: 8, top: 8,
                child: Container(
                  width: 16, height: 16,
                  decoration: BoxDecoration(shape: BoxShape.circle, color: context.jf.brandFill),
                  alignment: Alignment.center,
                  child: Text('$cartCount',
                      style: const TextStyle(fontSize: 10, color: Colors.white, fontWeight: FontWeight.w700)),
                ),
              ),
          ]),
          IconButton(
            icon: Icon(Icons.receipt_long_outlined, color: context.jf.textPrimary),
            onPressed: () => context.push('/shop/orders'),
            tooltip: context.l10n.text('My Orders'),
          ),
          // Separate from orders on purpose: an order is something bought and
          // charged for, equipment is something lent and owed nothing for.
          IconButton(
            icon: Icon(Icons.handyman_outlined, color: context.jf.textPrimary),
            onPressed: () => context.push('/shop/assets'),
            tooltip: context.l10n.text('My Equipment'),
          ),
        ],
        bottom: PreferredSize(
          preferredSize: Size.fromHeight(1),
          child: Divider(height: 1, color: context.jf.divider),
        ),
      ),
      body: RefreshIndicator(
        color: context.jf.brand,
        onRefresh: () async {
          ref.invalidate(shopProductsProvider);
          await ref.read(shopProductsProvider.future);
        },
        child: productsAsync.when(
          loading: () => Center(child: CircularProgressIndicator(color: context.jf.brand)),
          error: (e, _) => Center(child: Text(context.l10n.text('Failed to load products'), style: TextStyle(color: context.jf.textSecondary))),
          data: (products) {
            // Apply filter
            var visible = products;
            if (_activeFilter == 'General') {
              visible = visible.where((p) => p.isGeneral).toList();
            } else if (_activeFilter == 'For You') {
              visible = visible.where((p) => !p.isGeneral).toList();
            }
            if (_query.trim().isNotEmpty) {
              final q = _query.toLowerCase();
              visible = visible.where((p) =>
                  p.name.toLowerCase().contains(q) ||
                  (p.description?.toLowerCase().contains(q) ?? false) ||
                  p.shopCategoryName.toLowerCase().contains(q)
              ).toList();
            }

            // Group by shop category
            final groups = <String, List<ShopProductModel>>{};
            for (final p in visible) {
              (groups[p.shopCategoryName] ??= []).add(p);
            }

            return ListView(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
              children: [
                // Search
                TextField(
                  onChanged: (v) => setState(() => _query = v),
                  decoration: InputDecoration(
                    hintText: context.l10n.text('Search products...'),
                    hintStyle: const TextStyle(color: Color(0xFFBDBDBD), fontSize: 14),
                    prefixIcon: Icon(Icons.search, color: context.jf.textSecondary, size: 20),
                    contentPadding: const EdgeInsets.symmetric(vertical: 10),
                    fillColor: context.jf.surface, filled: true,
                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide(color: context.jf.divider)),
                    enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide(color: context.jf.divider)),
                    focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide(color: context.jf.brand)),
                  ),
                ),
                const SizedBox(height: 14),

                // Filter chips
                Row(
                  children: [
                    _FilterChip(label: 'All', active: _activeFilter == 'All', onTap: () => setState(() => _activeFilter = 'All')),
                    const SizedBox(width: 8),
                    _FilterChip(label: '🌐 General', active: _activeFilter == 'General', onTap: () => setState(() => _activeFilter = 'General')),
                    const SizedBox(width: 8),
                    _FilterChip(label: '⭐ For You', active: _activeFilter == 'For You', onTap: () => setState(() => _activeFilter = 'For You')),
                  ],
                ),
                const SizedBox(height: 16),

                if (visible.isEmpty)
                  Padding(
                    padding: const EdgeInsets.only(top: 60),
                    child: Center(
                      child: Column(
                        children: [
                          Icon(Icons.shopping_bag_outlined, size: 60, color: context.jf.brand.withAlpha(80)),
                          const SizedBox(height: 12),
                          Text(context.l10n.text('No products found'),
                              style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600, color: context.jf.textPrimary)),
                          const SizedBox(height: 4),
                          Text(context.l10n.text('Try a different filter or search'),
                              style: TextStyle(fontSize: 12, color: context.jf.textSecondary)),
                        ],
                      ),
                    ),
                  )
                else
                  ...groups.entries.map((e) => _CategoryGroup(
                        category: e.key,
                        products: e.value,
                        cart: cart,
                        onAddToCart: (p) {
                          ref.read(cartProvider.notifier).add(CartItem(
                                id: '${p.id}',
                                name: p.name,
                                size: p.sizeList.isEmpty ? 'Standard' : p.sizeList.first,
                                price: p.price,
                              ));
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(
                              content: Text('${p.name} added to cart'),
                              duration: const Duration(seconds: 1),
                              action: SnackBarAction(label: 'View Cart', onPressed: () => context.push('/shop/cart')),
                            ),
                          );
                        },
                      )),
              ],
            );
          },
        ),
      ),
    );
  }
}

class _FilterChip extends StatelessWidget {
  final String label;
  final bool active;
  final VoidCallback onTap;
  const _FilterChip({required this.label, required this.active, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
        decoration: BoxDecoration(
          color: active ? context.jf.brand : Colors.transparent,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: active ? context.jf.brand : context.jf.divider),
        ),
        child: Text(context.l10n.text(label), style: TextStyle(
          fontSize: 12,
          fontWeight: FontWeight.w600,
          color: active ? Colors.white : context.jf.textPrimary,
        )),
      ),
    );
  }
}

class _CategoryGroup extends StatelessWidget {
  final String category;
  final List<ShopProductModel> products;
  final List<CartItem> cart;
  final void Function(ShopProductModel) onAddToCart;

  const _CategoryGroup({
    required this.category,
    required this.products,
    required this.cart,
    required this.onAddToCart,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.only(bottom: 10, top: 6),
          child: Text(category,
              style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: context.jf.textPrimary)),
        ),
        GridView.builder(
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: 2,
            crossAxisSpacing: 12,
            mainAxisSpacing: 12,
            childAspectRatio: 0.58,
          ),
          itemCount: products.length,
          itemBuilder: (_, i) {
            final p = products[i];
            final inCart = cart.any((c) => c.id == '${p.id}');
            return _ProductCard(
              product: p,
              inCart: inCart,
              onAdd: () => onAddToCart(p),
            );
          },
        ),
        const SizedBox(height: 18),
      ],
    );
  }
}

class _ProductCard extends StatelessWidget {
  final ShopProductModel product;
  final bool inCart;
  final VoidCallback onAdd;

  const _ProductCard({required this.product, required this.inCart, required this.onAdd});

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: context.jf.surface,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: context.jf.divider),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Stack(children: [
            ClipRRect(
              borderRadius: const BorderRadius.vertical(top: Radius.circular(14)),
              child: AspectRatio(
                aspectRatio: 1,
                child: product.imageUrl != null
                    ? CachedNetworkImage(
                        imageUrl: product.imageUrl!,
                        fit: BoxFit.cover,
                        errorWidget: (_, __, ___) => Container(
                          color: context.jf.brand.withAlpha(15),
                          child: Icon(Icons.inventory_2_outlined, size: 48, color: context.jf.brand),
                        ),
                      )
                    : Container(
                        color: context.jf.brand.withAlpha(15),
                        child: Icon(Icons.inventory_2_outlined, size: 48, color: context.jf.brand),
                      ),
              ),
            ),
            // Says it before the price is read, because the price on a lent
            // thing is not a price — it is what the company paid, and a hero
            // seeing ₹3,000 with no explanation would reasonably assume it was
            // coming off their pay.
            if (product.isLent)
              Positioned(
                top: 8, right: 8,
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                  decoration: BoxDecoration(
                    color: const Color(0xFF2563EB),
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: Text(context.l10n.text('Returnable'),
                      style: const TextStyle(fontSize: 10, color: Colors.white, fontWeight: FontWeight.w700)),
                ),
              ),
            // Tag: General or For You
            if (!product.isGeneral)
              Positioned(
                top: 8, left: 8,
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                  decoration: BoxDecoration(
                    color: const Color(0xFFF59E0B),
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: Text(context.l10n.text('⭐ For You'),
                      style: TextStyle(fontSize: 10, color: Colors.white, fontWeight: FontWeight.w700)),
                ),
              ),
          ]),
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 10, 12, 12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(product.name,
                    style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: context.jf.textPrimary),
                    maxLines: 2, overflow: TextOverflow.ellipsis),
                const SizedBox(height: 4),
                if (product.isLent)
                  Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(context.l10n.text('No deduction'),
                        style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700, color: context.jf.success)),
                    Text(context.l10n.text('Company tool — return it'),
                        style: TextStyle(fontSize: 11, color: context.jf.textSecondary)),
                  ])
                else
                  Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
                    Text('₹${product.price.toStringAsFixed(0)}',
                        style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700, color: context.jf.brand)),
                    if (product.mrp != null && product.mrp! > product.price) ...[
                      const SizedBox(width: 4),
                      Text('₹${product.mrp!.toStringAsFixed(0)}',
                          style: TextStyle(
                            fontSize: 11, color: context.jf.textSecondary,
                            decoration: TextDecoration.lineThrough,
                          )),
                    ],
                  ]),
                const SizedBox(height: 8),
                SizedBox(
                  width: double.infinity,
                  height: 32,
                  child: ElevatedButton(
                    onPressed: inCart ? null : onAdd,
                    style: ElevatedButton.styleFrom(
                      backgroundColor: inCart ? context.jf.success : context.jf.brand,
                      foregroundColor: Colors.white,
                      padding: EdgeInsets.zero,
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                      textStyle: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
                    ),
                    child: Text(context.l10n.text(
                      inCart ? 'Added' : (product.isLent ? 'Request' : 'Add to Cart'),
                    )),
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
