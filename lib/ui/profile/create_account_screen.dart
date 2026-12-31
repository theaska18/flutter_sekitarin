// ignore_for_file: unused_element_parameter
import 'package:fluent_ui/fluent_ui.dart';
import 'package:image_picker/image_picker.dart';
import 'package:latlong2/latlong.dart';
import 'package:provider/provider.dart';

import '../../services/location_service.dart';
import '../../state/auth_store.dart';
import '../../l10n/business_types.dart';
import '../../l10n/ui_text.dart';
import '../common.dart';
import '../orders/location_picker_screen.dart';
import '../widgets/account_avatar.dart';
import '../widgets/fluent/app_scaffold.dart';
import '../theme.dart';
import '../widgets/type_glyph.dart';
import 'package:flutter/services.dart';

class CreateAccountScreen extends StatefulWidget {
  const CreateAccountScreen({super.key});

  @override
  State<CreateAccountScreen> createState() => _CreateAccountScreenState();
}

class _CreateAccountScreenState extends State<CreateAccountScreen> {
  String? _nameError;
  String? _handleError;
  final _name = TextEditingController();
  final _handle = TextEditingController();
  final _address = TextEditingController();
  final _description = TextEditingController();
  List<Map<String, dynamic>> _types = [];
  String? _type;
  LatLng? _location;
  bool _realtime = false;
  bool _loading = true;
  bool _busy = false;
  int? _avatarMediaId;
  bool _avatarBusy = false;

  @override
  void initState() {
    super.initState();
    _loadTypes();
  }

  @override
  void dispose() {
    _name.dispose();
    _handle.dispose();
    _address.dispose();
    _description.dispose();
    super.dispose();
  }

  Future<void> _pickLocation() async {
    final picked = await Navigator.of(context).push<LatLng>(
      FluentPageRoute(builder: (_) => LocationPickerScreen(initial: _location)),
    );
    if (picked != null && mounted) setState(() => _location = picked);
  }

  Future<void> _pickAvatar() async {
    if (_avatarBusy) return;
    final picked = await ImagePicker().pickImage(
      source: ImageSource.gallery,
      imageQuality: 85,
      maxWidth: 1200,
    );
    if (picked == null || !mounted) return;
    setState(() => _avatarBusy = true);
    try {
      final media = await context.read<AuthStore>().api.uploadBytes(
        'media',
        bytes: await picked.readAsBytes(),
        filename: picked.name,
        purpose: 'avatar',
      );
      final payload = media['media'];
      if (payload is Map && payload['media_id'] is int) {
        setState(() => _avatarMediaId = payload['media_id'] as int);
      }
    } catch (error) {
      if (mounted) showErrorSnack(context, error);
    } finally {
      if (mounted) setState(() => _avatarBusy = false);
    }
  }

