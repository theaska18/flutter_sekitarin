// ignore_for_file: unused_element_parameter
import 'package:fluent_ui/fluent_ui.dart';
import 'package:image_picker/image_picker.dart';
import 'package:provider/provider.dart';

import '../../core/api_exception.dart';
import '../../l10n/ui_text.dart';
import '../../state/auth_store.dart';
import '../auth/change_password_screen.dart';
import '../common.dart';
import '../widgets/account_avatar.dart';
import '../widgets/fluent/app_scaffold.dart';
import '../widgets/fluent/app_dialogs.dart';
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
    final source = await showAppSheet<ImageSource>(
      context: context,
      isScrollControlled: true,
      maxWidth: 480,
      builder: (sheetContext) {
        final theme = FluentTheme.of(sheetContext);
        final accent = theme.accentColor.normal;
        final muted = theme.resources.textFillColorSecondary;
        final cardColor = Color.alphaBlend(
          theme.cardColor,
          theme.resources.solidBackgroundFillColorBase,
        );
        final borderColor = theme.resources.dividerStrokeColorDefault;

        Widget option(ImageSource value, IconData icon, String label) {
          return SizedBox(
            height: 46,
            child: Button(
              onPressed: () => Navigator.of(sheetContext).pop(value),
              style: ButtonStyle(
                padding: const WidgetStatePropertyAll(EdgeInsets.zero),
                backgroundColor: WidgetStatePropertyAll(cardColor),
                shape: WidgetStatePropertyAll(
                  RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(8),
                    side: BorderSide(color: borderColor),
                  ),
                ),
              ),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 10),
                child: SizedBox(
                  width: double.infinity,
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.start,
                    children: [
                      Container(
                        width: 28,
                        height: 28,
                        decoration: BoxDecoration(
                          color: accent.withValues(alpha: 0.12),
                          borderRadius: BorderRadius.circular(6),
                        ),
                        child: Icon(icon, size: 16, color: accent),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          label,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          textAlign: TextAlign.start,
                          style: const TextStyle(
                            fontSize: 12.5,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                      const SizedBox(width: 4),
                      Icon(FluentIcons.chevron_right, size: 14, color: muted),
                    ],
                  ),
                ),
              ),
            ),
          );
        }

        final gallery = option(
          ImageSource.gallery,
          FluentIcons.picture_library,
          UiText.t(sheetContext, 'Pilih dari galeri'),
        );
        final camera = option(
          ImageSource.camera,
          FluentIcons.camera,
          UiText.t(sheetContext, 'Ambil foto'),
        );

        return SafeArea(
          top: false,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Padding(
                  padding: const EdgeInsets.only(top: 6, bottom: 4),
                  child: Container(
                    width: 36,
                    height: 4,
                    decoration: BoxDecoration(
                      color: borderColor,
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(2, 0, 2, 8),
                  child: Row(
                    children: [
                      Icon(FluentIcons.photo2, size: 17, color: accent),
                      const SizedBox(width: 7),
                      Expanded(
                        child: Text(
                          UiText.t(sheetContext, 'Ganti foto profil'),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                LayoutBuilder(
                  builder: (context, constraints) {
                    if (constraints.maxWidth >= 400) {
                      return Row(
                        children: [
                          Expanded(child: gallery),
                          const SizedBox(width: 8),
                          Expanded(child: camera),
                        ],
                      );
                    }
                    return Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [gallery, const SizedBox(height: 6), camera],
                    );
                  },
                ),
              ],
            ),
          ),
        );
      },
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
    await Navigator.of(context).push(
      FluentPageRoute<void>(
        builder: (_) => const ChangePasswordScreen(),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final auth = context.watch<AuthStore>();
    final theme = FluentTheme.of(context);
    final accent = theme.accentColor.normal;
    final muted = theme.resources.textFillColorSecondary;
    final cardColor = Color.alphaBlend(
      theme.cardColor,
      theme.resources.solidBackgroundFillColorBase,
    );
    final borderColor = theme.resources.dividerStrokeColorDefault;
    final bottomPad = 16 + MediaQuery.viewPaddingOf(context).bottom;
    final email = '${auth.user?['email'] ?? ''}';

    Widget card(Widget child, {EdgeInsetsGeometry? padding}) => Container(
          padding: padding ?? const EdgeInsets.fromLTRB(12, 10, 12, 12),
          decoration: BoxDecoration(
            color: cardColor,
            borderRadius: BorderRadius.circular(8),
            border: Border.all(color: borderColor),
          ),
          child: child,
        );

    final headerCard = card(
      Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Semantics(
                button: true,
                label: UiText.t(context, 'Ganti foto profil'),
                child: Tooltip(
                  message: UiText.t(context, 'Ganti foto profil'),
                  child: GestureDetector(
                    onTap: _avatarBusy ? null : _pickAvatar,
                    child: Stack(
                      alignment: Alignment.bottomRight,
                      children: [
                        AccountAvatar(
                          account: {'avatar_media_id': _avatarMediaId},
                          radius: 24,
                          token: auth.api.accessToken,
                        ),
                        Container(
                          padding: const EdgeInsets.all(3),
                          decoration: BoxDecoration(
                            color: accent,
                            shape: BoxShape.circle,
                            border: Border.all(color: cardColor, width: 2),
                          ),
                          child: _avatarBusy
                              ? SizedBox(
                                  width: 9,
                                  height: 9,
                                  child: ProgressRing(
                                    strokeWidth: 2,
                                    activeColor:
                                        accent.basedOnLuminance(),
                                  ),
                                )
                              : Icon(
                                  FluentIcons.camera,
                                  size: 10,
                                  color: accent.basedOnLuminance(),
                                ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    AnimatedBuilder(
                      animation: _name,
                      builder: (context, _) => Text(
                        _name.text.trim().isEmpty
                            ? UiText.t(context, 'Nama tampilan')
                            : _name.text.trim(),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                    AnimatedBuilder(
                      animation: _username,
                      builder: (context, _) {
                        final handle = _username.text.trim();
                        final meta = [
                          if (handle.isNotEmpty) '@$handle',
                          if (email.isNotEmpty) email,
                        ].join(' · ');
                        if (meta.isEmpty) return const SizedBox.shrink();
                        return Text(
                          meta,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 11,
                            color: muted,
                          ),
                        );
                      },
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          SizedBox(
            height: 34,
            child: OutlinedButton(
              onPressed: _avatarBusy ? null : _pickAvatar,
              style: const ButtonStyle(
                padding: WidgetStatePropertyAll(
                  EdgeInsets.symmetric(horizontal: 10),
                ),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (_avatarBusy)
                    const SizedBox(
                      width: 14,
                      height: 14,
                      child: ProgressRing(strokeWidth: 2),
                    )
                  else
                    const Icon(FluentIcons.camera, size: 15),
                  const SizedBox(width: 5),
                  Text(
                    UiText.t(context, 'Ganti foto profil'),
                    style: const TextStyle(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );

    final fieldsCard = card(
      Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _TField(
            controller: _name,
            enabled: !_identityVerified,
            textCapitalization: TextCapitalization.words,
            label: UiText.t(context, 'Nama tampilan'),
            prefixIcon: const Icon(FluentIcons.contact, size: 18),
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
          const SizedBox(height: 8),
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
          const SizedBox(height: 8),
          _TField(
            controller: TextEditingController(text: email),
            enabled: false,
            label: UiText.t(context, 'Email'),
            prefixIcon: const Icon(FluentIcons.mail, size: 18),
            helperText: UiText.t(
              context,
              'Email tidak dapat diubah dari aplikasi.',
            ),
          ),
        ],
      ),
    );

    final securityCard = card(
      padding: EdgeInsets.zero,
      ListTile(
        contentPadding: const EdgeInsets.symmetric(horizontal: 10),
        leading: Container(
          width: 30,
          height: 30,
          decoration: BoxDecoration(
            color: accent.withValues(alpha: 0.12),
            borderRadius: BorderRadius.circular(6),
          ),
          child: Icon(FluentIcons.lock, size: 16, color: accent),
        ),
        title: Text(
          UiText.t(context, 'Ganti password'),
          style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600),
        ),
        trailing: Icon(FluentIcons.chevron_right, size: 16, color: muted),
        onPressed: _changePassword,
      ),
    );

    final note = Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(FluentIcons.info, size: 14, color: muted),
        const SizedBox(width: 6),
        Expanded(
          child: Text(
            UiText.t(
              context,
              'Nama tampilan juga diperbarui pada akun personal.',
            ),
            style: TextStyle(fontSize: 11.5, color: muted),
          ),
        ),
      ],
    );

    final body = LayoutBuilder(
      builder: (context, constraints) {
        final wide = constraints.maxWidth >= 900 ||
            (constraints.maxWidth >= 640 &&
                constraints.maxWidth > constraints.maxHeight);
        final content = wide
            ? Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    flex: 5,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        headerCard,
                        const SizedBox(height: 10),
                        fieldsCard,
                      ],
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    flex: 4,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        securityCard,
                        const SizedBox(height: 10),
                        note,
                      ],
                    ),
                  ),
                ],
              )
            : Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  headerCard,
                  const SizedBox(height: 10),
                  fieldsCard,
                  const SizedBox(height: 10),
                  securityCard,
                  const SizedBox(height: 10),
                  note,
                ],
              );
        return SingleChildScrollView(
          padding: EdgeInsets.fromLTRB(
            wide ? 12 : 14,
            8,
            wide ? 12 : 14,
            bottomPad,
          ),
          child: Center(
            child: ConstrainedBox(
              constraints: BoxConstraints(maxWidth: wide ? 960 : 720),
              child: content,
            ),
          ),
        );
      },
    );

    return AppScaffold(
      appBar: AppBar(
        leading: IconButton(
          iconButtonMode: IconButtonMode.small,
          icon: const Icon(FluentIcons.back),
          onPressed: () => Navigator.of(context).maybePop(),
        ),
        title: Text(
          UiText.t(context, 'Edit profil'),
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
        actions: [
          Padding(
            padding: const EdgeInsetsDirectional.only(end: 8),
            child: FilledButton(
              onPressed: _busy ? null : _save,
              child: _busy
                  ? const SizedBox(
                      width: 16,
                      height: 16,
                      child: ProgressRing(strokeWidth: 2),
                    )
                  : Text(
                      UiText.t(context, 'Simpan'),
                      style: const TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
            ),
          ),
        ],
      ),
      body: body,
    );
  }
}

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
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 9),
      prefix: prefixText == null && prefixIcon == null
          ? null
          : Padding(
              padding: const EdgeInsetsDirectional.only(start: 10),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (prefixIcon != null) prefixIcon!,
                  if (prefixText != null)
                    Padding(
                      padding:
                          const EdgeInsetsDirectional.only(start: 2, end: 4),
                      child: Text(prefixText!),
                    ),
                ],
              ),
            ),
      suffix: suffixIcon == null
          ? null
          : Padding(
              padding: const EdgeInsetsDirectional.only(end: 6),
              child: suffixIcon,
            ),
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
          Text(
            label!,
            style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600),
          ),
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
