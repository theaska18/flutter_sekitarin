import 'dart:async';
import 'dart:convert';

import 'package:fluent_ui/fluent_ui.dart';
import 'package:image_picker/image_picker.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../l10n/business_types.dart';
import '../../l10n/generated/app_localizations.dart';
import '../../l10n/ui_text.dart';
import '../../state/auth_store.dart';
import '../common.dart';
import '../widgets/local_image.dart';
import '../widgets/account_type_avatar.dart';
import '../widgets/app_dialog.dart';
import '../widgets/reel_filter.dart';
import '../widgets/fluent/app_dialogs.dart';
import '../widgets/fluent/app_scaffold.dart';

class CreatePostScreen extends StatefulWidget {
  const CreatePostScreen({super.key});

  @override
  State<CreatePostScreen> createState() => _CreatePostScreenState();
}

class _CreatePostScreenState extends State<CreatePostScreen> {
  static const _draftKey = 'sekitar_post_draft';

  final _caption = TextEditingController();
  final _promo = TextEditingController();
  final List<XFile> _images = [];
  XFile? _video;
  String _filter = 'none';
  bool _busy = false;
  bool _isPromo = false;
  int? _accountId;
  String _visibility = 'nearby';
  bool _dirty = false;
  bool _hasDraft = false;
  Timer? _draftTimer;

  @override
  void initState() {
    super.initState();
    _caption.addListener(_onChanged);
    _promo.addListener(_onChanged);
    _loadDraft();
  }

  @override
  void dispose() {
    _draftTimer?.cancel();
    _caption.removeListener(_onChanged);
    _promo.removeListener(_onChanged);
    _caption.dispose();
    _promo.dispose();
    super.dispose();
  }

  void _onChanged() {
    if (!mounted) return;
    setState(() {
      _dirty = true;
    });
    _scheduleDraft();
  }

  void _markDirty() {
    if (!_dirty) setState(() => _dirty = true);
  }

  void _scheduleDraft() {
    _draftTimer?.cancel();
    _draftTimer = Timer(const Duration(milliseconds: 500), _persistDraft);
  }

