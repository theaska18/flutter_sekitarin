import 'package:fluent_ui/fluent_ui.dart';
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
    this.showUndo = true,
  });

  final int accountId;
  final bool initialFollowing;
  final ValueChanged<Map<String, dynamic>>? onChanged;
  final bool showUndo;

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

  void _showUndoToast(BuildContext context) {
    final message = UiText.t(context, 'Berhenti mengikuti.');
    final undoLabel = UiText.t(context, 'Urungkan');
    late final OverlayEntry entry;
    var removed = false;
    void remove() {
      if (removed) return;
      removed = true;
      if (entry.mounted) entry.remove();
    }

    entry = OverlayEntry(
      builder: (overlayContext) => Positioned(
        left: 16,
        right: 16,
        bottom: 24,
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 520),
            child: InfoBar(
              title: Text(message),
              onClose: remove,
              action: Button(
                onPressed: () {
                  remove();
                  if (mounted) _toggle();
                },
                child: Text(undoLabel),
              ),
            ),
          ),
        ),
      ),
    );
    Overlay.of(context, rootOverlay: true).insert(entry);
    Future<void>.delayed(const Duration(seconds: 4), remove);
  }

  Future<void> _toggle() async {
    if (_busy) return;
    final target = !_following;
    final auth = context.read<AuthStore>();
    final api = auth.api;
    setState(() => _busy = true);
    try {
      final data = target
          ? await api.post('accounts/${widget.accountId}/follow')
          : await api.delete('accounts/${widget.accountId}/follow');
      if (!mounted) return;
      final map = Map<String, dynamic>.from(data);
      setState(() => _following = map['is_following'] == true);
      widget.onChanged?.call(map);
      try {
        await auth.refresh();
      } catch (_) {
        // Follow succeeded; refreshing own counters is best effort.
      }
      if (!target && widget.showUndo && mounted) {
        _showUndoToast(context);
      }
    } catch (error) {
      if (mounted) {
        showErrorSnack(context, error);
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final spinner = _busy
        ? const SizedBox(
            width: 16,
            height: 16,
            child: ProgressRing(strokeWidth: 2),
          )
        : null;
    if (_following) {
      return SizedBox(
        height: 36,
        child: OutlinedButton(
          onPressed: _busy ? null : _toggle,
          style: ButtonStyle(
            padding: const WidgetStatePropertyAll(
              EdgeInsets.symmetric(horizontal: 12),
            ),
            shape: WidgetStatePropertyAll(
              RoundedRectangleBorder(borderRadius: BorderRadius.circular(7)),
            ),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              spinner ?? const Icon(FluentIcons.check_mark, size: 16),
              const SizedBox(width: 6),
              Flexible(
                child: Text(
                  UiText.t(context, 'Diikuti'),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: 12.5),
                ),
              ),
            ],
          ),
        ),
      );
    }
    return SizedBox(
      height: 36,
      child: FilledButton(
        onPressed: _busy ? null : _toggle,
        style: ButtonStyle(
          padding: const WidgetStatePropertyAll(
            EdgeInsets.symmetric(horizontal: 12),
          ),
          shape: WidgetStatePropertyAll(
            RoundedRectangleBorder(borderRadius: BorderRadius.circular(7)),
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            spinner ?? const Icon(FluentIcons.add_friend, size: 16),
            const SizedBox(width: 6),
            Flexible(
              child: Text(
                UiText.t(context, 'Ikuti'),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontSize: 12.5),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
