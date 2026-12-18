import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../l10n/ui_text.dart';
import '../../state/auth_store.dart';
import '../../state/social_events.dart';
import '../common.dart';
import './app_dialog.dart';

/// Asks for confirmation before blocking [name].
Future<bool> confirmBlockAccount(BuildContext context, String name) async {
  final confirmed = await showDialog<bool>(
    context: context,
    builder: (dialogContext) => AppAlertDialog(
      title: Text(UiText.t(dialogContext, 'Blokir akun ini?')),
      content: Text(
        '$name\n${UiText.t(dialogContext, 'Akun ini tidak akan bisa mengirim pesan atau menelepon Anda. Akun personal dan bisnis miliknya ikut diblokir.')}',
      ),
      actions: [
        TextButton(
          style: TextButton.styleFrom(
            minimumSize: const Size(0, 44),
            padding: const EdgeInsets.symmetric(horizontal: 16),
          ),
          onPressed: () => Navigator.of(dialogContext).pop(false),
          child: Text(MaterialLocalizations.of(dialogContext).cancelButtonLabel),
        ),
        FilledButton.icon(
          style: FilledButton.styleFrom(
            minimumSize: const Size(0, 44),
            padding: const EdgeInsets.symmetric(horizontal: 14),
            backgroundColor: Theme.of(dialogContext).colorScheme.error,
            foregroundColor: Theme.of(dialogContext).colorScheme.onError,
          ),
          onPressed: () => Navigator.of(dialogContext).pop(true),
          icon: const Icon(Icons.block, size: 18),
          label: Text(UiText.t(dialogContext, 'Blokir')),
        ),
      ],
    ),
  );
  return confirmed == true;
}

/// Blocks [accountId] after confirmation. Returns true when the block was
/// created so callers can drop the row/conversation from their list.
Future<bool> blockAccountWithConfirmation(
  BuildContext context,
  int accountId, {
  required String name,
}) async {
  if (!await confirmBlockAccount(context, name)) return false;
  if (!context.mounted) return false;
  try {
    await context.read<AuthStore>().api.post('blocks', {
      'account_id': accountId,
    });
    if (!context.mounted) return false;
    notifyBlockedAccountsChanged();
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(UiText.t(context, 'Akun diblokir'))),
    );
    return true;
  } catch (error) {
    if (context.mounted) showErrorSnack(context, error);
    return false;
  }
}
