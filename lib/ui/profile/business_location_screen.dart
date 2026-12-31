// ignore_for_file: unused_element_parameter
import 'package:fluent_ui/fluent_ui.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';
import 'package:latlong2/latlong.dart';
import 'package:provider/provider.dart';

import '../../services/location_service.dart';
import '../../state/auth_store.dart';
import '../../l10n/ui_text.dart';
import '../common.dart';
import '../orders/location_picker_screen.dart';
import '../widgets/account_avatar.dart';
import 'business_verification_screen.dart';
import '../widgets/app_dialog.dart';
import '../theme.dart';
import '../widgets/fluent/app_scaffold.dart';
import '../widgets/fluent/app_dialogs.dart';
import '../widgets/fluent/app_messenger.dart';

class BusinessLocationScreen extends StatefulWidget {
  const BusinessLocationScreen({super.key, required this.accountId});

  final int accountId;

  @override
  State<BusinessLocationScreen> createState() => _BusinessLocationScreenState();
}

class _BusinessLocationScreenState extends State<BusinessLocationScreen> {
  final _addressController = TextEditingController();
  final _nameController = TextEditingController();
  final _handleController = TextEditingController();
  final _descriptionController = TextEditingController();
  final _unitController = TextEditingController();
  final _plateController = TextEditingController();
  final _internalBaseController = TextEditingController();
  final _internalPerKmController = TextEditingController();
  String _currencyCode = 'IDR';

  String get _currencyPrefix {
    final formatted = formatMoney(_currencyCode, 0);
    final symbol = formatted.replaceAll(RegExp(r'[0-9.,\s\u00a0]+'), '');
    return symbol.isEmpty ? '$_currencyCode ' : '$symbol ';
  }

  int? _avatarMediaId;
  bool _avatarBusy = false;
  String _typeCode = 'warung';
  String _mode = 'fixed';
  String _timezone = 'Asia/Jakarta';
  LatLng? _location;
  bool _allowsPresence = false;
  bool _fulfillPickup = true;
  bool _fulfillDelivery = true;
  bool _fulfillInternal = false;
  bool _active = true;
  String? _activeUntil;
  bool _loading = true;
  bool _busy = false;
  bool _dirty = false;
  bool _verified = false;

  @override
  void initState() {
    super.initState();
    for (final controller in [
      _addressController,
      _nameController,
      _handleController,
      _descriptionController,
      _unitController,
      _plateController,
      _internalBaseController,
      _internalPerKmController,
    ]) {
      controller.addListener(_markDirty);
    }
    _load();
  }

  String _moneyInput(dynamic value) {
    final number = (value as num?)?.toDouble() ?? 0;
    if (number == number.roundToDouble()) return number.toInt().toString();
    return number.toString();
  }

  bool get _isFulfillmentDriver {
    return _typeCode.startsWith('driver_') ||
        _typeCode == 'courier' ||
        _typeCode == 'kurir_makanan' ||
        _typeCode == 'kurir';
  }

  void _markDirty() {
    if (_loading || _dirty) return;
    setState(() => _dirty = true);
  }

