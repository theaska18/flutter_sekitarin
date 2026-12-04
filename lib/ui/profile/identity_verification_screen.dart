import 'dart:io';

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../config.dart';

import '../../l10n/ui_text.dart';
import '../../state/auth_store.dart';
import '../common.dart';

const Color _verifiedGreen = Color(0xFF16A34A);

/// Identity verification: a person verifies once with their e-KTP and a selfie
/// holding it. Approval verifies every account they own (personal + business).
class IdentityVerificationScreen extends StatefulWidget {
  const IdentityVerificationScreen({super.key});

  @override
  State<IdentityVerificationScreen> createState() =>
      _IdentityVerificationScreenState();
}

class _IdentityVerificationScreenState
    extends State<IdentityVerificationScreen> {
  final _name = TextEditingController();
  final _nik = TextEditingController();
  final _picker = ImagePicker();

  bool _loading = true;
  bool _submitting = false;
  String _documentType = 'ktp';
  bool _consent = false;
  String? _error;
  Map<String, dynamic>? _status;
  DateTime? _birthDate;
  String? _ktpPath;
  String? _selfiePath;

  @override
  void initState() {
    super.initState();
    final user = context.read<AuthStore>().user;
    _name.text = '${user?['display_name'] ?? ''}';
    _load();
  }

  @override
  void dispose() {
    _name.dispose();
    _nik.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final data = await context.read<AuthStore>().api.get('me/verification');
      if (!mounted) return;
      setState(() {
        _status =
            data is Map ? Map<String, dynamic>.from(data) : <String, dynamic>{};
      });
    } catch (error) {
      if (mounted) {
        setState(() =>
            _error = UiText.t(context, 'Gagal memuat status verifikasi.'));
      }
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _pickPhoto({required bool selfie}) async {
    final source = await showModalBottomSheet<ImageSource>(
      context: context,
      showDragHandle: true,
      builder: (sheetContext) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(Icons.photo_camera_outlined),
              title: Text(UiText.t(sheetContext, 'Ambil foto')),
              onTap: () => Navigator.of(sheetContext).pop(ImageSource.camera),
            ),
            ListTile(
              leading: const Icon(Icons.photo_library_outlined),
              title: Text(UiText.t(sheetContext, 'Pilih dari galeri')),
              onTap: () => Navigator.of(sheetContext).pop(ImageSource.gallery),
            ),
          ],
        ),
      ),
    );
    if (source == null) return;
    final file = await _picker.pickImage(
      source: source,
      maxWidth: 1800,
      imageQuality: 88,
    );
    if (file == null || !mounted) return;
    setState(() {
      if (selfie) {
        _selfiePath = file.path;
      } else {
        _ktpPath = file.path;
      }
    });
  }

  Future<void> _submit() async {
    final l10nNik = _documentType == 'sim'
        ? UiText.t(context, 'Nomor SIM harus terdiri dari 8–20 angka.')
        : UiText.t(context, 'NIK harus terdiri dari 16 angka.');
    final name = _name.text.trim();
    if (name.length < 2) {
      showErrorSnack(
          context,
          _documentType == 'sim'
              ? UiText.t(context, 'Nama sesuai KTP wajib diisi.')
                  .replaceAll('KTP', 'SIM')
              : UiText.t(context, 'Nama sesuai KTP wajib diisi.'));
      return;
    }
    if (!(_documentType == 'sim'
        ? RegExp(r'^\d{8,20}$').hasMatch(_nik.text.trim())
        : RegExp(r'^\d{16}$').hasMatch(_nik.text.trim()))) {
      showErrorSnack(context, l10nNik);
      return;
    }
    if (_ktpPath == null) {
      showErrorSnack(
          context,
          _documentType == 'sim'
              ? UiText.t(context, 'Foto e-KTP wajib diunggah.')
                  .replaceAll('e-KTP', 'SIM')
              : UiText.t(context, 'Foto e-KTP wajib diunggah.'));
      return;
    }
    if (_selfiePath == null) {
      showErrorSnack(
        context,
        _documentType == 'sim'
            ? UiText.t(context, 'Selfie memegang e-KTP wajib diunggah.')
                .replaceAll('e-KTP', 'SIM')
            : UiText.t(context, 'Selfie memegang e-KTP wajib diunggah.'),
      );
      return;
    }
    if (!_consent) {
      showErrorSnack(
          context, UiText.t(context, 'Persetujuan wajib dicentang.'));
      return;
    }
    setState(() => _submitting = true);
    final api = context.read<AuthStore>().api;
    try {
      final ktp = await api.uploadFile(
        'media',
        filePath: _ktpPath!,
        purpose: 'document',
      );
      final selfie = await api.uploadFile(
        'media',
        filePath: _selfiePath!,
        purpose: 'document',
      );
      final ktpId = (ktp['media'] as Map?)?['media_id'];
      final selfieId = (selfie['media'] as Map?)?['media_id'];
      final birth = _birthDate == null
          ? null
          : '${_birthDate!.year.toString().padLeft(4, '0')}-'
              '${_birthDate!.month.toString().padLeft(2, '0')}-'
              '${_birthDate!.day.toString().padLeft(2, '0')}';
      final response = await api.post('me/verification', {
        'document_type': _documentType,
        'nik': _nik.text.trim(),
        'full_name': name,
        'birth_date': birth,
        'ktp_media_id': ktpId,
        'selfie_media_id': selfieId,
        'consent': true,
        'policy_version': _status?['policy_version'],
      });
      if (!mounted) return;
      final verification = response['verification'];
      final identityStatus = verification is Map
          ? '${verification['identity_status'] ?? ''}'
          : '${response['status'] ?? ''}';
      final message = identityStatus == 'verified'
          ? UiText.t(context, 'Identitas terverifikasi')
          : identityStatus == 'rejected'
              ? UiText.t(context, 'Pengajuan ditolak')
              : UiText.t(
                  context, 'Pengajuan terkirim. Mohon tunggu peninjauan.');
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(message)),
      );
      await context.read<AuthStore>().refresh();
      if (!mounted) return;
      setState(() {
        _ktpPath = null;
        _selfiePath = null;
        _consent = false;
      });
      await _load();
    } catch (error) {
      if (mounted) showErrorSnack(context, error);
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  Future<void> _withdraw() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(UiText.t(dialogContext, 'Tarik persetujuan & hapus data')),
        content: Text(
          UiText.t(
            dialogContext,
            'Semua foto KTP dan selfie Anda akan dihapus, badge verifikasi dicabut, dan data identitas tidak disimpan lagi. Lanjutkan?',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: Text(UiText.t(dialogContext, 'Batal')),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: const Color(0xFFB91C1C),
            ),
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: Text(UiText.t(dialogContext, 'Hapus')),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    setState(() => _submitting = true);
    try {
      await context.read<AuthStore>().api.delete(
        'me/verification',
        query: {
          'policy_version': '${_status?['policy_version'] ?? ''}',
        },
      );
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(UiText.t(context, 'Data verifikasi dihapus.')),
        ),
      );
      await context.read<AuthStore>().refresh();
      if (mounted) await _load();
    } catch (error) {
      if (mounted) showErrorSnack(context, error);
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  Future<void> _openPrivacyPolicy() async {
    final uri = Uri.parse(AppConfig.privacyUrl);
    await launchUrl(uri, mode: LaunchMode.externalApplication);
  }

  Future<void> _pickBirthDate() async {
    final now = DateTime.now();
    final picked = await showDatePicker(
      context: context,
      initialDate: _birthDate ?? DateTime(now.year - 25, 1, 1),
      firstDate: DateTime(1900),
      lastDate: now,
    );
    if (picked != null && mounted) setState(() => _birthDate = picked);
  }

  @override
  Widget build(BuildContext context) {
    final status = '${_status?['identity_status'] ?? 'none'}';
    final verified = status == 'verified' || _status?['verified'] == true;
    final pending = status == 'pending';
    final rejected = status == 'rejected';
    final canSubmit = _status?['can_submit'] == true;
    final attempts = _status?['attempts'] ?? 0;
    final last = _status?['last_submission'];
    final rejectReason = last is Map ? '${last['reject_reason'] ?? ''}' : '';

    return Scaffold(
      appBar: AppBar(title: Text(UiText.t(context, 'Verifikasi identitas'))),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _error != null
              ? _ErrorBody(message: _error!, onRetry: _load)
              : ListView(
                  padding: const EdgeInsets.fromLTRB(16, 16, 16, 32),
                  children: [
                    if (verified)
                      _StatusCard(
                        color: _verifiedGreen,
                        icon: Icons.verified,
                        title: UiText.t(context, 'Identitas terverifikasi'),
                        body: UiText.t(
                          context,
                          'Semua akun Anda kini menampilkan badge hijau terverifikasi.',
                        ),
                      )
                    else if (pending)
                      _StatusCard(
                        color: const Color(0xFFB45309),
                        icon: Icons.hourglass_top,
                        title: UiText.t(context, 'Menunggu peninjauan'),
                        body: UiText.t(
                          context,
                          'Pengajuan Anda sedang ditinjau admin. Kami akan mengabari hasilnya.',
                        ),
                      )
                    else if (rejected) ...[
                      _StatusCard(
                        color: const Color(0xFFB91C1C),
                        icon: Icons.error_outline,
                        title: UiText.t(context, 'Pengajuan ditolak'),
                        body: rejectReason.isNotEmpty
                            ? UiText.t(context, 'Alasan: {0}', [rejectReason])
                            : UiText.t(
                                context,
                                'Pengajuan Anda sedang ditinjau admin. Kami akan mengabari hasilnya.',
                              ),
                      ),
                      const SizedBox(height: 10),
                      Text(
                        canSubmit
                            ? UiText.t(context, 'Ajukan ulang')
                            : UiText.t(
                                context,
                                'Anda dapat mengajukan ulang setelah 24 jam.',
                              ),
                        style: Theme.of(context).textTheme.bodySmall,
                      ),
                    ],
                    const SizedBox(height: 16),
                    Text(
                      verified
                          ? UiText.t(context, 'Identitas terverifikasi')
                          : UiText.t(context, 'Verifikasi identitas'),
                      style: const TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      UiText.t(
                        context,
                        'Verifikasi menaikkan kepercayaan: badge hijau tampil di peta, profil, dan chat.',
                      ),
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                    const SizedBox(height: 4),
                    Text(
                      UiText.t(
                        context,
                        'Verifikasi cukup sekali; semua akun bisnis Anda ikut terverifikasi.',
                      ),
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                    if (!verified) ...[
                      const SizedBox(height: 14),
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Expanded(
                            child: _StepTile(
                              number: '1',
                              label: _documentType == 'sim'
                                  ? UiText.t(context, 'Foto e-KTP').replaceAll('e-KTP', 'SIM')
                                  : UiText.t(context, 'Foto e-KTP'),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: _StepTile(
                              number: '2',
                              label: _documentType == 'sim'
                                  ? UiText.t(context, 'Selfie memegang e-KTP').replaceAll('e-KTP', 'SIM')
                                  : UiText.t(context, 'Selfie memegang e-KTP'),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: _StepTile(
                              number: '3',
                              label: UiText.t(context, 'Menunggu peninjauan'),
                            ),
                          ),
                        ],
                      ),
                    ],
                    if (!verified && canSubmit) ...[
                      const SizedBox(height: 20),
                      SegmentedButton<String>(
                        segments: const [
                          ButtonSegment(value: 'ktp', label: Text('e-KTP')),
                          ButtonSegment(value: 'sim', label: Text('SIM')),
                        ],
                        selected: {_documentType},
                        onSelectionChanged: (value) => setState(() {
                          _documentType = value.first;
                          _nik.clear();
                        }),
                      ),
                      const SizedBox(height: 12),
                      TextField(
                        controller: _name,
                        decoration: InputDecoration(
                          labelText: _documentType == 'sim'
                              ? UiText.t(context, 'Nama sesuai e-KTP').replaceAll('e-KTP', 'SIM')
                              : UiText.t(context, 'Nama sesuai e-KTP'),
                          border: const OutlineInputBorder(),
                        ),
                        textCapitalization: TextCapitalization.words,
                      ),
                      const SizedBox(height: 12),
                      TextField(
                        controller: _nik,
                        keyboardType: TextInputType.number,
                        maxLength: _documentType == 'sim' ? 20 : 16,
                        decoration: InputDecoration(
                          labelText: _documentType == 'sim'
                              ? 'SIM'
                              : UiText.t(context, 'NIK'),
                          border: const OutlineInputBorder(),
                          counterText: '',
                        ),
                      ),
                      const SizedBox(height: 12),
                      OutlinedButton.icon(
                        onPressed: _pickBirthDate,
                        icon: const Icon(Icons.cake_outlined),
                        label: Text(
                          _birthDate == null
                              ? UiText.t(context, 'Tanggal lahir')
                              : '${_birthDate!.day}/${_birthDate!.month}/${_birthDate!.year}',
                        ),
                      ),
                      const SizedBox(height: 16),
                      Row(
                        children: [
                          Expanded(
                            child: _PhotoField(
                              label: _documentType == 'sim'
                                  ? UiText.t(context, 'Foto e-KTP').replaceAll('e-KTP', 'SIM')
                                  : UiText.t(context, 'Foto e-KTP'),
                              path: _ktpPath,
                              onTap: () => _pickPhoto(selfie: false),
                              replaceLabel: UiText.t(context, 'Ganti foto'),
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: _PhotoField(
                              label: _documentType == 'sim'
                                  ? UiText.t(context, 'Selfie memegang e-KTP').replaceAll('e-KTP', 'SIM')
                                  : UiText.t(context, 'Selfie memegang e-KTP'),
                              path: _selfiePath,
                              onTap: () => _pickPhoto(selfie: true),
                              replaceLabel: UiText.t(context, 'Ganti foto'),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 16),
                      CheckboxListTile(
                        value: _consent,
                        onChanged: (value) =>
                            setState(() => _consent = value ?? false),
                        contentPadding: EdgeInsets.zero,
                        controlAffinity: ListTileControlAffinity.leading,
                        title: Text(
                          UiText.t(
                            context,
                            'Saya menyetujui pemrosesan data identitas saya untuk verifikasi sesuai kebijakan privasi.',
                          ),
                          style: const TextStyle(fontSize: 12),
                        ),
                      ),
                      Text(
                        UiText.t(
                          context,
                          'Dokumen Anda hanya dilihat admin dan tidak dibagikan ke pengguna lain.',
                        ),
                        style: Theme.of(context).textTheme.bodySmall,
                      ),
                      Align(
                        alignment: Alignment.centerLeft,
                        child: TextButton(
                          onPressed: _openPrivacyPolicy,
                          child: Text(
                            UiText.t(context, 'Buka kebijakan privasi'),
                          ),
                        ),
                      ),
                      const SizedBox(height: 16),
                      FilledButton(
                        onPressed: _submitting ? null : _submit,
                        child: _submitting
                            ? const SizedBox(
                                width: 18,
                                height: 18,
                                child:
                                    CircularProgressIndicator(strokeWidth: 2),
                              )
                            : Text(UiText.t(context, 'Kirim pengajuan')),
                      ),
                      if (attempts >= 3 && !verified) ...[
                        const SizedBox(height: 10),
                        Text(
                          UiText.t(
                            context,
                            'Batas percobaan tercapai. Hubungi dukungan.',
                          ),
                          style: const TextStyle(
                            color: Color(0xFFB91C1C),
                            fontSize: 12,
                          ),
                        ),
                      ],
                    ],
                    if (status != 'none') ...[
                      const Divider(height: 32),
                      TextButton.icon(
                        onPressed: _submitting ? null : _withdraw,
                        icon: const Icon(Icons.delete_outline, size: 18),
                        label: Text(
                          UiText.t(
                            context,
                            'Tarik persetujuan & hapus data',
                          ),
                        ),
                        style: TextButton.styleFrom(
                          foregroundColor: const Color(0xFFB91C1C),
                        ),
                      ),
                    ],
                    if (verified)
                      Align(
                        alignment: Alignment.centerLeft,
                        child: TextButton(
                          onPressed: _openPrivacyPolicy,
                          child: Text(
                            UiText.t(context, 'Buka kebijakan privasi'),
                          ),
                        ),
                      ),
                  ],
                ),
    );
  }
}

class _StepTile extends StatelessWidget {
  const _StepTile({required this.number, required this.label});

  final String number;
  final String label;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 10),
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(10),
      ),
      child: Column(
        children: [
          Container(
            width: 22,
            height: 22,
            alignment: Alignment.center,
            decoration: const BoxDecoration(
              color: Color(0xFF16A34A),
              shape: BoxShape.circle,
            ),
            child: Text(
              number,
              style: const TextStyle(
                color: Colors.white,
                fontSize: 11,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
          const SizedBox(height: 6),
          Text(
            label,
            textAlign: TextAlign.center,
            style: const TextStyle(fontSize: 10, height: 1.25),
          ),
        ],
      ),
    );
  }
}

class _StatusCard extends StatelessWidget {
  const _StatusCard({
    required this.color,
    required this.icon,
    required this.title,
    required this.body,
  });

  final Color color;
  final IconData icon;
  final String title;
  final String body;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.10),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: color.withValues(alpha: 0.35)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, color: color),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: TextStyle(
                    fontWeight: FontWeight.w700,
                    color: color,
                  ),
                ),
                const SizedBox(height: 4),
                Text(body, style: const TextStyle(fontSize: 12)),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _PhotoField extends StatelessWidget {
  const _PhotoField({
    required this.label,
    required this.path,
    required this.onTap,
    required this.replaceLabel,
  });

  final String label;
  final String? path;
  final VoidCallback onTap;
  final String replaceLabel;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(12),
      child: Container(
        height: 150,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(12),
          border:
              Border.all(color: Theme.of(context).colorScheme.outlineVariant),
        ),
        clipBehavior: Clip.antiAlias,
        child: path == null
            ? Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  const Icon(Icons.add_a_photo_outlined),
                  const SizedBox(height: 6),
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 6),
                    child: Text(
                      label,
                      textAlign: TextAlign.center,
                      style: const TextStyle(fontSize: 11),
                    ),
                  ),
                ],
              )
            : Stack(
                fit: StackFit.expand,
                children: [
                  Image.file(File(path!), fit: BoxFit.cover),
                  Positioned(
                    left: 0,
                    right: 0,
                    bottom: 0,
                    child: Container(
                      color: Colors.black54,
                      padding: const EdgeInsets.symmetric(vertical: 4),
                      child: Text(
                        replaceLabel,
                        textAlign: TextAlign.center,
                        style:
                            const TextStyle(color: Colors.white, fontSize: 11),
                      ),
                    ),
                  ),
                ],
              ),
      ),
    );
  }
}

class _ErrorBody extends StatelessWidget {
  const _ErrorBody({required this.message, required this.onRetry});

  final String message;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(message, textAlign: TextAlign.center),
            const SizedBox(height: 12),
            OutlinedButton(
              onPressed: onRetry,
              child: Text(UiText.t(context, 'Coba lagi')),
            ),
          ],
        ),
      ),
    );
  }
}
