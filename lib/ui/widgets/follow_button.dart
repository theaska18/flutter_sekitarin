import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../l10n/ui_text.dart';
import '../../state/auth_store.dart';
import '../common.dart';

/// Follow / following toggle bound to the active account. Calls [onChanged]
/// with the API response (`is_following`, `followers_count`, `following_count`)
/// so callers can refresh their own counters.
class FollowButton extends StatefulWidget {
  const FollowButton({
    super.key,
    required this.accountId,
    required this.initialFollowing,
    this.onChanged,
  });

  final int accountId;
  final bool initialFollowing;
  final ValueChanged<Map<String, dynamic>>? onChanged;

  @override
  State<FollowButton> createState() => _FollowButtonState();
}

class _FollowButtonState extends State<FollowButton> {
  late bool _following;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _following = widget.initialFollowing;
  }

  @override
  void didUpdateWidget(covariant FollowButton oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!_busy && oldWidget.initialFollowing != widget.initialFollowing) {
      _following = widget.initialFollowing;
    }
  }

  Future<void> _toggle() async {
    if (_busy) return;
    final api = context.read<AuthStore>().api;
    setState(() => _busy = true);
    try {
      final data = _following
          ? await api.delete('accounts/${widget.accountId}/follow')
          : await api.post('accounts/${widget.accountId}/follow');
      if (!mounted) return;
      final map = Map<String, dynamic>.from(data);
      setState(() => _following = map['is_following'] == true);
      widget.onChanged?.call(map);
      try {
        await context.read<AuthStore>().refresh();
      } catch (_) {
        // Follow succeeded; refreshing own counters is best effort.
      }
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(apiErrorMessage(context, error))),
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    const style = ButtonStyle(
      minimumSize: WidgetStatePropertyAll(Size(0, 44)),
      padding: WidgetStatePropertyAll(EdgeInsets.symmetric(horizontal: 10)),
    );
    final spinner = _busy
        ? const SizedBox(
            width: 16,
            height: 16,
            child: CircularProgressIndicator(strokeWidth: 2),
          )
        : null;
    if (_following) {
      return OutlinedButton.icon(
        onPressed: _busy ? null : _toggle,
        style: style,
        icon: spinner ?? const Icon(Icons.check, size: 18),
        label: Text(UiText.t(context, 'Diikuti')),
      );
    }
    return FilledButton.tonalIcon(
      onPressed: _busy ? null : _toggle,
      style: style,
      icon: spinner ?? const Icon(Icons.person_add_alt_1, size: 18),
      label: Text(UiText.t(context, 'Ikuti')),
    );
  }
}