  @override
  void dispose() {
    _addressController.dispose();
    _nameController.dispose();
    _handleController.dispose();
    _descriptionController.dispose();
    _unitController.dispose();
    _plateController.dispose();
    _internalBaseController.dispose();
    _internalPerKmController.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final data = await context.read<AuthStore>().api.get(
        'accounts/${widget.accountId}',
      );
      final account = data is Map ? data['account'] : null;
      if (account is Map) {
        final location = account['location'];
        setState(() {
          _mode = '${account['location_mode'] ?? 'fixed'}';
          _fulfillPickup = account['fulfill_pickup'] != false;
          _fulfillDelivery = account['fulfill_delivery'] != false;
          _fulfillInternal = account['fulfill_internal'] == true;
          _timezone = '${account['timezone'] ?? 'Asia/Jakarta'}';
          _allowsPresence = account['allows_presence'] == true;
          _active = account['is_active'] != false;
          _activeUntil = account['active_until'] as String?;
          _typeCode = '${account['type_code'] ?? 'warung'}';
          _verified = account['verified'] == true;
          _avatarMediaId = account['avatar_media_id'] as int?;
          _nameController.text = '${account['display_name'] ?? ''}';
          _handleController.text = '${account['handle'] ?? ''}';
          _descriptionController.text = '${account['bio'] ?? ''}';
          _unitController.text = '${account['unit_label'] ?? ''}';
          _plateController.text = '${account['vehicle_plate'] ?? ''}';
          _currencyCode = '${account['currency_code'] ?? 'IDR'}';
          _internalBaseController.text = _moneyInput(
            account['internal_delivery_base'],
          );
          _internalPerKmController.text = _moneyInput(
            account['internal_delivery_per_km'],
          );
          _addressController.text = '${account['address'] ?? ''}';
          if (location is Map) {
            _location = LatLng(
              (location['lat'] as num).toDouble(),
              (location['lng'] as num).toDouble(),
            );
          }
          _dirty = false;
        });
      }
    } catch (error) {
      if (mounted) showErrorSnack(context, error);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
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
        setState(() {
          _avatarMediaId = payload['media_id'] as int;
          _dirty = true;
        });
      }
    } catch (error) {
      if (mounted) showErrorSnack(context, error);
    } finally {
      if (mounted) setState(() => _avatarBusy = false);
    }
  }

  Future<void> _pickLocation() async {
    final picked = await Navigator.of(context).push<LatLng>(
      FluentPageRoute(builder: (_) => LocationPickerScreen(initial: _location)),
    );
    if (picked != null && mounted) {
      setState(() {
        _location = picked;
        _dirty = true;
      });
    }
  }

  Future<void> _toggleActive(bool value) async {
    if (value && !_active) {
      final confirmed = await showAppDialog(
        context: context,
        builder: (context) => AppAlertDialog(
          title: Text(UiText.t(context, 'Aktifkan akun 24 jam?')),
          content: Text(
            UiText.t(
              context,
              'Akun akan tampil aktif di peta selama 24 jam. Setelah itu akun '
              'mati otomatis dan harus diaktifkan kembali dari Setelan.',
            ),
          ),
          actions: [
            Button(
              onPressed: () => Navigator.of(context).pop(false),
              child: Text(UiText.t(context, 'Batal')),
            ),
            FilledButton(
              onPressed: () => Navigator.of(context).pop(true),
              child: Text(UiText.t(context, 'Aktifkan')),
            ),
          ],
        ),
      );
      if (confirmed != true || !mounted) return;
    }
    setState(() {
      _active = value;
      _dirty = true;
    });
  }

  Future<void> _pickTimezone() async {
    final size = MediaQuery.sizeOf(context);
    final landscape = size.width > size.height;
    final selected = await showAppSheet(
      context: context,
      isScrollControlled: true,
      maxWidth: landscape ? 760 : 620,
      builder: (_) => _TimezoneSheet(current: _timezone),
    );
    if (selected != null && mounted) {
      setState(() {
        _timezone = selected;
        _dirty = true;
      });
    }
  }

  Future<void> _save() async {
    if (_busy) return;
    final name = _nameController.text.trim();
    final handle = normalizeUsername(_handleController.text);
    if (name.isEmpty) {
      showErrorSnack(context, UiText.t(context, 'Nama usaha wajib diisi.'));
      return;
    }
    if (!validUsername(handle)) {
      showErrorSnack(
        context,
        UiText.t(context, 'Username bisnis tidak valid.'),
      );
      return;
    }
    final internalBase =
        double.tryParse(_internalBaseController.text.trim()) ?? 0;
    final internalPerKm =
        double.tryParse(_internalPerKmController.text.trim()) ?? 0;
    if (!_isFulfillmentDriver &&
        _typeCode != 'personal' &&
        !_fulfillPickup &&
        !_fulfillDelivery &&
        !_fulfillInternal) {
      showErrorSnack(
        context,
        UiText.t(context, 'Pilih minimal satu metode pemenuhan.'),
      );
      return;
    }
    setState(() => _busy = true);
    final auth = context.read<AuthStore>();
    final pickLocationFirst = UiText.t(
      context,
      'Pilih titik lokasi terlebih dahulu.',
    );
    try {
      if (_mode == 'realtime') {
        await auth.api.put('me/consents/location', {
          'granted': true,
          'policy_version': '1.0',
        });
      }
      final position = _mode == 'fixed'
          ? _location
          : (_location ?? await LocationService.current());
      final isDriver =
          _typeCode.startsWith('driver_') || _typeCode == 'courier';
      final body = <String, dynamic>{
        'location_mode': _mode,
        'timezone': _timezone,
        'is_active': _active,
        'display_name': name,
        'handle': handle,
        'bio': _descriptionController.text.trim(),
        'unit_label': _unitController.text.trim(),
        'avatar_media_id': _avatarMediaId,
        if (isDriver) 'vehicle_plate': _plateController.text.trim(),
        if (!_isFulfillmentDriver && _typeCode != 'personal') ...{
          'fulfill_pickup': _fulfillPickup,
          'fulfill_delivery': _fulfillDelivery,
          'fulfill_internal': _fulfillInternal,
          'internal_delivery_base': internalBase,
          'internal_delivery_per_km': internalPerKm,
        },
      };
      if (position != null) {
        body['location'] = {
          'lat': position.latitude,
          'lng': position.longitude,
          'source': _mode == 'realtime' ? 'gps' : 'manual',
          if (_addressController.text.trim().isNotEmpty)
            'address': _addressController.text.trim(),
        };
      } else if (_mode == 'fixed') {
        throw Exception(pickLocationFirst);
      }
      if (_addressController.text.trim().isNotEmpty) {
        body['address'] = _addressController.text.trim();
      }
      await auth.api.patch('accounts/${widget.accountId}', body);
      await auth.refresh();
      if (!mounted) return;
      setState(() => _dirty = false);
      showAppToast(context, UiText.t(context, 'Pengaturan usaha disimpan.'));
      Navigator.of(context).pop(true);
    } catch (error) {
      if (mounted) showErrorSnack(context, error);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Widget _fieldHint(BuildContext context, String text) {
    final scheme = _schemeOf(context);
    return Text(
      text,
      style: TextStyle(fontSize: 10.5, color: scheme.onSurfaceVariant),
    );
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

  Future<void> _openVerification() async {
    await Navigator.of(context).push(
      FluentPageRoute<void>(
        builder: (_) => BusinessVerificationScreen(accountId: widget.accountId),
      ),
    );
    if (mounted) await _load();
  }

  @override
  Widget build(BuildContext context) {
    final realtime = _mode == 'realtime';
    final scheme = _schemeOf(context);
    final theme = FluentTheme.of(context);
    final media = MediaQuery.sizeOf(context);
    final wide = media.width >= 640 && media.width > media.height;
    final bottomPad = (wide ? 14 : 20) + MediaQuery.viewPaddingOf(context).bottom;
    final cardColor = Color.alphaBlend(
      theme.cardColor,
      theme.resources.solidBackgroundFillColorBase,
    );
    final subColor = Color.alphaBlend(
      theme.resources.controlFillColorDefault,
      cardColor,
    );
    final token = context.read<AuthStore>().api.accessToken;
    final isDriver = _typeCode.startsWith('driver_') || _typeCode == 'courier';
    final address = _addressController.text.trim();
    final showFulfillment = _typeCode != 'personal' && !_isFulfillmentDriver;

    final profile = <Widget>[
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
                      token: token,
                      fallbackIcon: typeIcon(_typeCode),
                      fallbackType: _typeCode,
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
                  animation: _nameController,
                  builder: (context, _) => Text(
                    _nameController.text.trim().isEmpty
                        ? UiText.t(context, 'Nama usaha')
                        : _nameController.text.trim(),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
                AnimatedBuilder(
                  animation: _handleController,
                  builder: (context, _) => Text(
                    '@${_handleController.text.trim()}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 11,
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
      const SizedBox(height: 10),
      _sectionTitle(context, UiText.t(context, 'Profil usaha')),
      Builder(builder: (context) {
        final nameField = _TField(
          controller: _nameController,
          textCapitalization: TextCapitalization.words,
          label: UiText.t(context, 'Nama usaha'),
          prefixIcon: const Icon(FluentIcons.shop, size: 18),
        );
        final handleField = _TField(
          controller: _handleController,
          autocorrect: false,
          label: UiText.t(context, 'Username bisnis'),
          prefixText: '@',
          suffixIcon: Tooltip(
            message: UiText.t(
              context,
              'Terpisah dari username personal dan tidak bisa dipakai login.',
            ),
            child: const Icon(FluentIcons.info, size: 17),
          ),
          helperText: UiText.t(
            context,
            'Username khusus bisnis, tidak bisa dipakai login.',
          ),
        );
        if (!wide) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [nameField, const SizedBox(height: 8), handleField],
          );
        }
        return Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(child: nameField),
            const SizedBox(width: 8),
            Expanded(child: handleField),
          ],
        );
      }),
      const SizedBox(height: 8),
      _TField(
        controller: _descriptionController,
        maxLines: wide ? 2 : 3,
        maxLength: 500,
        textCapitalization: TextCapitalization.sentences,
        label: UiText.t(context, 'Deskripsi usaha'),
        helperText: UiText.t(
          context,
          'Kata kunci agar mudah ditemukan di peta.',
        ),
      ),
      const SizedBox(height: 8),
      _TField(
        controller: _unitController,
        maxLength: 60,
        textCapitalization: TextCapitalization.words,
        label: UiText.t(context, 'Lantai / unit (opsional)'),
        prefixIcon: const Icon(FluentIcons.home, size: 18),
        helperText: UiText.t(context, 'Membantu driver menemukan unit.'),
      ),
    ];

    Widget switchRow({
      required bool value,
      required ValueChanged<bool> onChanged,
      required String title,
      required IconData icon,
      required String subtitle,
    }) {
      return _SwitchRow(
        value: value,
        onChanged: onChanged,
        secondary: Icon(icon, size: 18, color: scheme.onSurface),
        title: Text(
          title,
          style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700),
        ),
        subtitle: Text(
          subtitle,
          style: TextStyle(fontSize: 11, color: scheme.onSurfaceVariant),
        ),
      );
    }

    final fulfillment = <Widget>[
      _sectionTitle(context, UiText.t(context, 'Pemenuhan pesanan')),
      switchRow(
        value: _fulfillPickup,
        onChanged: (value) => setState(() {
          _fulfillPickup = value;
          _dirty = true;
        }),
        title: UiText.t(context, 'Ambil di tempat'),
        icon: FluentIcons.shop,
        subtitle: UiText.t(context, 'Pembeli mengambil pesanan sendiri.'),
      ),
      const Divider(),
      switchRow(
        value: _fulfillDelivery,
        onChanged: (value) => setState(() {
          _fulfillDelivery = value;
          _dirty = true;
        }),
        title: UiText.t(context, 'Diantar'),
        icon: FluentIcons.delivery_truck,
        subtitle: UiText.t(
          context,
          'Dikirim ke penawaran kurir makanan di sekitar.',
        ),
      ),
      const Divider(),
      switchRow(
        value: _fulfillInternal,
        onChanged: (value) => setState(() {
          _fulfillInternal = value;
          _dirty = true;
        }),
        title: UiText.t(context, 'Kirim internal'),
        icon: FluentIcons.delivery_truck,
        subtitle: UiText.t(context, 'Dikirim sendiri oleh usaha tanpa kurir.'),
      ),
      if (_fulfillInternal) ...[
        const Divider(),
        Padding(
          padding: const EdgeInsets.only(top: 8),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: _TField(
                      controller: _internalBaseController,
                      keyboardType: TextInputType.number,
                      inputFormatters: [
                        FilteringTextInputFormatter.digitsOnly,
                      ],
                      label: UiText.t(context, 'Nilai awal'),
                      prefixText: _currencyPrefix,
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: _TField(
                      controller: _internalPerKmController,
                      keyboardType: TextInputType.number,
                      inputFormatters: [
                        FilteringTextInputFormatter.digitsOnly,
                      ],
                      label: UiText.t(context, 'Harga per KM'),
                      prefixText: _currencyPrefix,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              _fieldHint(
                context,
                UiText.t(
                  context,
                  'Ongkir kirim internal = nilai awal + harga per KM × jarak.',
                ),
              ),
            ],
          ),
        ),
      ],
      const SizedBox(height: 8),
      _fieldHint(
        context,
        UiText.t(context, 'Pilih metode yang tersedia untuk pembeli.'),
      ),
    ];

    final status = <Widget>[
      _sectionTitle(context, UiText.t(context, 'Status & lokasi')),
      _SwitchRow(
        value: _active,
        onChanged: _toggleActive,
        title: Text(
          UiText.t(context, 'Akun aktif'),
          style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700),
        ),
        subtitle: Text(
          _active
              ? UiText.t(
                  context,
                  'Aktif 24 jam{0}. Setelah itu mati otomatis dan harus diaktifkan lagi dari Setelan.',
                  [
                    _activeUntil == null
                        ? ''
                        : UiText.t(context, ' hingga {0}', [
                            formatWhen(_activeUntil),
                          ]),
                  ],
                )
              : UiText.t(
                  context,
                  'Tampil sebagai tutup/nonaktif. Aktifkan untuk tampil 24 jam.',
                ),
          style: TextStyle(fontSize: 10.5, color: scheme.onSurfaceVariant),
        ),
        secondary: Icon(
          FluentIcons.shop,
          size: 18,
          color: _active ? scheme.primary : scheme.outline,
        ),
      ),
      const SizedBox(height: 8),
      Row(
        children: [
          Expanded(
            child: ToggleButton(
              checked: _mode == 'fixed',
              onChanged: (_) => setState(() {
                _mode = 'fixed';
                _dirty = true;
              }),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  const Icon(FluentIcons.pinned, size: 16),
                  const SizedBox(width: 4),
                  Flexible(
                    child: Text(
                      UiText.t(context, 'Lokasi tetap'),
                      style: const TextStyle(fontSize: 11.5),
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(width: 6),
          Expanded(
            child: ToggleButton(
              checked: _mode == 'realtime',
              onChanged: (_) => setState(() {
                _mode = 'realtime';
                _dirty = true;
              }),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  const Icon(FluentIcons.location, size: 16),
                  const SizedBox(width: 4),
                  Flexible(
                    child: Text(
                      UiText.t(context, 'Realtime GPS'),
                      style: const TextStyle(fontSize: 11.5),
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
      const SizedBox(height: 6),
      _fieldHint(
        context,
        realtime
            ? UiText.t(context, 'Posisi mengikuti GPS selama aplikasi aktif.')
            : UiText.t(
                context,
                'Pin tetap di titik yang dipilih; usaha tidak bergerak di peta.',
              ),
      ),
      const SizedBox(height: 8),
      if (realtime)
        Card(
          margin: EdgeInsets.zero,
          padding: const EdgeInsets.fromLTRB(10, 8, 10, 10),
          backgroundColor: subColor,
          borderRadius: const BorderRadius.all(Radius.circular(6)),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Icon(FluentIcons.location, color: scheme.primary, size: 16),
                  const SizedBox(width: 6),
                  Text(
                    UiText.t(context, 'Realtime GPS'),
                    style: const TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 4),
              Text(
                _allowsPresence
                    ? UiText.t(
                        context,
                        'Lokasi presence diperbarui tiap 15 detik selama aplikasi aktif, sehingga driver/layanan terlihat bergerak di peta.',
                      )
                    : UiText.t(
                        context,
                        'Lokasi usaha diperbarui tiap 15 detik selama aplikasi aktif.',
                      ),
                style: const TextStyle(fontSize: 11, height: 1.3),
              ),
              if (_location != null) ...[
                const SizedBox(height: 6),
                Text(
                  UiText.t(context, 'Posisi terakhir: {0}, {1}', [
                    _location!.latitude.toStringAsFixed(5),
                    _location!.longitude.toStringAsFixed(5),
                  ]),
                  style: TextStyle(
                    fontSize: 10.5,
                    color: scheme.onSurfaceVariant,
                  ),
                ),
              ],
            ],
          ),
        )
      else
        Card(
          margin: EdgeInsets.zero,
          padding: EdgeInsets.zero,
          backgroundColor: subColor,
          borderRadius: const BorderRadius.all(Radius.circular(6)),
          child: ListTile(
            contentPadding: const EdgeInsets.symmetric(horizontal: 10),
            onPressed: _busy ? null : _pickLocation,
            leading: const Icon(FluentIcons.map_pin, size: 18),
            title: Text(
              UiText.t(context, 'Titik lokasi tetap'),
              style: const TextStyle(
                fontSize: 12.5,
                fontWeight: FontWeight.w600,
              ),
            ),
            subtitle: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (address.isNotEmpty)
                  Text(
                    address,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontSize: 10.5),
                  ),
                Text(
                  _location == null
                      ? UiText.t(context, 'Ketuk untuk memilih di peta')
                      : '${_location!.latitude.toStringAsFixed(5)}, '
                            '${_location!.longitude.toStringAsFixed(5)}',
                  style: TextStyle(
                    fontSize: 10,
                    color: scheme.onSurfaceVariant,
                  ),
                ),
              ],
            ),
            trailing: const Icon(FluentIcons.chevron_right, size: 16),
          ),
        ),
      const SizedBox(height: 8),
      Card(
        margin: EdgeInsets.zero,
        padding: EdgeInsets.zero,
        backgroundColor: subColor,
        borderRadius: const BorderRadius.all(Radius.circular(6)),
        child: ListTile(
          contentPadding: const EdgeInsets.symmetric(horizontal: 10),
          onPressed: _busy ? null : _pickTimezone,
          leading: const Icon(FluentIcons.globe, size: 18),
          title: Text(
            UiText.t(context, 'Zona waktu'),
            style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600),
          ),
          subtitle: Text(
            '$_timezone · ${UiText.t(context, 'Dipakai untuk jam ketersediaan barang.')}',
            style: const TextStyle(fontSize: 10.5),
          ),
          trailing: const Icon(FluentIcons.chevron_right, size: 16),
        ),
      ),
      if (isDriver) ...[
        const SizedBox(height: 8),
        _TField(
          controller: _plateController,
          textCapitalization: TextCapitalization.characters,
          label: UiText.t(context, 'Plat nomor'),
          placeholder: 'B 1234 XYZ',
          prefixIcon: const Icon(FluentIcons.car, size: 18),
        ),
      ],
      const SizedBox(height: 8),
      _TField(
        controller: _addressController,
        label: UiText.t(context, 'Alamat tampilan (opsional)'),
        prefixIcon: const Icon(FluentIcons.home, size: 18),
      ),
      const SizedBox(height: 8),
      Card(
        margin: EdgeInsets.zero,
        padding: EdgeInsets.zero,
        backgroundColor: subColor,
        borderRadius: const BorderRadius.all(Radius.circular(6)),
        child: ListTile(
          contentPadding: const EdgeInsets.symmetric(horizontal: 10),
          onPressed: _openVerification,
          leading: Icon(
            _verified ? FluentIcons.verified_brand : FluentIcons.shield,
            size: 18,
            color: _verified
                ? context.sekitar.success
                : scheme.onSurfaceVariant,
          ),
          title: Text(
            UiText.t(context, 'Verifikasi bisnis'),
            style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600),
          ),
          subtitle: Text(
            _verified
                ? UiText.t(context, 'Terverifikasi')
                : UiText.t(context, 'Lengkapi dokumen untuk badge hijau.'),
            style: const TextStyle(fontSize: 10.5),
          ),
          trailing: const Icon(FluentIcons.chevron_right, size: 16),
        ),
      ),
    ];

    Widget card(List<Widget> children) => Card(
      backgroundColor: cardColor,
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: children,
      ),
    );

    final profileCard = card(profile);
    final fulfillmentCard = card(fulfillment);
    final statusCard = card(status);

    return PopScope(
      canPop: !_dirty,
      onPopInvokedWithResult: (didPop, result) async {
        if (didPop) return;
        final leave = await showAppDialog(
          context: context,
          builder: (dialogContext) => AppAlertDialog(
            title: Text(UiText.t(dialogContext, 'Buang perubahan?')),
            content: Text(
              UiText.t(
                dialogContext,
                'Perubahan belum disimpan. Keluar tanpa menyimpan?',
              ),
            ),
            actions: [
              Button(
                onPressed: () => Navigator.of(dialogContext).pop(false),
                child: Text(UiText.t(dialogContext, 'Batal')),
              ),
              AppDangerButton(
                onPressed: () => Navigator.of(dialogContext).pop(true),
                child: Text(UiText.t(dialogContext, 'Ya, buang')),
              ),
            ],
          ),
        );
        if (leave == true && context.mounted) Navigator.of(context).pop();
      },
      child: AppScaffold(
        appBar: AppBar(
          leading: IconButton(
            iconButtonMode: IconButtonMode.small,
            icon: const Icon(FluentIcons.back),
            onPressed: () => Navigator.of(context).maybePop(),
          ),
          title: Text(
            UiText.t(context, 'Pengaturan usaha'),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
          actions: [
            FilledButton(
              onPressed: (_loading || _busy || !_dirty) ? null : _save,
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
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.stretch,
                                    children: [
                                      profileCard,
                                      if (showFulfillment) ...[
                                        const SizedBox(height: 10),
                                        fulfillmentCard,
                                      ],
                                    ],
                                  ),
                                ),
                                const SizedBox(width: 12),
                                Expanded(child: statusCard),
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
                      profileCard,
                      if (showFulfillment) ...[
                        const SizedBox(height: 10),
                        fulfillmentCard,
                      ],
                      const SizedBox(height: 10),
                      statusCard,
                    ],
                  );
                },
              ),
      ),
    );
  }
}

