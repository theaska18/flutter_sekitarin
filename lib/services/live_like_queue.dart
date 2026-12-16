import 'package:flutter/foundation.dart';

import '../core/api_client.dart';

/// TikTok-style like queue: every tap is counted optimistically and sent to
/// the server one by one, so rapid taps never overwrite each other and the
/// displayed count stays stable while requests are in flight.
class LiveLikeQueue {
  LiveLikeQueue({
    required this.api,
    required this.liveId,
    required this.onCount,
    this.accountId,
    this.onError,
  });

  final ApiClient api;
  final int liveId;
  final String? accountId;
  final ValueChanged<int> onCount;
  final ValueChanged<Object>? onError;

  int _serverCount = 0;
  int _pending = 0;
  bool _sending = false;
  bool _disposed = false;

  int get count => _serverCount + _pending;

  /// Merges a server count (from initial load or polling) without dropping
  /// likes that are still queued locally.
  int syncServerCount(int serverCount) {
    if (serverCount > _serverCount) _serverCount = serverCount;
    return _serverCount + _pending;
  }

  void addLike() {
    if (_disposed) return;
    _pending++;
    onCount(_serverCount + _pending);
    _process();
  }

  Future<void> _process() async {
    if (_sending || _disposed) return;
    _sending = true;
    try {
      while (_pending > 0 && !_disposed) {
        try {
          final data = await api.post(
            'live/$liveId/like',
            const {},
            accountId,
          );
          if (_disposed) return;
          final server = (data['like_count'] as num?)?.toInt();
          if (server != null && server > _serverCount) _serverCount = server;
          _pending = _pending > 0 ? _pending - 1 : 0;
          onCount(_serverCount + _pending);
        } catch (error) {
          if (_disposed) return;
          _pending = 0;
          onCount(_serverCount);
          onError?.call(error);
          break;
        }
      }
    } finally {
      _sending = false;
    }
  }

  void dispose() {
    _disposed = true;
  }
}