  Future<void> _persistDraft() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(
      _draftKey,
      jsonEncode({
        'caption': _caption.text,
        'promo': _promo.text,
        'visibility': _visibility,
        'account_id': _accountId,
        'is_promo': _isPromo,
      }),
    );
    if (mounted && !_hasDraft) {
      setState(() => _hasDraft = true);
    }
  }

  Future<void> _clearDraft() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_draftKey);
    if (mounted && _hasDraft) {
      setState(() => _hasDraft = false);
    }
  }

  Future<void> _loadDraft() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_draftKey);
    if (raw == null || raw.isEmpty) return;
    try {
      final data = jsonDecode(raw);
      if (data is! Map) return;
      if (!mounted) return;
      setState(() {
        _caption.text = '${data['caption'] ?? ''}';
        _promo.text = '${data['promo'] ?? ''}';
        _visibility = '${data['visibility'] ?? 'nearby'}';
        _accountId = data['account_id'] is int
            ? data['account_id'] as int
            : int.tryParse('${data['account_id'] ?? ''}');
        _isPromo = data['is_promo'] == true;
        _hasDraft = true;
        _dirty = false;
      });
    } catch (_) {
      // Ignore a corrupted draft.
    }
  }

  Map<String, dynamic>? _selectedAccount(AuthStore auth) {
    final id = _accountId ?? auth.activeAccountId;
    for (final account in auth.accounts) {
      if (account['account_id'] == id) return account;
    }
    return auth.activeAccount;
  }

  bool _isBusinessAccount(Map<String, dynamic>? account) {
    final type = account?['type_code'];
    return type != null && '$type' != 'personal';
  }

  String _typeLabel(BuildContext context, Map<String, dynamic>? account) {
    final type = '${account?['type_code'] ?? 'personal'}';
    if (type == 'personal') return UiText.t(context, 'Personal');
    return businessTypeName(context, type, type);
  }

  bool get _canShare =>
      _caption.text.trim().isNotEmpty || _images.isNotEmpty || _video != null;

  Future<void> _pickGallery() async {
    if (_imageCount >= 5) return;
    final picked = await ImagePicker().pickMultiImage(
      imageQuality: 85,
      maxWidth: 1600,
    );
    if (picked.isEmpty || !mounted) return;
    setState(() {
      _images.addAll(picked.take(5 - _imageCount));
      _dirty = true;
    });
    _scheduleDraft();
  }

  Future<void> _pickVideo() async {
    if (_imageCount >= 5) return;
    final picked = await ImagePicker().pickVideo(
      source: ImageSource.gallery,
      maxDuration: const Duration(seconds: 60),
    );
    if (picked == null || !mounted) return;
    setState(() {
      _video = picked;
      _dirty = true;
    });
    _scheduleDraft();
  }

  int get _imageCount => _images.length + (_video != null ? 1 : 0);

  Future<void> _pickCamera() async {
    if (_images.length >= 5) return;
    final picked = await ImagePicker().pickImage(
      source: ImageSource.camera,
      imageQuality: 85,
      maxWidth: 1600,
    );
    if (picked == null || !mounted) return;
    setState(() {
      _images.add(picked);
      _dirty = true;
    });
    _scheduleDraft();
  }

  Future<void> _pickAccount(AuthStore auth) async {
    if (auth.accounts.isEmpty) return;
    final id = await showAppSheet<int>(
      context: context,
      builder: (sheetContext) => ListView(
        shrinkWrap: true,
        padding: const EdgeInsets.symmetric(vertical: 6),
        children: [
          for (final account in auth.accounts)
            ListTile(
              contentPadding: const EdgeInsetsDirectional.only(
                start: 14,
                end: 12,
              ),
              leading: AccountTypeAvatar(
                account: account,
                radius: 18,
                token: auth.api.accessToken,
              ),
              title: Text(
                accountName(account),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontWeight: FontWeight.w600),
              ),
              subtitle: Text(
                '@${account['handle'] ?? ''} · '
                '${_typeLabel(sheetContext, account)}',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontSize: 11.5),
              ),
              trailing:
                  (account['account_id'] ==
                      (_accountId ?? auth.activeAccountId))
                  ? Icon(
                      FluentIcons.check_mark,
                      color: _tone(sheetContext).primary,
                    )
                  : null,
              onPressed: () =>
                  Navigator.of(sheetContext).pop(account['account_id'] as int),
            ),
        ],
      ),
    );
    if (id == null || !mounted) return;
    Map<String, dynamic>? selected;
    for (final item in auth.accounts) {
      if (item['account_id'] == id) selected = item;
    }
    setState(() {
      _accountId = id;
      if (!_isBusinessAccount(selected)) _isPromo = false;
      _dirty = true;
    });
    _scheduleDraft();
  }

  Future<bool> _confirmDiscard() async {
    final l10n = AppLocalizations.of(context);
    final discard = await showAppDialog<bool>(
      context: context,
      builder: (dialogContext) => AppAlertDialog(
        title: Text(l10n.postDiscardTitle),
        content: Text(l10n.postDiscardBody),
        actions: [
          Button(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: Text(l10n.cancel),
          ),
          AppDangerButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: Text(l10n.catalogDiscardConfirm),
          ),
        ],
      ),
    );
    return discard == true;
  }

  Future<void> _handleBack() async {
    if (!_dirty) {
      Navigator.of(context).pop();
      return;
    }
    if (await _confirmDiscard() && mounted) {
      await _clearDraft();
      if (!mounted) return;
      setState(() => _dirty = false);
      Navigator.of(context).pop();
    }
  }

  Future<void> _submit() async {
    if (!_canShare) return;
    final account = _selectedAccount(context.read<AuthStore>());
    final business = _isBusinessAccount(account);
    setState(() => _busy = true);
    final api = context.read<AuthStore>().api;
    try {
      final mediaIds = <int>[];
      if (_video != null) {
        final media = await api.uploadBytes(
          'media',
          bytes: await _video!.readAsBytes(),
          filename: _video!.name,
          purpose: 'post',
        );
        final payload = media['media'];
        if (payload is Map && payload['media_id'] != null) {
          mediaIds.add(payload['media_id'] as int);
        }
      }
      for (final image in _images) {
        final media = await api.uploadBytes(
          'media',
          bytes: await image.readAsBytes(),
          filename: image.name,
          purpose: 'post',
        );
        final payload = media['media'];
        if (payload is Map && payload['media_id'] != null) {
          mediaIds.add(payload['media_id'] as int);
        }
      }
      await api.post('posts', {
        'caption': _caption.text.trim(),
        'media_ids': mediaIds,
        'visibility': _visibility,
        'is_promo': business && _isPromo,
        'promo_text': business && _isPromo ? _promo.text.trim() : '',
        if (_video != null) 'filter': _filter,
      }, account?['account_id']?.toString());
      await _clearDraft();
      _dirty = false;
      if (mounted) Navigator.of(context).pop(true);
    } catch (error) {
      if (mounted) showErrorSnack(context, error);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  String _audienceHint(AppLocalizations l10n) {
    return switch (_visibility) {
      'public' => l10n.postAudiencePublicHint,
      'contacts' => l10n.postAudienceContactsHint,
      _ => l10n.postAudienceNearbyHint,
    };
  }

  String _audienceLabel(AppLocalizations l10n) {
    return switch (_visibility) {
      'public' => l10n.postAudiencePublic,
      'contacts' => l10n.postAudienceContacts,
      _ => l10n.postAudienceNearby,
    };
  }

  Widget _accountCard(
    AppLocalizations l10n,
    AuthStore auth,
    Map<String, dynamic>? account,
  ) {
    final scheme = _tone(context);
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: _busy ? null : () => _pickAccount(auth),
      child: Container(
        padding: const EdgeInsets.fromLTRB(10, 8, 8, 8),
        decoration: BoxDecoration(
          color: scheme.surfaceContainerLow,
          borderRadius: BorderRadius.circular(8),
          border: Border.all(
            color: scheme.outlineVariant.withValues(alpha: 0.45),
          ),
        ),
        child: Row(
          children: [
            AccountTypeAvatar(
              account: account,
              radius: 18,
              token: auth.api.accessToken,
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    UiText.t(context, 'Posting sebagai {0}', [
                      accountName(account),
                    ]),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 11.5,
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
                  Text(
                    '${_typeLabel(context, account)} · @${account?['handle'] ?? ''}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ],
              ),
            ),
            const Icon(FluentIcons.chevron_down, size: 18),
          ],
        ),
      ),
    );
  }

  Widget _editor(
    AppLocalizations l10n,
    AuthStore auth,
    Map<String, dynamic>? account,
    bool business,
    _Tone scheme,
  ) {
    final cardDecoration = BoxDecoration(
      color: scheme.surfaceContainerLow,
      borderRadius: BorderRadius.circular(8),
      border: Border.all(
        color: scheme.outlineVariant.withValues(alpha: 0.45),
      ),
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _accountCard(l10n, auth, account),
        const SizedBox(height: 8),
        Container(
          padding: const EdgeInsets.fromLTRB(12, 10, 12, 12),
          decoration: cardDecoration,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              TextBox(
                controller: _caption,
                minLines: 3,
                maxLines: 8,
                maxLength: 2200,
                style: const TextStyle(fontSize: 14),
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 10,
                ),
                placeholder: UiText.t(context, 'Apa yang terjadi di sekitar?'),
              ),
              if (_hasDraft)
                Padding(
                  padding: const EdgeInsets.only(top: 2),
                  child: Text(
                    UiText.t(context, 'Draf tersimpan otomatis'),
                    style: TextStyle(
                      fontSize: 11,
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
                ),
              if (business) ...[
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 2),
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(
                          UiText.t(context, 'Promo'),
                          style: const TextStyle(
                            fontSize: 12.5,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                      ToggleSwitch(
                        checked: _isPromo,
                        onChanged: _busy
                            ? null
                            : (value) {
                                setState(() => _isPromo = value);
                                _markDirty();
                                _scheduleDraft();
                              },
                      ),
                    ],
                  ),
                ),
                if (_isPromo) ...[
                  const SizedBox(height: 4),
                  Text(
                    UiText.t(context, 'Teks promo (opsional)'),
                    style: const TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: 4),
                  TextBox(
                    controller: _promo,
                    maxLength: 80,
                    style: const TextStyle(fontSize: 14),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 10,
                    ),
                  ),
                ],
              ],
              const SizedBox(height: 6),
              Text(
                l10n.postAudience,
                style: TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w700,
                  color: scheme.onSurfaceVariant,
                ),
              ),
              const SizedBox(height: 5),
              Wrap(
                spacing: 6,
                runSpacing: 4,
                children: [
                  for (final entry in <({String value, IconData icon, String label})>[
                    (
                      value: 'public',
                      icon: FluentIcons.globe,
                      label: l10n.postAudiencePublic,
                    ),
                    (
                      value: 'nearby',
                      icon: FluentIcons.location,
                      label: l10n.postAudienceNearby,
                    ),
                    (
                      value: 'contacts',
                      icon: FluentIcons.people,
                      label: l10n.postAudienceContacts,
                    ),
                  ])
                    ToggleButton(
                      checked: _visibility == entry.value,
                      onChanged: (_) {
                        setState(() => _visibility = entry.value);
                        _markDirty();
                        _scheduleDraft();
                      },
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(entry.icon, size: 15),
                          const SizedBox(width: 4),
                          Text(
                            entry.label,
                            style: const TextStyle(
                              fontSize: 11.5,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ],
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 4),
              Text(
                _audienceHint(l10n),
                style: TextStyle(
                  fontSize: 11.5,
                  color: scheme.onSurfaceVariant,
                ),
              ),
              if (_images.isNotEmpty) ...[
                const SizedBox(height: 8),
                SizedBox(
                  height: 112,
                  child: ReorderableList(
                    scrollDirection: Axis.horizontal,
                    itemCount: _images.length,
                    onReorderItem: (oldIndex, newIndex) {
                      setState(() {
                        final image = _images.removeAt(oldIndex);
                        _images.insert(newIndex, image);
                        _dirty = true;
                      });
                    },
                    itemBuilder: (context, index) {
                      final image = _images[index];
                      return ReorderableDelayedDragStartListener(
                        key: ValueKey(image.path),
                        index: index,
                        child: Padding(
                          padding: const EdgeInsets.only(right: 8, top: 6),
                          child: Stack(
                            clipBehavior: Clip.none,
                            children: [
                              ClipRRect(
                                borderRadius: BorderRadius.circular(4),
                                child: LocalImage(
                                  image.path,
                                  width: 96,
                                  height: 104,
                                  fit: BoxFit.cover,
                                  frameBuilder: (context, child, frame, sync) {
                                    if (sync || frame != null) return child;
                                    return SizedBox(
                                      width: 96,
                                      height: 104,
                                      child: ColoredBox(
                                        color:
                                            Colors.black.withValues(alpha: 0.12),
                                        child: const Center(
                                          child: SizedBox(
                                            width: 20,
                                            height: 20,
                                            child: ProgressRing(strokeWidth: 2),
                                          ),
                                        ),
                                      ),
                                    );
                                  },
                                ),
                              ),
                              Positioned(
                                left: 4,
                                top: 4,
                                child: Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 6,
                                    vertical: 2,
                                  ),
                                  decoration: BoxDecoration(
                                    color: Colors.black.withValues(alpha: 0.54),
                                    borderRadius: BorderRadius.circular(10),
                                  ),
                                  child: Text(
                                    index == 0 ? l10n.postCover : '${index + 1}',
                                    style: const TextStyle(
                                      color: Colors.white,
                                      fontSize: 11.5,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                ),
                              ),
                              Positioned(
                                right: -8,
                                top: -8,
                                child: Semantics(
                                  button: true,
                                  label: UiText.t(context, 'Hapus foto'),
                                  child: Tooltip(
                                    message: UiText.t(context, 'Hapus foto'),
                                    child: GestureDetector(
                                      behavior: HitTestBehavior.opaque,
                                      onTap: _busy
                                          ? null
                                          : () => setState(() {
                                                _images.removeAt(index);
                                                _dirty = true;
                                              }),
                                      child: SizedBox(
                                        width: 44,
                                        height: 44,
                                        child: Center(
                                          child: Container(
                                            width: 28,
                                            height: 28,
                                            decoration: BoxDecoration(
                                              color: scheme.surface.withValues(
                                                alpha: 0.88,
                                              ),
                                              shape: BoxShape.circle,
                                            ),
                                            child: Icon(
                                              FluentIcons.cancel,
                                              size: 18,
                                              color: scheme.error,
                                            ),
                                          ),
                                        ),
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      );
                    },
                  ),
                ),
              ],
              const SizedBox(height: 8),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: [
                  SizedBox(
                    height: 34,
                    child: OutlinedButton(
                      onPressed: _busy ? null : _pickGallery,
                      style: const ButtonStyle(
                        padding: WidgetStatePropertyAll(
                          EdgeInsets.symmetric(horizontal: 8),
                        ),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Icon(FluentIcons.picture_library, size: 16),
                          const SizedBox(width: 5),
                          Text(
                            UiText.t(
                              context,
                              _images.isEmpty ? 'Pilih foto' : 'Tambah foto',
                            ),
                            style: const TextStyle(fontSize: 11.5),
                          ),
                        ],
                      ),
                    ),
                  ),
                  SizedBox(
                    height: 34,
                    child: OutlinedButton(
                      onPressed: _busy ? null : _pickCamera,
                      style: const ButtonStyle(
                        padding: WidgetStatePropertyAll(
                          EdgeInsets.symmetric(horizontal: 8),
                        ),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Icon(FluentIcons.camera, size: 16),
                          const SizedBox(width: 5),
                          Text(
                            UiText.t(context, 'Kamera'),
                            style: const TextStyle(fontSize: 11.5),
                          ),
                        ],
                      ),
                    ),
                  ),
                  SizedBox(
                    height: 34,
                    child: OutlinedButton(
                      onPressed: _busy ? null : _pickVideo,
                      style: const ButtonStyle(
                        padding: WidgetStatePropertyAll(
                          EdgeInsets.symmetric(horizontal: 8),
                        ),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Icon(FluentIcons.video, size: 16),
                          const SizedBox(width: 5),
                          Text(
                            UiText.t(context, 'Video'),
                            style: const TextStyle(fontSize: 11.5),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              Text(
                UiText.t(
                  context,
                  'Maksimal 5 foto. Tahan & geser thumbnail untuk mengatur urutan. '
                  'Foto pertama menjadi sampul.',
                ),
                style: TextStyle(
                  fontSize: 11.5,
                  height: 1.3,
                  color: scheme.onSurfaceVariant,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _preview(
    AppLocalizations l10n,
    Map<String, dynamic>? account,
    bool business,
    _Tone scheme,
  ) {
    final caption = _caption.text.trim();
    final promo = _promo.text.trim();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          l10n.postPreview,
          style: TextStyle(
            fontSize: 12,
            fontWeight: FontWeight.w700,
            color: scheme.onSurfaceVariant,
          ),
        ),
        const SizedBox(height: 6),
        Container(
          decoration: BoxDecoration(
            color: scheme.surfaceContainerLow,
            borderRadius: BorderRadius.circular(8),
            border: Border.all(
              color: scheme.outlineVariant.withValues(alpha: 0.45),
            ),
          ),
          padding: const EdgeInsets.fromLTRB(12, 10, 12, 12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  AccountTypeAvatar(
                    account: account,
                    radius: 16,
                    token: context.read<AuthStore>().api.accessToken,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          accountName(account),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 12.5,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        Text(
                          '${_audienceLabel(l10n)} · ${l10n.postNow}',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 11.5,
                            color: scheme.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ),
                  ),
                  if (business && _isPromo)
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 6,
                        vertical: 2,
                      ),
                      decoration: BoxDecoration(
                        color: scheme.primary.withValues(alpha: 0.14),
                        borderRadius: BorderRadius.circular(4),
                      ),
                      child: Text(
                        UiText.t(context, 'Promo'),
                        style: TextStyle(
                          fontSize: 11.5,
                          fontWeight: FontWeight.w800,
                          color: scheme.primary,
                        ),
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 8),
              Text(
                caption.isEmpty ? UiText.t(context, 'Belum ada teks') : caption,
                maxLines: 6,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 12.5,
                  height: 1.35,
                  color: caption.isEmpty
                      ? scheme.onSurfaceVariant
                      : scheme.onSurface,
                ),
              ),
              if (business && _isPromo && promo.isNotEmpty) ...[
                const SizedBox(height: 6),
                Text(
                  promo,
                  style: TextStyle(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w700,
                    color: scheme.primary,
                  ),
                ),
              ],
              if (_video != null) ...[
                const SizedBox(height: 8),
                Container(
                  height: 110,
                  decoration: BoxDecoration(
                    color: Colors.black.withValues(alpha: 0.87),
                    borderRadius: BorderRadius.circular(4),
                  ),
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      const Center(
                        child: Icon(
                          FluentIcons.video,
                          color: Colors.white,
                          size: 40,
                        ),
                      ),
                      Positioned(
                        left: 8,
                        right: 8,
                        bottom: 6,
                        child: Text(
                          _video!.name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 11.5,
                          ),
                        ),
                      ),
                      Positioned(
                        top: 4,
                        right: 4,
                        child: IconButton(
                          icon: const Icon(
                            FluentIcons.cancel,
                            color: Colors.white,
                            size: 19,
                          ),
                          onPressed: _busy
                              ? null
                              : () => setState(() {
                                  _video = null;
                                  _dirty = true;
                                }),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
              if (_video != null) ...[
                const SizedBox(height: 8),
                Text(
                  UiText.t(context, 'Filter video'),
                  style: TextStyle(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w700,
                    color: scheme.onSurfaceVariant,
                  ),
                ),
                const SizedBox(height: 4),
                Wrap(
                  spacing: 6,
                  runSpacing: 4,
                  children: [
                    for (final option in reelFilters)
                      ToggleButton(
                        checked: _filter == option.id,
                        onChanged: (_) => setState(() {
                          _filter = option.id;
                          _dirty = true;
                        }),
                        child: Text(
                          UiText.t(context, option.labelKey),
                          style: const TextStyle(fontSize: 11.5),
                        ),
                      ),
                  ],
                ),
              ],
              if (_images.isNotEmpty) ...[
                const SizedBox(height: 8),
                if (_images.length == 1)
                  ClipRRect(
                    borderRadius: BorderRadius.circular(4),
                    child: AspectRatio(
                      aspectRatio: 16 / 9,
                      child: LocalImage(_images.first.path, fit: BoxFit.cover),
                    ),
                  )
                else
                  Wrap(
                    spacing: 4,
                    runSpacing: 4,
                    children: [
                      for (final image in _images.take(4))
                        ClipRRect(
                          borderRadius: BorderRadius.circular(4),
                          child: LocalImage(
                            image.path,
                            width: 78,
                            height: 78,
                            fit: BoxFit.cover,
                          ),
                        ),
                      if (_images.length > 4)
                        Container(
                          width: 78,
                          height: 78,
                          alignment: Alignment.center,
                          decoration: BoxDecoration(
                            color: Colors.black.withValues(alpha: 0.54),
                            borderRadius: BorderRadius.circular(4),
                          ),
                          child: Text(
                            '+${_images.length - 4}',
                            style: const TextStyle(
                              color: Colors.white,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                    ],
                  ),
              ],
            ],
          ),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final scheme = _tone(context);
    final auth = context.watch<AuthStore>();
    final account = _selectedAccount(auth);
    final business = _isBusinessAccount(account);
    final media = MediaQuery.sizeOf(context);
    final isWide = media.width >= 900 ||
        (media.width >= 640 && media.width > media.height);
    return PopScope(
      canPop: !_dirty,
      onPopInvokedWithResult: (didPop, result) async {
        if (didPop) return;
        await _handleBack();
      },
      child: AppScaffold(
        resizeToAvoidBottomInset: false,
        appBar: AppBar(
          leading: Tooltip(
            message: FluentLocalizations.of(context).backButtonTooltip,
            child: IconButton(
              iconButtonMode: IconButtonMode.small,
              icon: const Icon(FluentIcons.back, size: 18),
              onPressed: _busy ? null : _handleBack,
            ),
          ),
          title: Text(
            UiText.t(context, 'Buat Post'),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
          actions: [
            if (isWide)
              Padding(
                padding: const EdgeInsetsDirectional.only(end: 8),
                child: FilledButton(
                  onPressed: _busy || !_canShare ? null : _submit,
                  child: _busy
                      ? const SizedBox(
                          width: 18,
                          height: 18,
                          child: ProgressRing(strokeWidth: 2),
                        )
                      : Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const Icon(FluentIcons.send, size: 15),
                            const SizedBox(width: 6),
                            Text(
                              UiText.t(context, 'Bagikan'),
                              style: const TextStyle(
                                fontSize: 12.5,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ],
                        ),
                ),
              ),
          ],
        ),
        bottomNavigationBar: isWide
            ? null
            : Padding(
                padding: EdgeInsets.only(
                  bottom: MediaQuery.viewInsetsOf(context).bottom,
                ),
                child: Container(
                  decoration: BoxDecoration(
                    color: scheme.surface,
                    border: Border(
                      top: BorderSide(
                        color: scheme.outlineVariant.withValues(alpha: 0.4),
                      ),
                    ),
                  ),
                  padding: const EdgeInsets.fromLTRB(12, 8, 12, 8),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      if (!_canShare)
                        Padding(
                          padding: const EdgeInsets.only(bottom: 5),
                          child: Text(
                            UiText.t(
                              context,
                              'Tulis teks atau pilih foto untuk membagikan',
                            ),
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              fontSize: 11.5,
                              color: scheme.onSurfaceVariant,
                            ),
                          ),
                        ),
                      SizedBox(
                        width: double.infinity,
                        height: 42,
                        child: FilledButton(
                          onPressed: _busy || !_canShare ? null : _submit,
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              _busy
                                  ? const SizedBox(
                                      width: 18,
                                      height: 18,
                                      child: ProgressRing(strokeWidth: 2),
                                    )
                                  : const Icon(FluentIcons.send, size: 17),
                              const SizedBox(width: 6),
                              Text(
                                UiText.t(context, 'Bagikan'),
                                style: const TextStyle(
                                  fontSize: 13,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
        body: LayoutBuilder(
          builder: (context, constraints) {
            final twoPane = constraints.maxWidth >= 900 ||
                (constraints.maxWidth >= 640 &&
                    constraints.maxWidth > constraints.maxHeight);
            final editor = _editor(l10n, auth, account, business, scheme);
            final preview = _preview(l10n, account, business, scheme);
            final content = twoPane
                ? Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(flex: 5, child: editor),
                      const SizedBox(width: 12),
                      Expanded(flex: 4, child: preview),
                    ],
                  )
                : Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [editor, const SizedBox(height: 12), preview],
                  );
            return SingleChildScrollView(
              padding: EdgeInsets.fromLTRB(
                twoPane ? 12 : 14,
                8,
                twoPane ? 12 : 14,
                18 + MediaQuery.viewPaddingOf(context).bottom,
              ),
              child: Center(
                child: ConstrainedBox(
                  constraints: BoxConstraints(
                    maxWidth: twoPane ? 1060 : 720,
                  ),
                  child: content,
                ),
              ),
            );
          },
        ),
      ),
    );
  }
}

class _Tone {
  const _Tone(this.context);
  final BuildContext context;

  FluentThemeData get _t => FluentTheme.of(context);
  Color get surface => Color.alphaBlend(
        _t.cardColor,
        _t.resources.solidBackgroundFillColorBase,
      );
  Color get surfaceContainerLow => surface;
  Color get onSurface => _t.resources.textFillColorPrimary;
  Color get onSurfaceVariant => _t.resources.textFillColorSecondary;
  Color get primary => _t.accentColor.defaultBrushFor(_t.brightness);
  Color get outlineVariant => _t.resources.dividerStrokeColorDefault;
  Color get error => _t.resources.systemFillColorCritical;
}

_Tone _tone(BuildContext context) => _Tone(context);