class _TimezoneSheet extends StatefulWidget {
  const _TimezoneSheet({required this.current});

  final String current;

  @override
  State<_TimezoneSheet> createState() => _TimezoneSheetState();
}

class _TimezoneSheetState extends State<_TimezoneSheet> {
  static const zones = <String>[
    'UTC',
    'Asia/Jakarta',
    'Asia/Pontianak',
    'Asia/Makassar',
    'Asia/Jayapura',
    'Asia/Singapore',
    'Asia/Kuala_Lumpur',
    'Asia/Bangkok',
    'Asia/Ho_Chi_Minh',
    'Asia/Manila',
    'Asia/Hong_Kong',
    'Asia/Shanghai',
    'Asia/Taipei',
    'Asia/Tokyo',
    'Asia/Seoul',
    'Asia/Kolkata',
    'Asia/Karachi',
    'Asia/Dhaka',
    'Asia/Dubai',
    'Asia/Riyadh',
    'Asia/Jerusalem',
    'Europe/London',
    'Europe/Dublin',
    'Europe/Paris',
    'Europe/Berlin',
    'Europe/Madrid',
    'Europe/Rome',
    'Europe/Amsterdam',
    'Europe/Brussels',
    'Europe/Vienna',
    'Europe/Stockholm',
    'Europe/Warsaw',
    'Europe/Moscow',
    'Europe/Istanbul',
    'America/New_York',
    'America/Chicago',
    'America/Denver',
    'America/Los_Angeles',
    'America/Toronto',
    'America/Mexico_City',
    'America/Bogota',
    'America/Lima',
    'America/Sao_Paulo',
    'America/Argentina/Buenos_Aires',
    'Australia/Perth',
    'Australia/Brisbane',
    'Australia/Sydney',
    'Australia/Melbourne',
    'Pacific/Auckland',
    'Africa/Cairo',
    'Africa/Lagos',
    'Africa/Nairobi',
    'Africa/Johannesburg',
  ];

