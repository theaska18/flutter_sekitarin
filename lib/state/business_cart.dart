/// In-memory carts per business account so leaving the catalog (back) and
/// reopening the same business keeps the chosen items.
class BusinessCart {
  BusinessCart._();

  static final Map<int, Map<int, int>> _carts = {};

  static Map<int, int> itemsFor(int accountId) {
    return Map<int, int>.from(_carts[accountId] ?? const {});
  }

  static void save(int accountId, Map<int, int> items) {
    final clean = <int, int>{
      for (final entry in items.entries)
        if (entry.key > 0 && entry.value > 0) entry.key: entry.value,
    };
    if (clean.isEmpty) {
      _carts.remove(accountId);
    } else {
      _carts[accountId] = clean;
    }
  }

  static void clear(int accountId) => _carts.remove(accountId);
}