  Future<void> _loadTypes() async {
    final current = await LocationService.current();
    if (current != null && mounted) {
      setState(() => _location = current);
    }
    try {
      final data = await context.read<AuthStore>().api.get('account-types');
      if (!mounted) return;
      // A user may only hold one business per driver type, so hide the driver
      // types already owned (motor, mobil, kurir).
      final ownedDriverTypes = context
          .read<AuthStore>()
          .accounts
          .map((account) => '${account['type_code'] ?? ''}')
          .where(
            (type) =>
                type.startsWith('driver_') ||
                type == 'kurir_makanan' ||
                type == 'kurir' ||
                type == 'courier',
          )
          .toSet();
      setState(() {
        _types = data is Map && data['data'] is List
            ? (data['data'] as List)
                  .whereType<Map>()
                  .map((item) => Map<String, dynamic>.from(item))
                  .where((item) {
                    final code = '${item['type_code']}';
                    if (code == 'personal') return false;
                    if (ownedDriverTypes.contains(code)) return false;
                    return true;
                  })
                  .toList()
            : [];
        _type = _types.isEmpty ? null : _types.first['type_code'] as String?;
      });
    } catch (error) {
      if (mounted) showErrorSnack(context, error);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _submit() async {
    final nameError = _name.text.trim().isEmpty
        ? UiText.t(context, 'Nama wajib diisi')
        : null;
    final handleText = normalizeUsername(_handle.text);
    final handleError = handleText.isNotEmpty && !validUsername(handleText)
        ? UiText.t(
            context,
            'Hanya huruf kecil, angka, titik, atau garis bawah.',
          )
        : null;
    setState(() {
      _nameError = nameError;
      _handleError = handleError;
    });
    if (nameError != null || handleError != null || _type == null) return;
    setState(() => _busy = true);
    final auth = context.read<AuthStore>();
    try {
      if (_realtime) {
        await auth.api.put('me/consents/location', {
          'granted': true,
          'policy_version': '1.0',
        });
      }
      final position = _location ?? await LocationService.current();
      final body = <String, dynamic>{
        'type_code': _type,
        'display_name': _name.text.trim(),
        'location_mode': _realtime ? 'realtime' : 'fixed',
      };
      if (_handle.text.trim().isNotEmpty) {
        body['handle'] = _handle.text.trim().toLowerCase();
      }
      if (_address.text.trim().isNotEmpty) {
        body['address'] = _address.text.trim();
      }
      if (_description.text.trim().isNotEmpty) {
        body['bio'] = _description.text.trim();
      }
      body['location'] = position == null
          ? {'lat': -6.9147, 'lng': 107.6098}
          : {'lat': position.latitude, 'lng': position.longitude};
      final data = await auth.api.post('accounts', body);
      final account = data['account'];
      if (account is Map && account['account_id'] != null) {
        final accountId = account['account_id'] as int;
        if (_avatarMediaId != null) {
          try {
            await auth.api.patch('accounts/$accountId', {
              'avatar_media_id': _avatarMediaId,
            });
          } catch (_) {}
        }
        await auth.switchAccount(accountId);
      }
      if (mounted) Navigator.of(context).pop(true);
    } catch (error) {
      if (mounted) showErrorSnack(context, error);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  List<ComboBoxItem<String>> _typeItems(BuildContext context) {
    final scheme = _schemeOf(context);
    final byCode = <String, Map<String, dynamic>>{
      for (final type in _types) '${type['type_code']}': type,
    };
    ComboBoxItem<String> header(String label, String key) {
      return ComboBoxItem<String>(
        enabled: false,
        value: '__group_$key',
        child: Padding(
          padding: const EdgeInsets.only(top: 8, bottom: 2),
          child: Text(
            label.toUpperCase(),
            style: TextStyle(
              fontSize: 9.5,
              fontWeight: FontWeight.w800,
              letterSpacing: 0.6,
              color: scheme.onSurfaceVariant,
            ),
          ),
        ),
      );
    }

    ComboBoxItem<String> entry(Map<String, dynamic> type) {
      final code = '${type['type_code']}';
      return ComboBoxItem<String>(
        value: code,
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            TypeGlyph(type: code, size: 18),
            const SizedBox(width: 8),
            Text(
              businessTypeName(context, code, '${type['label'] ?? ''}'),
              overflow: TextOverflow.ellipsis,
            ),
          ],
        ),
      );
    }

    final groups = <(String, String, List<String>)>[
      (
        UiText.t(context, 'Makanan & minuman'),
        'food',
        ['restoran', 'katering'],
      ),
      (UiText.t(context, 'Toko'), 'shop', ['warung', 'apotek', 'petshop']),
      (
        UiText.t(context, 'Jasa'),
        'service',
        [
          'tambal_ban',
          'bengkel',
          'cuci_kendaraan',
          'teknisi',
          'laundry',
          'salon',
          'terapis',
          'jasa_panggilan',
          'jasa_umum',
        ],
      ),
      (UiText.t(context, 'Kesehatan'), 'health', ['klinik']),
      (
        UiText.t(context, 'Transportasi'),
        'transport',
        ['driver_motor', 'driver_mobil', 'kurir_makanan', 'kurir_barang'],
      ),
    ];
    final items = <ComboBoxItem<String>>[];
    final used = <String>{};
    for (final group in groups) {
      final codes = group.$3.where(byCode.containsKey).toList();
      if (codes.isEmpty) continue;
      items.add(header(group.$1, group.$2));
      for (final code in codes) {
        items.add(entry(byCode[code]!));
        used.add(code);
      }
    }
    for (final type in _types) {
      final code = '${type['type_code']}';
      if (used.add(code)) items.add(entry(type));
    }
    return items;
  }

  Widget _sectionTitle(BuildContext context, String text) {
    final scheme = _schemeOf(context);
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Text(
        text,
        style: TextStyle(
          fontSize: 12.5,
          fontWeight: FontWeight.w700,
          color: scheme.onSurfaceVariant,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final scheme = _schemeOf(context);
    final theme = FluentTheme.of(context);
    final media = MediaQuery.sizeOf(context);
    final wide = media.width >= 640 && media.width > media.height;
    final bottomPad = (wide ? 14 : 20) + MediaQuery.viewPaddingOf(context).bottom;
    final cardColor = Color.alphaBlend(
      theme.cardColor,
      theme.resources.solidBackgroundFillColorBase,
    );

    final typeField = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          UiText.t(context, 'Tipe akun'),
          style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600),
        ),
        const SizedBox(height: 4),
        ComboBox<String>(
          value: _type,
          isExpanded: true,
          items: _typeItems(context),
          onChanged: (value) {
            if (value != null && !value.startsWith('__group_')) {
              setState(() => _type = value);
            }
          },
        ),
      ],
    );
    final nameField = _TField(
      controller: _name,
      textCapitalization: TextCapitalization.words,
      label: UiText.t(context, 'Nama usaha/layanan'),
      prefixIcon: const Icon(FluentIcons.shop, size: 18),
      errorText: _nameError,
      onChanged: (_) {
        if (_nameError != null) setState(() => _nameError = null);
      },
    );
    final handleField = _TField(
      controller: _handle,
      label: UiText.t(context, 'Handle (opsional)'),
      prefixText: '@',
      helperText: UiText.t(
        context,
        'Hanya huruf kecil, angka, titik, atau garis bawah.',
      ),
      errorText: _handleError,
      onChanged: (_) {
        if (_handleError != null) setState(() => _handleError = null);
      },
    );
    final descriptionField = _TField(
      controller: _description,
      maxLines: wide ? 2 : 3,
      maxLength: 500,
      textCapitalization: TextCapitalization.sentences,
      label: UiText.t(context, 'Deskripsi (opsional)'),
      helperText: UiText.t(
        context,
        'Kata kunci agar mudah ditemukan di peta.',
      ),
      prefixIcon: const Icon(FluentIcons.document, size: 18),
    );

    final info = <Widget>[
      Row(
        children: [
          Semantics(
            button: true,
            label: UiText.t(context, 'Ganti foto usaha'),
            child: Tooltip(
              message: UiText.t(context, 'Ganti foto usaha'),
              child: GestureDetector(
                onTap: _avatarBusy ? null : _pickAvatar,
                child: Stack(
                  alignment: Alignment.bottomRight,
                  children: [
                    AccountAvatar(
                      account: {'avatar_media_id': _avatarMediaId},
                      radius: 24,
                      token: context.read<AuthStore>().api.accessToken,
                      fallbackIcon: typeIcon(_type),
                      fallbackType: _type,
                    ),
                    Container(
                      padding: const EdgeInsets.all(3),
                      decoration: BoxDecoration(
                        color: scheme.primary,
                        shape: BoxShape.circle,
                        border: Border.all(color: cardColor, width: 2),
                      ),
                      child: _avatarBusy
                          ? SizedBox(
                              width: 9,
                              height: 9,
                              child: ProgressRing(
                                strokeWidth: 2,
                                activeColor: scheme.onPrimary,
                              ),
                            )
                          : Icon(
                              FluentIcons.camera,
                              size: 10,
                              color: scheme.onPrimary,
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
                        ? businessTypeName(context, _type, '')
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
                  animation: _handle,
                  builder: (context, _) {
                    final handle = _handle.text.trim();
                    if (handle.isEmpty) return const SizedBox.shrink();
                    return Text(
                      '@$handle',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 11,
                        color: scheme.onSurfaceVariant,
                      ),
                    );
                  },
                ),
              ],
            ),
          ),
        ],
      ),
      const SizedBox(height: 10),
      _sectionTitle(context, UiText.t(context, 'Informasi usaha')),
      if (wide)
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(flex: 4, child: typeField),
            const SizedBox(width: 8),
            Expanded(flex: 5, child: nameField),
          ],
        )
      else ...[
        typeField,
        const SizedBox(height: 8),
        nameField,
      ],
      const SizedBox(height: 8),
      handleField,
      const SizedBox(height: 8),
      descriptionField,
    ];

    final locationTile = Card(
      margin: EdgeInsets.zero,
      padding: EdgeInsets.zero,
      backgroundColor: Color.alphaBlend(
        theme.resources.controlFillColorDefault,
        cardColor,
      ),
      borderRadius: const BorderRadius.all(Radius.circular(6)),
      child: ListTile(
        contentPadding: const EdgeInsets.symmetric(horizontal: 10),
        onPressed: _pickLocation,
        leading: const Icon(FluentIcons.map_pin, size: 18),
        title: Text(
          UiText.t(context, 'Titik lokasi tetap'),
          style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600),
        ),
        subtitle: Text(
          _location == null
              ? UiText.t(context, 'Ketuk untuk memilih di peta')
              : '${_location!.latitude.toStringAsFixed(5)}, '
                    '${_location!.longitude.toStringAsFixed(5)}',
          style: const TextStyle(fontSize: 10.5),
        ),
        trailing: const Icon(FluentIcons.chevron_right, size: 16),
      ),
    );

