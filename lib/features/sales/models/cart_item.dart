class CartItem {
  final int productId;
  final String namaProduk;
  final String? barcode;

  final int hpp;
  final int price;

  int qty;
  int discount;

  CartItem({
    required this.productId,
    required this.namaProduk,
    this.barcode,
    required this.hpp,
    required this.price,
    this.qty = 1,
    this.discount = 0,
  });

  int get subtotal {
    return price * qty;
  }

  int get total {
    return subtotal - discount;
  }

  int get totalHpp {
    return hpp * qty;
  }

  int get profit {
    return total - totalHpp;
  }

  CartItem copy() {
    return CartItem(
      productId: productId,
      namaProduk: namaProduk,
      barcode: barcode,
      hpp: hpp,
      price: price,
      qty: qty,
      discount: discount,
    );
  }
}