  final _search = TextEditingController();
  String _query = '';

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final scheme = _schemeOf(context);
    final theme = FluentTheme.of(context);
    final media = MediaQuery.sizeOf(context);
    final landscape = media.width > media.height;
    final filtered = zones
        .where((zone) => zone.toLowerCase().contains(_query.toLowerCase()))
        .toList();
    final desired = media.height * (landscape ? 0.86 : 0.72);
    final available = media.height * 0.92 - MediaQuery.viewInsetsOf(context).bottom;
    final height = desired <= available
        ? desired
        : (available < 150 ? 150.0 : available);
    final bottomPad = 10 + MediaQuery.viewPaddingOf(context).bottom;
    final columns = landscape || media.width >= 560 ? 2 : 1;

    Widget zoneTile(String zone, {required bool bordered}) {
      final selected = zone == widget.current;
      final accent = theme.accentColor.normal;
      return Semantics(
        button: true,
        selected: selected,
        label: zone,
        excludeSemantics: true,
        child: SizedBox(
          height: 40,
          child: Button(
            onPressed: () => Navigator.of(context).pop(zone),
            style: ButtonStyle(
              padding: const WidgetStatePropertyAll(
                EdgeInsets.symmetric(horizontal: 10),
              ),
              backgroundColor: WidgetStatePropertyAll(
                selected ? accent.withValues(alpha: 0.14) : Colors.transparent,
              ),
              foregroundColor: WidgetStatePropertyAll(
                selected ? accent : theme.resources.textFillColorPrimary,
              ),
              shape: WidgetStatePropertyAll(
                RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(6),
                  side: bordered
                      ? BorderSide(
                          color: selected
                              ? accent.withValues(alpha: 0.35)
                              : theme.resources.dividerStrokeColorDefault
                                  .withValues(alpha: 0.5),
                        )
                      : BorderSide.none,
                ),
              ),
            ),
            child: SizedBox(
              width: double.infinity,
              child: Row(
                mainAxisAlignment: MainAxisAlignment.start,
                children: [
                  Expanded(
                    child: Text(
                      zone,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      textAlign: TextAlign.start,
                      style: TextStyle(
                        fontSize: 12.5,
                        fontWeight:
                            selected ? FontWeight.w700 : FontWeight.w500,
                        color: selected
                            ? accent
                            : theme.resources.textFillColorPrimary,
                      ),
                    ),
                  ),
                  if (selected) ...[
                    const SizedBox(width: 4),
                    Icon(FluentIcons.check_mark, size: 15, color: accent),
                  ],
                ],
              ),
            ),
          ),
        ),
      );
    }

    final Widget results;
    if (filtered.isEmpty) {
      results = Center(
        child: Padding(
          padding: EdgeInsets.fromLTRB(16, 8, 16, bottomPad + 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                FluentIcons.search,
                size: 28,
                color: scheme.onSurfaceVariant,
              ),
              const SizedBox(height: 8),
              Text(
                UiText.t(context, 'Zona waktu tidak ditemukan'),
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 12.5,
                  color: scheme.onSurfaceVariant,
                ),
              ),
            ],
          ),
        ),
      );
    } else if (columns > 1) {
      results = GridView.builder(
        padding: EdgeInsets.fromLTRB(12, 2, 12, bottomPad),
        gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
          crossAxisCount: columns,
          mainAxisExtent: 40,
          mainAxisSpacing: 4,
          crossAxisSpacing: 6,
        ),
        itemCount: filtered.length,
        itemBuilder: (context, index) =>
            zoneTile(filtered[index], bordered: true),
      );
    } else {
      results = ListView.separated(
        padding: EdgeInsets.fromLTRB(10, 2, 10, bottomPad),
        itemCount: filtered.length,
        separatorBuilder: (_, __) => const Divider(),
        itemBuilder: (context, index) =>
            zoneTile(filtered[index], bordered: false),
      );
    }

    return SizedBox(
      height: height,
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.only(top: 6, bottom: 4),
            child: Container(
              width: 36,
              height: 4,
              decoration: BoxDecoration(
                color: scheme.outlineVariant,
                borderRadius: BorderRadius.circular(2),
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 0, 14, 6),
            child: Row(
              children: [
                Icon(
                  FluentIcons.globe,
                  size: 17,
                  color: theme.accentColor.normal,
                ),
                const SizedBox(width: 7),
                Expanded(
                  child: Text(
                    UiText.t(context, 'Zona waktu'),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
                if (_query.isNotEmpty)
                  Padding(
                    padding: const EdgeInsetsDirectional.only(start: 8),
                    child: Text(
                      '${filtered.length}',
                      style: TextStyle(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w600,
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                  ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 0, 12, 6),
            child: _TField(
              controller: _search,
              onChanged: (value) => setState(() => _query = value),
              placeholder: UiText.t(context, 'Cari zona waktu…'),
              prefixIcon: const Icon(FluentIcons.search, size: 18),
              suffixIcon: _query.isEmpty
                  ? null
                  : Tooltip(
                      message: UiText.t(context, 'Hapus'),
                      child: GestureDetector(
                        onTap: () {
                          _search.clear();
                          setState(() => _query = '');
                        },
                        child: Icon(
                          FluentIcons.clear,
                          size: 15,
                          color: scheme.onSurfaceVariant,
                        ),
                      ),
                    ),
            ),
          ),
          Expanded(child: results),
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
              padding: const EdgeInsetsDirectional.only(end: 8),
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

class _SwitchRow extends StatelessWidget {
  const _SwitchRow({
    required this.value,
    required this.onChanged,
    required this.title,
    this.subtitle,
    this.secondary,
    this.contentPadding,
  });
  final bool value;
  final ValueChanged<bool>? onChanged;
  final Widget title;
  final Widget? subtitle;
  final Widget? secondary;
  final EdgeInsetsGeometry? contentPadding;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: contentPadding ?? EdgeInsets.zero,
      child: Row(
        children: [
          if (secondary != null) ...[secondary!, const SizedBox(width: 10)],
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                title,
                if (subtitle != null) ...[const SizedBox(height: 2), subtitle!],
              ],
            ),
          ),
          const SizedBox(width: 8),
          ToggleSwitch(checked: value, onChanged: onChanged),
        ],
      ),
    );
  }
}
