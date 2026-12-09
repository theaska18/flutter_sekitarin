import 'package:flutter/foundation.dart';

/// Bumped whenever the signed-in user blocks or unblocks an account, so open
/// lists (chat list, contacts, blocked list) can refresh themselves.
final ValueNotifier<int> blockedAccountsRevision = ValueNotifier<int>(0);

void notifyBlockedAccountsChanged() {
  blockedAccountsRevision.value++;
}
