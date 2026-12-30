// ignore_for_file: unused_element_parameter
import 'package:fluent_ui/fluent_ui.dart';
import 'package:flutter/material.dart' show Icons;
import 'package:image_picker/image_picker.dart';
import 'package:provider/provider.dart';

import '../../core/api_exception.dart';
import '../../l10n/ui_text.dart';
import '../../state/auth_store.dart';
import '../common.dart';
import '../widgets/account_avatar.dart';
import '../widgets/fluent/app_scaffold.dart';
import '../widgets/fluent/app_dialogs.dart';
import '../theme.dart';
import '../widgets/fluent/app_messenger.dart';
import 'package:flutter/services.dart';

class EditProfileScreen extends StatefulWidget {
  const EditProfileScreen({super.key});

  @override
  State<EditProfileScreen> createState() => _EditProfileScreenState();
}

class _EditProfileScreenState extends State<EditProfileScreen> {
  String? _nameError;
  String? _usernameError;
  late final TextEditingController _name;
  late final TextEditingController _username;
  bool _busy = false;
  bool _avatarBusy = false;
  int? _avatarMediaId;

  bool get _identityVerified {
    final user = context.read<AuthStore>().user;
    return user?['identity_verified'] == true ||
        user?['identity_status'] == 'verified';
  }

  Map<String, dynamic>? get _personalAccount {
    final accounts = context.read<AuthStore>().accounts;
    for (final account in accounts) {
      if (account['type_code'] == 'personal') return account;
    }
    return null;
  }

  @override
  void initState() {
    super.initState();
    final auth = context.read<AuthStore>();
    _name = TextEditingController(text: '${auth.user?['display_name'] ?? ''}');
    final personal = auth.accounts
        .where((account) => account['type_code'] == 'personal')
        .toList();
    _username = TextEditingController(
      text: personal.isEmpty ? '' : '${personal.first['handle'] ?? ''}',
    );
    if (personal.isNotEmpty) {
      final avatar = personal.first['avatar_media_id'];
      _avatarMediaId = avatar is int ? avatar : null;
    }
  }

