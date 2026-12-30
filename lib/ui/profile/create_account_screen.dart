import 'package:flutter/material.dart';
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

class CreateAccountScreen extends StatefulWidget {
  const CreateAccountScreen({super.key});

  @override
  State<CreateAccountScreen> createState() => _CreateAccountScreenState();
}

class _CreateAccountScreenState extends State<CreateAccountScreen> {
  final _formKey = GlobalKey<FormState>();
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
      MaterialPageRoute(
        builder: (_) => LocationPickerScreen(initial: _location),
      ),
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
          .where((type) =>
              type.startsWith('driver_') ||
              type == 'kurir_makanan' ||
              type == 'kurir' ||
              type == 'courier')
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
    if (!_formKey.currentState!.validate() || _type == null) return;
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

  List<DropdownMenuItem<String>> _typeItems(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final byCode = <String, Map<String, dynamic>>{
      for (final type in _types) '${type['type_code']}': type,
    };
    DropdownMenuItem<String> header(String label, String key) {
      return DropdownMenuItem<String>(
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

    DropdownMenuItem<String> entry(Map<String, dynamic> type) {
      final code = '${type['type_code']}';
      return DropdownMenuItem<String>(
        value: code,
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(typeIcon(code), size: 18),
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
      (
        UiText.t(context, 'Toko'),
        'shop',
        ['warung', 'apotek', 'petshop'],
      ),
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
    final items = <DropdownMenuItem<String>>[];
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
    final scheme = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Text(
        text,
        style: TextStyle(
          fontSize: 12,
          fontWeight: FontWeight.w700,
          color: scheme.onSurfaceVariant,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final info = <Widget>[
      Row(
        children: [
          GestureDetector(
            onTap: _avatarBusy ? null : _pickAvatar,
            child: Stack(
              alignment: Alignment.bottomRight,
              children: [
                AccountAvatar(
                  account: {'avatar_media_id': _avatarMediaId},
                  radius: 26,
                  token: context.read<AuthStore>().api.accessToken,
                  fallbackIcon: typeIcon(_type),
                ),
                Container(
                  padding: const EdgeInsets.all(4),
                  decoration: BoxDecoration(
                    color: scheme.primary,
                    shape: BoxShape.circle,
                    border: Border.all(color: scheme.surface, width: 2),
                  ),
                  child: _avatarBusy
                      ? SizedBox(
                          width: 10,
                          height: 10,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: scheme.onPrimary,
                          ),
                        )
                      : Icon(Icons.photo_camera,
                          size: 11, color: scheme.onPrimary),
                ),
              ],
            ),
          ),
          const SizedBox(width: 12),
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
                        fontSize: 15, fontWeight: FontWeight.w800),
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
                          fontSize: 11, color: scheme.onSurfaceVariant),
                    );
                  },
                ),
              ],
            ),
          ),
          IconButton.filledTonal(
            tooltip: UiText.t(context, 'Ganti foto usaha'),
            visualDensity: VisualDensity.compact,
            onPressed: _avatarBusy ? null : _pickAvatar,
            icon: const Icon(Icons.photo_camera_outlined, size: 18),
          ),
        ],
      ),
      const SizedBox(height: 14),
      _sectionTitle(context, UiText.t(context, 'Informasi usaha')),
      DropdownButtonFormField<String>(
        initialValue: _type,
        decoration: InputDecoration(
          labelText: UiText.t(context, 'Tipe akun'),
        ),
        isExpanded: true,
        items: _typeItems(context),
        onChanged: (value) => setState(() => _type = value),
      ),
      const SizedBox(height: 10),
      TextFormField(
        controller: _name,
        textCapitalization: TextCapitalization.words,
        decoration: InputDecoration(
          labelText: UiText.t(context, 'Nama usaha/layanan'),
          prefixIcon: const Icon(Icons.storefront_outlined),
        ),
        validator: (value) => (value == null || value.trim().isEmpty)
            ? UiText.t(context, 'Nama wajib diisi')
            : null,
      ),
      const SizedBox(height: 10),
      TextFormField(
        controller: _handle,
        decoration: InputDecoration(
          labelText: UiText.t(context, 'Handle (opsional)'),
          prefixText: '@',
          helperText: UiText.t(context,
              'Hanya huruf kecil, angka, titik, atau garis bawah.'),
          helperMaxLines: 1,
        ),
        validator: (value) {
          final text = normalizeUsername(value ?? '');
          if (text.isEmpty) return null;
          if (!validUsername(text)) {
            return UiText.t(context,
                'Hanya huruf kecil, angka, titik, atau garis bawah.');
          }
          return null;
        },
      ),
      const SizedBox(height: 10),
      TextFormField(
        controller: _description,
        maxLines: 3,
        maxLength: 500,
        textCapitalization: TextCapitalization.sentences,
        decoration: InputDecoration(
          labelText: UiText.t(context, 'Deskripsi (opsional)'),
          helperText:
              UiText.t(context, 'Kata kunci agar mudah ditemukan di peta.'),
          helperMaxLines: 1,
          alignLabelWithHint: true,
          prefixIcon: const Icon(Icons.description_outlined),
        ),
      ),
    ];
    final status = <Widget>[
      _sectionTitle(context, UiText.t(context, 'Lokasi & status')),
      TextFormField(
        controller: _address,
        decoration: InputDecoration(
          labelText: UiText.t(context, 'Alamat (opsional)'),
          prefixIcon: const Icon(Icons.home_outlined),
        ),
      ),
      const SizedBox(height: 8),
      SwitchListTile(
        contentPadding: EdgeInsets.zero,
        dense: true,
        value: _realtime,
        onChanged: (value) => setState(() => _realtime = value),
        title: Text(
          UiText.t(context, 'Realtime GPS'),
          style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w700),
        ),
        subtitle: Text(
          _realtime
              ? UiText.t(
                  context, 'Posisi mengikuti GPS selama aplikasi aktif.')
              : UiText.t(context, 'Titik lokasi dibekukan di peta.'),
          style: const TextStyle(fontSize: 10.5),
        ),
        secondary: const Icon(Icons.gps_fixed),
      ),
      if (_realtime)
        Padding(
          padding: const EdgeInsets.only(top: 2),
          child: Text(
            UiText.t(context, 'Izin lokasi akan diaktifkan untuk akun ini.'),
            style:
                TextStyle(fontSize: 10.5, color: scheme.onSurfaceVariant),
          ),
        )
      else
        Card(
          margin: EdgeInsets.zero,
          child: ListTile(
            dense: true,
            onTap: _pickLocation,
            leading: const Icon(Icons.place_outlined),
            title: Text(
              UiText.t(context, 'Titik lokasi tetap'),
              style: const TextStyle(
                  fontSize: 12.5, fontWeight: FontWeight.w600),
            ),
            subtitle: Text(
              _location == null
                  ? UiText.t(context, 'Ketuk untuk memilih di peta')
                  : '${_location!.latitude.toStringAsFixed(5)}, '
                      '${_location!.longitude.toStringAsFixed(5)}',
              style: const TextStyle(fontSize: 10.5),
            ),
            trailing: const Icon(Icons.chevron_right),
          ),
        ),
      const SizedBox(height: 10),
      Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(Icons.info_outline, size: 14, color: scheme.onSurfaceVariant),
          const SizedBox(width: 6),
          Expanded(
            child: Text(
              UiText.t(context,
                  'Akun aktif otomatis 24 jam; bisa diubah di Pengaturan usaha.'),
              style:
                  TextStyle(fontSize: 10.5, color: scheme.onSurfaceVariant),
            ),
          ),
        ],
      ),
      const SizedBox(height: 18),
      AnimatedBuilder(
        animation: _name,
        builder: (context, _) {
          final ready = _type != null && _name.text.trim().isNotEmpty;
          return SizedBox(
            width: double.infinity,
            child: FilledButton(
              onPressed: _busy || !ready ? null : _submit,
              child: _busy
                  ? const SizedBox(
                      width: 20,
                      height: 20,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : Text(UiText.t(context, 'Buat akun usaha')),
            ),
          );
        },
      ),
    ];
    return Scaffold(
      appBar: AppBar(title: Text(UiText.t(context, 'Akun usaha baru'))),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : Form(
              key: _formKey,
              child: ListView(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 28),
                children: [
                  LayoutBuilder(
                    builder: (context, constraints) {
                      if (constraints.maxWidth >= 900) {
                        return Center(
                          child: ConstrainedBox(
                            constraints:
                                const BoxConstraints(maxWidth: 1100),
                            child: Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.stretch,
                                    children: info,
                                  ),
                                ),
                                const SizedBox(width: 24),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.stretch,
                                    children: status,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        );
                      }
                      return Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          ...info,
                          const SizedBox(height: 16),
                          ...status,
                        ],
                      );
                    },
                  ),
                ],
              ),
            ),
    );
  }
}
