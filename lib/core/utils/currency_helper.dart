import 'package:intl/intl.dart';

class CurrencyHelper {
  static final NumberFormat _rupiah = NumberFormat.currency(
    locale: 'id_ID',
    symbol: 'Rp ',
    decimalDigits: 0,
  );

  static String format(num amount) {
    return _rupiah.format(amount);
  }
}
