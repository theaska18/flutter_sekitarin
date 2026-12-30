import 'dart:async';

import 'package:fluent_ui/fluent_ui.dart';
import 'package:image_picker/image_picker.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../config.dart';
import '../../l10n/ui_text.dart';
import '../../state/auth_store.dart';
import '../common.dart';
import '../widgets/local_image.dart';
import 'identity_verification_screen.dart';
import '../theme.dart';
import '../widgets/fluent/app_scaffold.dart';
import '../widgets/fluent/app_dialogs.dart';
import '../widgets/fluent/app_messenger.dart';

/// Driver/courier business verification.
///
/// The owner must already have an approved personal identity. The submission
/// contains the vehicle registration (STNK), a photo of the vehicle with the
/// plate visible, and a selfie with the vehicle. The registered plate must be
/// the same as the account plate, and the AI compares the face with the
/// verified identity before an admin approves.
class BusinessVerificationScreen extends StatefulWidget {
  const BusinessVerificationScreen({super.key, required this.accountId});

  final int accountId;

  @override
  State<BusinessVerificationScreen> createState() =>
      _BusinessVerificationScreenState();
}

class _BusinessVerificationScreenState
    extends State<BusinessVerificationScreen> {
  final _picker = ImagePicker();

  bool _loading = true;
  bool _submitting = false;
  bool _consent = false;
  String _policyVersion = '';
  String? _error;
  Map<String, dynamic>? _account;
  String? _identityStatus;
  XFile? _stnkFile;
  XFile? _vehicleFile;
  XFile? _selfieFile;
  Timer? _poll;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _poll?.cancel();
    super.dispose();
  }

  /// While the AI/admin reviews, refresh every 8 s so a rejection (and the
  /// reason) shows up without leaving the screen.
  void _schedulePoll() {
    _poll?.cancel();
    if (!mounted) return;
    if ('${_account?['business_verify_status'] ?? 'none'}' != 'pending') return;
    var tries = 0;
    _poll = Timer.periodic(const Duration(seconds: 8), (timer) async {
      tries++;
      if (!mounted || tries > 8) {
        timer.cancel();
        return;
      }
      await _load(silent: true);
    });
  }

  String _t(String text) => UiText.t(context, text);

  Future<void> _load({bool silent = false}) async {
    if (!silent) {
      setState(() {
        _loading = true;
        _error = null;
      });
    }
    final api = context.read<AuthStore>().api;
    try {
      final accountData = await api.get('accounts/${widget.accountId}');
      Map<String, dynamic>? identity;
      try {
        identity = await api.get('me/verification');
      } catch (_) {}
      if (!mounted) return;
      setState(() {
        _account = accountData['account'] is Map
            ? Map<String, dynamic>.from(accountData['account'] as Map)
            : <String, dynamic>{};
        _identityStatus = identity == null
            ? null
            : '${(identity['verification'] is Map ? identity['verification']['identity_status'] : identity['identity_status']) ?? ''}';
        _policyVersion = identity == null
            ? ''
            : '${identity['policy_version'] ?? ''}';
      });
    } catch (error) {
      if (mounted) {
        setState(() => _error = _t('Gagal memuat data verifikasi bisnis.'));
      }
    } finally {
      if (mounted) setState(() => _loading = false);
      _schedulePoll();
    }
  }

  Future<void> _pickPhoto(String field) async {
    final source = await showAppSheet(
      context: context,
      builder: (sheetContext) => SafeArea(
        top: false,
        bottom: false,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(FluentIcons.camera),
              title: Text(UiText.t(sheetContext, 'Ambil foto')),
              onPressed: () =>
                  Navigator.of(sheetContext).pop(ImageSource.camera),
            ),
            ListTile(
              leading: const Icon(FluentIcons.picture_library),
              title: Text(UiText.t(sheetContext, 'Pilih dari galeri')),
              onPressed: () =>
                  Navigator.of(sheetContext).pop(ImageSource.gallery),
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
      switch (field) {
        case 'stnk':
          _stnkFile = file;
          break;
        case 'vehicle':
          _vehicleFile = file;
          break;
        default:
          _selfieFile = file;
      }
    });
  }

  Future<void> _openIdentityVerification() async {
    await Navigator.of(context).push<void>(
      FluentPageRoute(builder: (_) => const IdentityVerificationScreen()),
    );
    if (!mounted) return;
    await context.read<AuthStore>().refresh();
    await _load();
  }

  Future<void> _submit() async {
    final plate = '${_account?['vehicle_plate'] ?? ''}'.trim();
    if (plate.isEmpty) {
      showErrorSnack(
        context,
        _t('Isi plat nomor di pengaturan akun sebelum mengirim verifikasi.'),
      );
      return;
    }
    if (_stnkFile == null) {
      showErrorSnack(context, _t('Foto STNK wajib diunggah.'));
      return;
    }
    if (_vehicleFile == null) {
      showErrorSnack(context, _t('Foto kendaraan wajib diunggah.'));
      return;
    }
    if (_selfieFile == null) {
      showErrorSnack(context, _t('Selfie dengan kendaraan wajib diunggah.'));
      return;
    }
    if (!_consent) {
      showErrorSnack(context, _t('Persetujuan wajib dicentang.'));
      return;
    }
    setState(() => _submitting = true);
    final api = context.read<AuthStore>().api;
    try {
      final stnk = await api.uploadBytes(
        'media',
        bytes: await _stnkFile!.readAsBytes(),
        filename: _stnkFile!.name,
        purpose: 'document',
      );
      final vehicle = await api.uploadBytes(
        'media',
        bytes: await _vehicleFile!.readAsBytes(),
        filename: _vehicleFile!.name,
        purpose: 'document',
      );
      final selfie = await api.uploadBytes(
        'media',
        bytes: await _selfieFile!.readAsBytes(),
        filename: _selfieFile!.name,
        purpose: 'document',
      );
      int mediaId(Map<String, dynamic> response) {
        final media = response['media'];
        return media is Map ? (media['media_id'] as num?)?.toInt() ?? 0 : 0;
      }

      await api.post('accounts/${widget.accountId}/business-verification', {
        'vehicle_plate': plate,
        'stnk_media_id': mediaId(stnk),
        'vehicle_photo_media_id': mediaId(vehicle),
        'vehicle_selfie_media_id': mediaId(selfie),
        'consent': true,
        if (_policyVersion.isNotEmpty) 'policy_version': _policyVersion,
      });
      if (!mounted) return;
      showAppToast(
        context,
        _t('Pengajuan verifikasi bisnis terkirim. Mohon tunggu peninjauan.'),
      );
      setState(() {
        _stnkFile = null;
        _vehicleFile = null;
        _selfieFile = null;
        _consent = false;
      });
      await context.read<AuthStore>().refresh();
      await _load();
    } catch (error) {
      if (mounted) showErrorSnack(context, error);
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final scheme = _schemeOf(context);
    return AppScaffold(
      appBar: AppBar(
        leading: IconButton(
          iconButtonMode: IconButtonMode.small,
          icon: const Icon(FluentIcons.back),
          onPressed: () => Navigator.of(context).maybePop(),
        ),

        title: Text(_t('Verifikasi bisnis')),
      ),
      body: _loading
          ? const Center(child: ProgressRing())
          : ListView(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 28),
              children: [
                if (_error != null) ...[
                  Card(
                    margin: EdgeInsets.zero,
                    padding: EdgeInsets.zero,
                    backgroundColor: scheme.errorContainer,
                    child: ListTile(
                      leading: Icon(
                        FluentIcons.error,
                        color: scheme.onErrorContainer,
                      ),
                      title: Text(_error!),
                      trailing: Button(
                        onPressed: _load,
                        child: Text(_t('Coba lagi')),
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),
                ],
                if (_identityStatus != 'verified')
                  _IdentityRequired(onStart: _openIdentityVerification)
                else
                  ..._content(scheme),
              ],
            ),
    );
  }

  List<Widget> _content(_LocalScheme scheme) {
    final account = _account ?? <String, dynamic>{};
    final status = '${account['business_verify_status'] ?? 'none'}';
    final approved = status == 'approved' || account['verified'] == true;
    final pending = status == 'pending';
    final rejected = status == 'rejected';
    final plate = '${account['vehicle_plate'] ?? ''}'.trim();
    final note = '${account['business_verify_note'] ?? ''}'.trim();
    final aiReason = '${account['business_ai_reason'] ?? ''}'.trim();
    return [
      Card(
        margin: EdgeInsets.zero,
        padding: EdgeInsets.zero,
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Row(
            children: [
              Icon(
                approved
                    ? FluentIcons.verified_brand
                    : pending
                    ? FluentIcons.timer
                    : rejected
                    ? FluentIcons.error
                    : FluentIcons.shield,
                color: approved
                    ? context.sekitar.success
                    : pending
                    ? context.sekitar.warning
                    : rejected
                    ? scheme.error
                    : scheme.onSurfaceVariant,
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      approved
                          ? _t('Akun bisnis terverifikasi')
                          : pending
                          ? _t('Menunggu peninjauan')
                          : rejected
                          ? _t('Verifikasi ditolak')
                          : _t('Belum diajukan'),
                      style: const TextStyle(fontWeight: FontWeight.w700),
                    ),
                    if (plate.isNotEmpty)
                      Text(
                        '${_t('Plat nomor')}: $plate',
                        style: TextStyle(
                          fontSize: 12,
                          color: scheme.onSurfaceVariant,
                        ),
                      ),
                    if (rejected && note.isNotEmpty)
                      Padding(
                        padding: const EdgeInsets.only(top: 4),
                        child: Text(
                          note,
                          style: TextStyle(fontSize: 12, color: scheme.error),
                        ),
                      ),
                    if (!approved && aiReason.isNotEmpty)
                      Padding(
                        padding: const EdgeInsets.only(top: 4),
                        child: Text(
                          aiReason,
                          style: TextStyle(
                            fontSize: 12,
                            color: scheme.onSurfaceVariant,
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
      const SizedBox(height: 10),
      if (approved)
        Card(
          child: ListTile(
            leading: Icon(FluentIcons.completed_solid, color: context.sekitar.success),
            title: Text(_t('Akun bisnis terverifikasi')),
            subtitle: Text(
              _t('Dokumen dan wajah sudah cocok. Badge hijau aktif.'),
            ),
          ),
        )
      else if (pending)
        Card(
          child: ListTile(
            leading: const Icon(FluentIcons.clock),
            title: Text(_t('Pengajuan sedang ditinjau')),
            subtitle: Text(
              _t('AI memeriksa dokumen dan wajah; admin dapat meninjau ulang.'),
            ),
          ),
        )
      else ...[
        if (plate.isEmpty)
          Card(
            backgroundColor: context.sekitar.warningContainer,
            child: ListTile(
              leading: const Icon(FluentIcons.car),
              title: Text(_t('Plat nomor belum diisi')),
              subtitle: Text(
                _t('Isi plat nomor di pengaturan akun bisnis terlebih dahulu.'),
              ),
            ),
          )
        else
          Padding(
            padding: const EdgeInsets.only(left: 4, bottom: 8),
            child: Text(
              '${_t('Plat nomor')}: $plate',
              style: const TextStyle(fontWeight: FontWeight.w600),
            ),
          ),
        _PhotoField(
          label: _t('Foto STNK'),
          hint: _t('Seluruh halaman STNK terlihat jelas'),
          path: _stnkFile?.path,
          onPick: () => _pickPhoto('stnk'),
        ),
        const SizedBox(height: 10),
        _PhotoField(
          label: _t('Foto kendaraan (plat terlihat)'),
          hint: _t('Ambil dari depan, plat nomor terbaca'),
          path: _vehicleFile?.path,
          onPick: () => _pickPhoto('vehicle'),
        ),
        const SizedBox(height: 10),
        _PhotoField(
          label: _t('Selfie dengan kendaraan'),
          hint: _t('Wajah harus sama dengan verifikasi identitas'),
          path: _selfieFile?.path,
          onPick: () => _pickPhoto('selfie'),
        ),
        const SizedBox(height: 8),
        Card(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    SizedBox(
                      width: 32,
                      height: 32,
                      child: Checkbox(
                        checked: _consent,
                        onChanged: _submitting
                            ? null
                            : (value) =>
                                  setState(() => _consent = value ?? false),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        _t(
                          'Saya menyetujui pemrosesan dokumen identitas dan kendaraan saya untuk verifikasi sesuai kebijakan privasi.',
                        ),
                        style: TextStyle(
                          fontSize: 12.5,
                          height: 1.4,
                          color: scheme.onSurfaceVariant,
                        ),
                      ),
                    ),
                  ],
                ),
                Align(
                  alignment: AlignmentDirectional.centerStart,
                  child: Button(
                    onPressed: () => launchUrl(
                      Uri.parse(AppConfig.privacyUrl),
                      mode: LaunchMode.externalApplication,
                    ),
                    child: Text(
                      _t('Buka kebijakan privasi'),
                      style: const TextStyle(fontSize: 12),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 12),
        FilledButton(
          onPressed: _submitting || !_consent ? null : _submit,
          child: _submitting
              ? const SizedBox(
                  width: 18,
                  height: 18,
                  child: ProgressRing(strokeWidth: 2),
                )
              : Text(_t('Kirim verifikasi')),
        ),
        const SizedBox(height: 10),
        Text(
          _t(
            'Dokumen diperiksa AI lalu dapat ditinjau admin. Pastikan STNK dan kendaraan milik Anda.',
          ),
          style: TextStyle(fontSize: 12, color: scheme.onSurfaceVariant),
        ),
      ],
    ];
  }
}

class _IdentityRequired extends StatelessWidget {
  const _IdentityRequired({required this.onStart});

  final VoidCallback onStart;

  @override
  Widget build(BuildContext context) {
    final scheme = _schemeOf(context);
    return Card(
      backgroundColor: scheme.surfaceContainerHighest,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Icon(FluentIcons.contact_card),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    UiText.t(context, 'Verifikasi identitas pribadi dahulu'),
                    style: const TextStyle(fontWeight: FontWeight.w700),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Text(
              UiText.t(
                context,
                'Verifikasi bisnis memerlukan identitas pribadi yang sudah disetujui, agar wajah pada selfie kendaraan dapat dicocokkan.',
              ),
              style: TextStyle(fontSize: 13, color: scheme.onSurfaceVariant),
            ),
            const SizedBox(height: 12),
            Button(
              onPressed: onStart,
              child: Text(UiText.t(context, 'Buka verifikasi identitas')),
            ),
          ],
        ),
      ),
    );
  }
}

class _PhotoField extends StatelessWidget {
  const _PhotoField({
    required this.label,
    required this.hint,
    required this.path,
    required this.onPick,
  });

  final String label;
  final String hint;
  final String? path;
  final VoidCallback onPick;

  @override
  Widget build(BuildContext context) {
    final scheme = _schemeOf(context);
    return Card(
      child: GestureDetector(
        onTap: onPick,
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Row(
            children: [
              ClipRRect(
                borderRadius: BorderRadius.circular(8),
                child: SizedBox(
                  width: 72,
                  height: 72,
                  child: path == null
                      ? Container(
                          color: scheme.surfaceContainerHighest,
                          child: Icon(
                            FluentIcons.photo2_add,
                            color: scheme.onSurfaceVariant,
                          ),
                        )
                      : LocalImage(path!, fit: BoxFit.cover),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      label,
                      style: const TextStyle(fontWeight: FontWeight.w600),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      hint,
                      style: TextStyle(
                        fontSize: 12,
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      UiText.t(context, path == null ? 'Unggah' : 'Ganti foto'),
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                        color: scheme.primary,
                      ),
                    ),
                  ],
                ),
              ),
              const Icon(FluentIcons.chevron_right),
            ],
          ),
        ),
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
