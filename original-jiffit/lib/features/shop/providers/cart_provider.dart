import 'package:flutter_riverpod/flutter_riverpod.dart';

class CartItem {
  final String id;
  final String name;
  final String size;
  final double price;
  int quantity;

  CartItem({
    required this.id,
    required this.name,
    required this.size,
    required this.price,
    this.quantity = 1,
  });

  CartItem copyWith({int? quantity}) {
    return CartItem(id: id, name: name, size: size, price: price, quantity: quantity ?? this.quantity);
  }
}

class CartNotifier extends StateNotifier<List<CartItem>> {
  CartNotifier() : super([]);

  void add(CartItem item) {
    final idx = state.indexWhere((i) => i.id == item.id);
    if (idx >= 0) {
      final updated = [...state];
      updated[idx] = updated[idx].copyWith(quantity: updated[idx].quantity + 1);
      state = updated;
    } else {
      state = [...state, item];
    }
  }

  void increment(String id) {
    state = state.map((i) => i.id == id ? i.copyWith(quantity: i.quantity + 1) : i).toList();
  }

  void decrement(String id) {
    final item = state.firstWhere((i) => i.id == id);
    if (item.quantity <= 1) {
      remove(id);
    } else {
      state = state.map((i) => i.id == id ? i.copyWith(quantity: i.quantity - 1) : i).toList();
    }
  }

  /// Empties the basket once its contents have become an order.
  void clear() {
    state = [];
  }

  void remove(String id) {
    state = state.where((i) => i.id != id).toList();
  }

  double get subtotal => state.fold(0, (sum, i) => sum + i.price * i.quantity);
  double get discount => subtotal > 0 ? subtotal * 0.05 : 0;
  double get platformFee => state.isNotEmpty ? 10.0 : 0;
  double get total => subtotal - discount + platformFee;
  int get itemCount => state.fold(0, (sum, i) => sum + i.quantity);
}

final cartProvider = StateNotifierProvider<CartNotifier, List<CartItem>>((ref) => CartNotifier());