    final status = <Widget>[
      _sectionTitle(context, UiText.t(context, 'Lokasi & status')),
      _TField(
        controller: _address,
        label: UiText.t(context, 'Alamat (opsional)'),
        prefixIcon: const Icon(FluentIcons.home, size: 18),
      ),
      const SizedBox(height: 8),
      Row(
        children: [
          Icon(FluentIcons.location, size: 18, color: scheme.onSurface),
          const SizedBox(width: 8),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  UiText.t(context, 'Realtime GPS'),
                  style: const TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                Text(
                  _realtime
                      ? UiText.t(
                          context,
                          'Posisi mengikuti GPS selama aplikasi aktif.',
                        )
                      : UiText.t(context, 'Titik lokasi dibekukan di peta.'),
                  style: TextStyle(
                    fontSize: 10.5,
                    color: scheme.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          ToggleSwitch(
            checked: _realtime,
            onChanged: (value) => setState(() => _realtime = value),
          ),
        ],
      ),
      if (_realtime)
        Padding(
          padding: const EdgeInsets.only(top: 2),
          child: Text(
            UiText.t(context, 'Izin lokasi akan diaktifkan untuk akun ini.'),
            style: TextStyle(fontSize: 10.5, color: scheme.onSurfaceVariant),
          ),
        )
      else ...[
        const SizedBox(height: 4),
        locationTile,
      ],
      const SizedBox(height: 8),
      Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(FluentIcons.info, size: 14, color: scheme.onSurfaceVariant),
          const SizedBox(width: 6),
          Expanded(
            child: Text(
              UiText.t(
                context,
                'Akun aktif otomatis 24 jam; bisa diubah di Pengaturan usaha.',
              ),
              style: TextStyle(fontSize: 10.5, color: scheme.onSurfaceVariant),
            ),
          ),
        ],
      ),
      const SizedBox(height: 12),
      AnimatedBuilder(
        animation: _name,
        builder: (context, _) {
          final ready = _type != null && _name.text.trim().isNotEmpty;
          return SizedBox(
            width: double.infinity,
            height: 40,
            child: FilledButton(
              onPressed: _busy || !ready ? null : _submit,
              child: _busy
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: ProgressRing(strokeWidth: 2),
                    )
                  : Text(UiText.t(context, 'Buat akun usaha')),
            ),
          );
        },
      ),
    ];

    Widget card(Widget child) => Card(
      backgroundColor: cardColor,
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 12),
      child: child,
    );

    return AppScaffold(
      appBar: AppBar(
        leading: IconButton(
          iconButtonMode: IconButtonMode.small,
          icon: const Icon(FluentIcons.back),
          onPressed: () => Navigator.of(context).maybePop(),
        ),
        title: Text(UiText.t(context, 'Akun usaha baru')),
      ),
      body: _loading
          ? const Center(child: ProgressRing())
          : LayoutBuilder(
              builder: (context, constraints) {
                if (wide) {
                  return ListView(
                    padding: EdgeInsets.fromLTRB(12, 8, 12, bottomPad),
                    children: [
                      Center(
                        child: ConstrainedBox(
                          constraints: const BoxConstraints(maxWidth: 1000),
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Expanded(
                                child: card(
                                  Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.stretch,
                                    children: info,
                                  ),
                                ),
                              ),
                              const SizedBox(width: 12),
                              Expanded(
                                child: card(
                                  Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.stretch,
                                    children: status,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ],
                  );
                }
                final sidePadding = constraints.maxWidth > 720
                    ? (constraints.maxWidth - 720) / 2
                    : 12.0;
                return ListView(
                  padding: EdgeInsets.fromLTRB(
                    sidePadding,
                    8,
                    sidePadding,
                    bottomPad,
                  ),
                  children: [
                    card(
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: info,
                      ),
                    ),
                    const SizedBox(height: 10),
                    card(
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: status,
                      ),
                    ),
                  ],
                );
              },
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
          : Padding(
              padding: const EdgeInsetsDirectional.only(start: 10),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (prefixIcon != null) prefixIcon!,
                  if (prefixText != null)
                    Padding(
                      padding: const EdgeInsetsDirectional.only(start: 2, end: 4),
                      child: Text(prefixText!),
                    ),
                ],
              ),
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
