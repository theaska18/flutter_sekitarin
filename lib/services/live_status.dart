import '../core/api_client.dart';

/// Returns the active live hosted by [accountId], or null when none/error.
Future<Map<String, dynamic>?> fetchActiveLiveForAccount(
  ApiClient api,
  int accountId,
) async {
  try {
    final data = await api.get(
      'live',
      query: {'host_account_id': '$accountId'},
    );
    if (data is Map && data['data'] is List) {
      for (final row in data['data'] as List) {
        if (row is Map &&
            '${row['status']}' == 'live' &&
            row['live_id'] is int) {
          return Map<String, dynamic>.from(row);
        }
      }
    }
  } catch (_) {}
  return null;
}
