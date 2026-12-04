import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:latlong2/latlong.dart';
import 'package:provider/provider.dart';

import '../../services/location_service.dart';
import '../../state/auth_store.dart';
import '../../l10n/ui_text.dart';
import '../common.dart';
import '../orders/location_picker_screen.dart';
import '../widgets/account_avatar.dart';

class BusinessLocationScreen extends StatefulWidget {
  const BusinessLocationScreen({
    super.key,
    required this.accountId,
  });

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
  int? _avatarMediaId;
  bool _avatarBusy = false;
  String _typeCode = 'warung';
  String _mode = 'fixed';
  LatLng? _location;
  bool _allowsPresence = false;
  bool _active = true;
  String? _activeUntil;
  bool _loading = true;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _addressController.dispose();
    _nameController.dispose();
    _handleController.dispose();
    _descriptionController.dispose();
    _unitController.dispose();
    _plateController.dispose();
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
          _allowsPresence = account['allows_presence'] == true;
          _active = account['is_active'] != false;
          _activeUntil = account['active_until'] as String?;
          _typeCode = '${account['type_code'] ?? 'warung'}';
          _avatarMediaId = account['avatar_media_id'] as int?;
          _nameController.text = '${account['display_name'] ?? ''}';
          _handleController.text = '${account['handle'] ?? ''}';
          _descriptionController.text = '${account['bio'] ?? ''}';
          _unitController.text = '${account['unit_label'] ?? ''}';
          _plateController.text = '${account['vehicle_plate'] ?? ''}';
          _addressController.text = '${account['address'] ?? ''}';
          if (location is Map) {
            _location = LatLng(
              (location['lat'] as num).toDouble(),
              (location['lng'] as num).toDouble(),
            );
          }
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
      final media = await context.read<AuthStore>().api.uploadFile(
            'media',
            filePath: picked.path,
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

  Future<void> _pickLocation() async {
    final picked = await Navigator.of(context).push<LatLng>(
      MaterialPageRoute(
        builder: (_) => LocationPickerScreen(initial: _location),
      ),
    );
    if (picked != null && mounted) setState(() => _location = picked);
  }

  Future<void> _toggleActive(bool value) async {
    if (value && !_active) {
      final confirmed = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: Text(UiText.t(context, 'Aktifkan akun 24 jam?')),
          content: Text(
            UiText.t(
                context,
                'Akun akan tampil aktif di peta selama 24 jam. Setelah itu akun '
                'mati otomatis dan harus diaktifkan kembali dari Setelan.'),
          ),
          actions: [
            TextButton(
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
    setState(() => _active = value);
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
          context, UiText.t(context, 'Username bisnis tidak valid.'));
      return;
    }
    setState(() => _busy = true);
    final auth = context.read<AuthStore>();
    final pickLocationFirst =
        UiText.t(context, 'Pilih titik lokasi terlebih dahulu.');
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
      final isDriver = _typeCode.startsWith('driver_') || _typeCode == 'courier';
      final body = <String, dynamic>{
        'location_mode': _mode,
        'is_active': _active,
        'display_name': name,
        'handle': handle,
        'bio': _descriptionController.text.trim(),
        'unit_label': _unitController.text.trim(),
        'avatar_media_id': _avatarMediaId,
        if (isDriver) 'vehicle_plate': _plateController.text.trim(),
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
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
            content: Text(UiText.t(context, 'Pengaturan usaha disimpan.'))),
      );
      Navigator.of(context).pop(true);
    } catch (error) {
      if (mounted) showErrorSnack(context, error);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final realtime = _mode == 'realtime';
    return Scaffold(
      appBar: AppBar(
        title: Text(UiText.t(context, 'Pengaturan usaha')),
        actions: [
          TextButton(
            onPressed: _loading || _busy ? null : _save,
            child: _busy
                ? const SizedBox(
                    width: 16,
                    height: 16,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : Text(UiText.t(context, 'Simpan')),
          ),
        ],
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : ListView(
              padding: const EdgeInsets.all(16),
              children: [
                Center(
                  child: GestureDetector(
                    onTap: _pickAvatar,
                    child: Stack(
                      alignment: Alignment.bottomRight,
                      children: [
                        AccountAvatar(
                          account: {'avatar_media_id': _avatarMediaId},
                          radius: 42,
                          token: context.read<AuthStore>().api.accessToken,
                          fallbackIcon: typeIcon(_typeCode),
                        ),
                        Container(
                          padding: const EdgeInsets.all(5),
                          decoration: BoxDecoration(
                            color: Theme.of(context).colorScheme.primary,
                            shape: BoxShape.circle,
                            border: Border.all(color: Colors.white, width: 2),
                          ),
                          child: _avatarBusy
                              ? const SizedBox(
                                  width: 12,
                                  height: 12,
                                  child:
                                      CircularProgressIndicator(strokeWidth: 2),
                                )
                              : const Icon(Icons.photo_camera,
                                  size: 14, color: Colors.white),
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 8),
                Center(
                  child: TextButton(
                    onPressed: _avatarBusy ? null : _pickAvatar,
                    child: Text(UiText.t(context, 'Ganti foto usaha')),
                  ),
                ),
                TextField(
                  controller: _nameController,
                  textCapitalization: TextCapitalization.words,
                  decoration: InputDecoration(
                    labelText: UiText.t(context, 'Nama usaha'),
                    prefixIcon: const Icon(Icons.storefront_outlined),
                  ),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: _handleController,
                  autocorrect: false,
                  decoration: InputDecoration(
                    labelText: UiText.t(context, 'Username bisnis'),
                    prefixText: '@',
                    prefixIcon: const Icon(Icons.alternate_email),
                    helperText: UiText.t(context,
                        'Terpisah dari username personal dan tidak bisa dipakai login.'),
                  ),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: _descriptionController,
                  maxLines: 3,
                  maxLength: 500,
                  textCapitalization: TextCapitalization.sentences,
                  decoration: InputDecoration(
                    labelText: UiText.t(context, 'Deskripsi usaha'),
                    helperText: UiText.t(
                        context,
                        'Bisa diisi kata kunci (mis. bakso, servis AC, antar '
                        'jemput) agar usaha mudah ditemukan lewat pencarian di peta.'),
                    helperMaxLines: 3,
                    alignLabelWithHint: true,
                    prefixIcon: const Icon(Icons.description_outlined),
                  ),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: _unitController,
                  maxLength: 60,
                  textCapitalization: TextCapitalization.words,
                  decoration: InputDecoration(
                    labelText: UiText.t(context, 'Lantai / unit (opsional)'),
                    helperText: UiText.t(context,
                        'Membantu driver menemukan usaha di dalam gedung.'),
                    prefixIcon: const Icon(Icons.meeting_room_outlined),
                  ),
                ),
                const SizedBox(height: 10),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  value: _active,
                  onChanged: _toggleActive,
                  title: Text(UiText.t(context, 'Akun aktif')),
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
                        : UiText.t(context,
                            'Tampil sebagai tutup/nonaktif. Aktifkan untuk tampil 24 jam.'),
                  ),
                  secondary: Icon(
                    _active ? Icons.storefront : Icons.storefront_outlined,
                    color: _active
                        ? Theme.of(context).colorScheme.primary
                        : Theme.of(context).colorScheme.outline,
                  ),
                ),
                const Divider(height: 24),
                Text(
                  UiText.t(context,
                      'Pilih bagaimana akun usaha ini tampil di peta.'),
                  style: Theme.of(context).textTheme.bodyMedium,
                ),
                const SizedBox(height: 12),
                SegmentedButton<String>(
                  segments: [
                    ButtonSegment(
                      value: 'fixed',
                      icon: const Icon(Icons.push_pin_outlined),
                      label: Text(UiText.t(context, 'Freeze')),
                    ),
                    ButtonSegment(
                      value: 'realtime',
                      icon: const Icon(Icons.gps_fixed),
                      label: Text(UiText.t(context, 'Realtime')),
                    ),
                  ],
                  selected: {_mode},
                  onSelectionChanged: (value) =>
                      setState(() => _mode = value.first),
                ),
                const SizedBox(height: 16),
                if (realtime)
                  Card(
                    child: Padding(
                      padding: const EdgeInsets.all(16),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Icon(
                                Icons.gps_fixed,
                                color: Theme.of(context).colorScheme.primary,
                              ),
                              const SizedBox(width: 8),
                              Text(UiText.t(context, 'Realtime GPS'),
                                  style: const TextStyle(
                                      fontWeight: FontWeight.w700)),
                            ],
                          ),
                          const SizedBox(height: 8),
                          Text(
                            _allowsPresence
                                ? UiText.t(context,
                                    'Lokasi presence diperbarui tiap 15 detik selama aplikasi aktif, sehingga driver/layanan terlihat bergerak di peta.')
                                : UiText.t(context,
                                    'Lokasi usaha diperbarui tiap 15 detik selama aplikasi aktif.'),
                          ),
                          if (_location != null) ...[
                            const SizedBox(height: 10),
                            Text(
                              UiText.t(context, 'Posisi terakhir: {0}, {1}', [
                                _location!.latitude.toStringAsFixed(5),
                                _location!.longitude.toStringAsFixed(5),
                              ]),
                              style: Theme.of(context).textTheme.bodySmall,
                            ),
                          ],
                        ],
                      ),
                    ),
                  )
                else
                  Card(
                    child: ListTile(
                      onTap: _busy ? null : _pickLocation,
                      leading: const Icon(Icons.place_outlined),
                      title: Text(UiText.t(context, 'Titik lokasi tetap')),
                      subtitle: Text(
                        _location == null
                            ? UiText.t(context, 'Ketuk untuk memilih di peta')
                            : '${_location!.latitude.toStringAsFixed(5)}, ${_location!.longitude.toStringAsFixed(5)}',
                      ),
                      trailing: const Icon(Icons.chevron_right),
                    ),
                  ),
                if (_typeCode.startsWith('driver_') || _typeCode == 'courier') ...[
                  const SizedBox(height: 14),
                  TextField(
                    controller: _plateController,
                    textCapitalization: TextCapitalization.characters,
                    decoration: InputDecoration(
                      labelText: UiText.t(context, 'Plat nomor'),
                      hintText: 'B 1234 XYZ',
                      prefixIcon: const Icon(Icons.directions_car_outlined),
                    ),
                  ),
                ],
                const SizedBox(height: 14),
                TextField(
                  controller: _addressController,
                  decoration: InputDecoration(
                    labelText: UiText.t(context, 'Alamat tampilan (opsional)'),
                    prefixIcon: const Icon(Icons.home_outlined),
                  ),
                ),
              ],
            ),
    );
  }
}