  @override
  void dispose() {
    _name.dispose();
    _username.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final nameError = _name.text.trim().isEmpty
        ? UiText.t(context, 'Nama wajib diisi')
        : null;
    final usernameError = validUsername(_username.text)
        ? null
        : UiText.t(context, 'Username tidak valid');
    setState(() {
      _nameError = nameError;
      _usernameError = usernameError;
    });
    if (nameError != null || usernameError != null || _busy) return;
    setState(() => _busy = true);
    final auth = context.read<AuthStore>();
    final api = auth.api;
    final personal = _personalAccount;
    try {
      final name = _name.text.trim();
      if (!_identityVerified && name != '${auth.user?['display_name'] ?? ''}') {
        await api.patch('me', {'display_name': name});
      }
      final username = normalizeUsername(_username.text);
      if (personal != null && username != '${personal['handle'] ?? ''}') {
        await api.patch('accounts/${personal['account_id']}', {
          'handle': username,
        });
      }
      await auth.refresh();
      if (!mounted) return;
      showAppToast(context, UiText.t(context, 'Profil diperbarui.'));
      Navigator.of(context).pop(true);
    } on ApiException catch (error) {
      if (mounted) showErrorSnack(context, error);
    } catch (error) {
      if (mounted) showErrorSnack(context, error);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _pickAvatar() async {
    final personal = _personalAccount;
    if (personal == null || _avatarBusy) return;
    final source = await showAppSheet(
      context: context,
      builder: (context) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(Icons.photo_library_outlined),
              title: Text(UiText.t(context, 'Pilih dari galeri')),
              onPressed: () => Navigator.of(context).pop(ImageSource.gallery),
            ),
            ListTile(
              leading: const Icon(Icons.photo_camera_outlined),
              title: Text(UiText.t(context, 'Ambil foto')),
              onPressed: () => Navigator.of(context).pop(ImageSource.camera),
            ),
          ],
        ),
      ),
    );
    if (source == null || !mounted) return;
    final picked = await ImagePicker().pickImage(
      source: source,
      imageQuality: 85,
      maxWidth: 1200,
    );
    if (picked == null || !mounted) return;
    setState(() => _avatarBusy = true);
    final auth = context.read<AuthStore>();
    final uploadFailed = UiText.t(context, 'Upload foto gagal.');
    try {
      final media = await auth.api.uploadBytes(
        'media',
        bytes: await picked.readAsBytes(),
        filename: picked.name,
        purpose: 'avatar',
      );
      final mediaData = media['media'];
      if (mediaData is! Map || mediaData['media_id'] is! int) {
        throw Exception(uploadFailed);
      }
      final mediaId = mediaData['media_id'] as int;
      await auth.api.patch('accounts/${personal['account_id']}', {
        'avatar_media_id': mediaId,
      });
      await auth.refresh();
      if (!mounted) return;
      setState(() => _avatarMediaId = mediaId);
      showAppToast(context, UiText.t(context, 'Foto profil diperbarui.'));
    } catch (error) {
      if (mounted) showErrorSnack(context, error);
    } finally {
      if (mounted) setState(() => _avatarBusy = false);
    }
  }

  Future<void> _changePassword() async {
    await showAppSheet(
      context: context,
      isScrollControlled: true,
      builder: (_) => const _ChangePasswordSheet(),
    );
  }

  @override
  Widget build(BuildContext context) {
    final auth = context.watch<AuthStore>();
    return AppScaffold(
      appBar: AppBar(
        leading: IconButton(
          icon: const Icon(Icons.arrow_back),
          onPressed: () => Navigator.of(context).maybePop(),
        ),

        title: Text(UiText.t(context, 'Edit profil')),
        actions: [
          Button(
            onPressed: _busy ? null : _save,
            child: _busy
                ? const SizedBox(
                    width: 16,
                    height: 16,
                    child: ProgressRing(strokeWidth: 2),
                  )
                : Text(UiText.t(context, 'Simpan')),
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Center(
            child: GestureDetector(
              onTap: _avatarBusy ? null : _pickAvatar,
              child: Stack(
                alignment: Alignment.bottomRight,
                children: [
                  AccountAvatar(
                    account: {'avatar_media_id': _avatarMediaId},
                    radius: 46,
                    token: auth.api.accessToken,
                  ),
                  Container(
                    padding: const EdgeInsets.all(6),
                    decoration: BoxDecoration(
                      color: _schemeOf(context).primary,
                      shape: BoxShape.circle,
                      border: Border.all(color: Colors.white, width: 2),
                    ),
                    child: _avatarBusy
                        ? const SizedBox(
                            width: 14,
                            height: 14,
                            child: ProgressRing(strokeWidth: 2),
                          )
                        : const Icon(
                            Icons.photo_camera,
                            size: 16,
                            color: Colors.white,
                          ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 8),
          Center(
            child: Button(
              onPressed: _avatarBusy ? null : _pickAvatar,
              child: Text(UiText.t(context, 'Ganti foto profil')),
            ),
          ),
          const SizedBox(height: 10),
          _TField(
            controller: _name,
            enabled: !_identityVerified,
            textCapitalization: TextCapitalization.words,
            label: UiText.t(context, 'Nama tampilan'),
            prefixIcon: const Icon(Icons.person_outline),
            helperText: _identityVerified
                ? UiText.t(
                    context,
                    'Nama tidak dapat diubah karena identitas sudah terverifikasi.',
                  )
                : null,
            errorText: _nameError,
            onChanged: (_) {
              if (_nameError != null) setState(() => _nameError = null);
            },
          ),
          const SizedBox(height: 14),
          _TField(
            controller: _username,
            autocorrect: false,
            label: UiText.t(context, 'Username'),
            prefixText: '@',
            helperText: UiText.t(
              context,
              'Username dipakai orang lain untuk menambah kontak.',
            ),
            errorText: _usernameError,
            onChanged: (_) {
              if (_usernameError != null) {
                setState(() => _usernameError = null);
              }
            },
          ),
          const SizedBox(height: 14),
          _TField(
            controller: TextEditingController(
              text: '${auth.user?['email'] ?? ''}',
            ),
            enabled: false,
            label: UiText.t(context, 'Email'),
            prefixIcon: const Icon(Icons.mail_outline),
            helperText: UiText.t(
              context,
              'Email tidak dapat diubah dari aplikasi.',
            ),
          ),
          const SizedBox(height: 22),
          OutlinedButton(
            onPressed: _changePassword,
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(Icons.lock_reset),
                const SizedBox(width: 6),
                Text(UiText.t(context, 'Ganti password')),
              ],
            ),
          ),
          const SizedBox(height: 10),
          Text(
            UiText.t(
              context,
              'Nama tampilan juga diperbarui pada akun personal.',
            ),
            style: TextStyle(
              fontSize: 12,
              color: FluentTheme.of(context).resources.textFillColorSecondary,
            ),
          ),
        ],
      ),
    );
  }
}

class _ChangePasswordSheet extends StatefulWidget {
  const _ChangePasswordSheet();

  @override
  State<_ChangePasswordSheet> createState() => _ChangePasswordSheetState();
}

class _ChangePasswordSheetState extends State<_ChangePasswordSheet> {
  final _current = TextEditingController();
  final _next = TextEditingController();
  final _confirm = TextEditingController();
  bool _busy = false;
  String? _currentError;
  String? _nextError;
  String? _confirmError;

  @override
  void dispose() {
    _current.dispose();
    _next.dispose();
    _confirm.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final currentError = _current.text.isEmpty
        ? UiText.t(context, 'Wajib diisi')
        : null;
    final nextError = _next.text.length < 8
        ? UiText.t(context, 'Minimal 8 karakter')
        : null;
    final confirmError = _confirm.text == _next.text
        ? null
        : UiText.t(context, 'Konfirmasi tidak sama');
    setState(() {
      _currentError = currentError;
      _nextError = nextError;
      _confirmError = confirmError;
    });
    if (currentError != null ||
        nextError != null ||
        confirmError != null ||
        _busy)
      return;
    setState(() => _busy = true);
    try {
      await context.read<AuthStore>().api.patch('me', {
        'current_password': _current.text,
        'password': _next.text,
      });
      if (!mounted) return;
      showAppToast(context, UiText.t(context, 'Password berhasil diganti.'));
      Navigator.of(context).pop();
    } catch (error) {
      if (mounted) showErrorSnack(context, error);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final bottom = MediaQuery.of(context).viewInsets.bottom;
    return Padding(
      padding: EdgeInsets.fromLTRB(16, 0, 16, bottom + 20),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            UiText.t(context, 'Ganti password'),
            style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 14),
          _TField(
            controller: _current,
            obscureText: true,
            label: UiText.t(context, 'Password saat ini'),
            errorText: _currentError,
            onChanged: (_) {
              if (_currentError != null) {
                setState(() => _currentError = null);
              }
            },
          ),
          const SizedBox(height: 10),
          _TField(
            controller: _next,
            obscureText: true,
            label: UiText.t(context, 'Password baru'),
            helperText: UiText.t(context, 'Minimal 8 karakter'),
            errorText: _nextError,
            onChanged: (_) {
              if (_nextError != null) setState(() => _nextError = null);
            },
          ),
          const SizedBox(height: 10),
          _TField(
            controller: _confirm,
            obscureText: true,
            label: UiText.t(context, 'Ulangi password baru'),
            errorText: _confirmError,
            onChanged: (_) {
              if (_confirmError != null) {
                setState(() => _confirmError = null);
              }
            },
          ),
          const SizedBox(height: 16),
          FilledButton(
            onPressed: _busy ? null : _submit,
            child: _busy
                ? const SizedBox(
                    width: 18,
                    height: 18,
                    child: ProgressRing(strokeWidth: 2),
                  )
                : Text(UiText.t(context, 'Simpan password')),
          ),
        ],
      ),
    );
  }
}

class _LocalScheme {
  _LocalScheme(this.context);
  final BuildContext context;
  FluentThemeData get _t => FluentTheme.of(context);

  Color get primary => _t.accentColor.normal;
  Color get onPrimary => _t.accentColor.basedOnLuminance();
  Color get primaryContainer => _t.accentColor.normal.withValues(alpha: 0.16);
  Color get onPrimaryContainer => _t.resources.textFillColorPrimary;
  Color get secondaryContainer => _t.accentColor.normal.withValues(alpha: 0.10);
  Color get onSecondaryContainer => _t.resources.textFillColorPrimary;
  Color get tertiary => context.sekitar.accent;
  Color get onSurface => _t.resources.textFillColorPrimary;
  Color get onSurfaceVariant => _t.resources.textFillColorSecondary;
  Color get surface => _t.micaBackgroundColor;
  Color get surfaceContainer => _t.cardColor;
  Color get surfaceContainerLow =>
      _t.resources.cardBackgroundFillColorSecondary;
  Color get surfaceContainerHigh => _t.resources.cardBackgroundFillColorDefault;
  Color get surfaceContainerHighest => _t.resources.controlFillColorSecondary;
  Color get outline => _t.resources.controlStrokeColorDefault;
  Color get outlineVariant => _t.resources.dividerStrokeColorDefault;
  Color get error => context.sekitar.danger;
  Color get errorContainer => context.sekitar.dangerContainer;
  Color get onErrorContainer => context.sekitar.onDangerContainer;
  Color get shadow => _t.shadowColor;
}

_LocalScheme _schemeOf(BuildContext context) => _LocalScheme(context);

class _TField extends StatelessWidget {
  const _TField({
    super.key,
    this.controller,
    this.focusNode,
    this.label,
    this.placeholder,
    this.prefixText,
    this.prefixIcon,
    this.suffixIcon,
    this.helperText,
    this.errorText,
    this.maxLines = 1,
    this.minLines,
    this.maxLength,
    this.keyboardType,
    this.textCapitalization = TextCapitalization.none,
    this.inputFormatters,
    this.onChanged,
    this.onSubmitted,
    this.onTap,
    this.obscureText = false,
    this.readOnly = false,
    this.autofocus = false,
    this.enabled = true,
    this.autocorrect = true,
    this.style,
    this.textAlign = TextAlign.start,
    this.scrollPadding,
  });

  final TextEditingController? controller;
  final FocusNode? focusNode;
  final String? label;
  final String? placeholder;
  final String? prefixText;
  final Widget? prefixIcon;
  final Widget? suffixIcon;
  final String? helperText;
  final String? errorText;
  final int maxLines;
  final int? minLines;
  final int? maxLength;
  final TextInputType? keyboardType;
  final TextCapitalization textCapitalization;
  final List<TextInputFormatter>? inputFormatters;
  final ValueChanged<String>? onChanged;
  final ValueChanged<String>? onSubmitted;
  final VoidCallback? onTap;
  final bool obscureText;
  final bool readOnly;
  final bool autofocus;
  final bool enabled;
  final bool autocorrect;
  final TextStyle? style;
  final TextAlign textAlign;
  final EdgeInsetsGeometry? scrollPadding;

  @override
  Widget build(BuildContext context) {
    final resources = FluentTheme.of(context).resources;
    final field = TextBox(
      controller: controller,
      focusNode: focusNode,
      placeholder: placeholder,
      prefix: prefixText == null && prefixIcon == null
          ? null
          : Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (prefixIcon != null) prefixIcon!,
                if (prefixText != null)
                  Padding(
                    padding: const EdgeInsets.only(right: 4),
                    child: Text(prefixText!),
                  ),
              ],
            ),
      suffix: suffixIcon,
      maxLines: maxLines,
      minLines: minLines,
      maxLength: maxLength,
      keyboardType: keyboardType,
      textCapitalization: textCapitalization,
      inputFormatters: inputFormatters,
      onChanged: onChanged,
      onSubmitted: onSubmitted,
      onTap: onTap,
      obscureText: obscureText,
      readOnly: readOnly,
      autofocus: autofocus,
      enabled: enabled,
      autocorrect: autocorrect,
      style: style,
      textAlign: textAlign,
      scrollPadding: scrollPadding ?? const EdgeInsetsDirectional.all(20),
    );
    if (label == null && helperText == null && errorText == null) return field;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        if (label != null) ...[
          Text(label!, style: const TextStyle(fontSize: 12)),
          const SizedBox(height: 4),
        ],
        field,
        if (helperText != null) ...[
          const SizedBox(height: 4),
          Text(
            helperText!,
            style: TextStyle(
              fontSize: 11,
              color: resources.textFillColorSecondary,
            ),
          ),
        ],
        if (errorText != null) ...[
          const SizedBox(height: 4),
          Text(
            errorText!,
            style: TextStyle(
              fontSize: 11,
              color: FluentTheme.of(context).resources.systemFillColorCritical,
            ),
          ),
        ],
      ],
    );
  }
}
