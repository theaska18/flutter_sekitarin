// ignore_for_file: unused_element_parameter

import 'package:fluent_ui/fluent_ui.dart';
import 'package:image_picker/image_picker.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../config.dart';

import '../../l10n/ui_text.dart';
import '../../state/auth_store.dart';
import '../common.dart';
import '../widgets/local_image.dart';
import '../widgets/app_dialog.dart';
import '../theme.dart';
import '../widgets/fluent/app_scaffold.dart';
import '../widgets/fluent/app_dialogs.dart';
import '../widgets/fluent/app_messenger.dart';
import 'package:flutter/services.dart';

/// Identity verification: a person verifies once with an identity card or
/// driver's license and a selfie holding it. Approval verifies every account
/// they own (personal + business).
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
  XFile? _ktpFile;
  XFile? _selfieFile;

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
        _status = data is Map
            ? Map<String, dynamic>.from(data)
            : <String, dynamic>{};
      });
    } catch (error) {
      if (mounted) {
        setState(
          () => _error = UiText.t(context, 'Gagal memuat status verifikasi.'),
        );
      }
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _pickPhoto({required bool selfie}) async {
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
      if (selfie) {
        _selfieFile = file;
      } else {
        _ktpFile = file;
      }
    });
  }

  Future<void> _submit() async {
    final l10nNik = _documentType == 'sim'
        ? UiText.t(context, 'Nomor SIM harus terdiri dari 8–20 angka.')
        : UiText.t(context, 'Nomor identitas harus terdiri dari 16 angka.');
    final name = _name.text.trim();
    if (name.length < 2) {
      showErrorSnack(
        context,
        UiText.t(context, 'Nama sesuai dokumen wajib diisi.'),
      );
      return;
    }
    if (!(_documentType == 'sim'
        ? RegExp(r'^\d{8,20}$').hasMatch(_nik.text.trim())
        : RegExp(r'^\d{16}$').hasMatch(_nik.text.trim()))) {
      showErrorSnack(context, l10nNik);
      return;
    }
    if (_ktpFile == null) {
      showErrorSnack(
        context,
        UiText.t(context, 'Foto dokumen identitas wajib diunggah.'),
      );
      return;
    }
    if (_selfieFile == null) {
      showErrorSnack(
        context,
        UiText.t(context, 'Selfie memegang dokumen identitas wajib diunggah.'),
      );
      return;
    }
    if (!_consent) {
      showErrorSnack(
        context,
        UiText.t(context, 'Persetujuan wajib dicentang.'),
      );
      return;
    }
    setState(() => _submitting = true);
    final api = context.read<AuthStore>().api;
    try {
      final ktp = await api.uploadBytes(
        'media',
        bytes: await _ktpFile!.readAsBytes(),
        filename: _ktpFile!.name,
        purpose: 'document',
      );
      final selfie = await api.uploadBytes(
        'media',
        bytes: await _selfieFile!.readAsBytes(),
        filename: _selfieFile!.name,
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
          : UiText.t(context, 'Pengajuan terkirim. Mohon tunggu peninjauan.');
      showAppToast(context, message);
      await context.read<AuthStore>().refresh();
      if (!mounted) return;
      setState(() {
        _ktpFile = null;
        _selfieFile = null;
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
    final confirmed = await showAppDialog(
      context: context,
      builder: (dialogContext) => AppAlertDialog(
        title: Text(UiText.t(dialogContext, 'Tarik persetujuan & hapus data')),
        content: Text(
          UiText.t(
            dialogContext,
            'Semua foto dokumen identitas dan selfie Anda akan dihapus, badge verifikasi dicabut, dan data identitas tidak disimpan lagi. Lanjutkan?',
          ),
        ),
        actions: [
          Button(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: Text(UiText.t(dialogContext, 'Batal')),
          ),
          AppDangerButton(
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
        query: {'policy_version': '${_status?['policy_version'] ?? ''}'},
      );
      if (!mounted) return;
      showAppToast(context, UiText.t(context, 'Data verifikasi dihapus.'));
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
    final initial = _birthDate ?? DateTime(now.year - 25, 1, 1);
    final picked = await showAppDialog<DateTime>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (ctx, setDialogState) {
          var value = initial;
          return AppAlertDialog(
            title: Text(UiText.t(ctx, 'Tanggal lahir')),
            content: DatePicker(
              selected: value,
              startDate: DateTime(1900),
              endDate: now,
              onChanged: (date) => setDialogState(() => value = date),
            ),
            actions: [
              Button(
                onPressed: () => Navigator.of(ctx).pop(),
                child: Text(UiText.t(ctx, 'Batal')),
              ),
              FilledButton(
                onPressed: () => Navigator.of(ctx).pop(value),
                child: Text(UiText.t(ctx, 'Simpan')),
              ),
            ],
          );
        },
      ),
    );
    if (picked != null && mounted) setState(() => _birthDate = picked);
  }

  @override
  Widget build(BuildContext context) {
    final theme = FluentTheme.of(context);
    final muted = theme.resources.textFillColorSecondary;
    final status = '${_status?['identity_status'] ?? 'none'}';
    final verified = status == 'verified' || _status?['verified'] == true;
    final pending = status == 'pending';
    final rejected = status == 'rejected';
    final canSubmit = _status?['can_submit'] == true;
    final attempts = _status?['attempts'] ?? 0;
    final last = _status?['last_submission'];
    final rejectReason = last is Map ? '${last['reject_reason'] ?? ''}' : '';
    final showForm = !verified && canSubmit;

    return AppScaffold(
      appBar: AppBar(
        leading: IconButton(
          iconButtonMode: IconButtonMode.small,
          icon: const Icon(FluentIcons.back),
          onPressed: () => Navigator.of(context).maybePop(),
        ),
        title: Text(UiText.t(context, 'Verifikasi identitas')),
      ),
      body: _loading
          ? const Center(child: ProgressRing())
          : _error != null
              ? _ErrorBody(message: _error!, onRetry: _load)
              : LayoutBuilder(
                  builder: (context, constraints) {
                    final landscape = constraints.maxWidth >= 640 &&
                        constraints.maxWidth > constraints.maxHeight;
                    final compact = landscape && showForm;
                    final bottomPad =
                        24 + MediaQuery.viewPaddingOf(context).bottom;

                    final statusWidget = verified
                        ? _StatusCard(
                            color: context.sekitar.success,
                            icon: FluentIcons.verified_brand,
                            title: UiText.t(context, 'Identitas terverifikasi'),
                            body: UiText.t(
                              context,
                              'Semua akun Anda kini menampilkan badge hijau terverifikasi.',
                            ),
                          )
                        : pending
                            ? _StatusCard(
                                color: context.sekitar.warning,
                                icon: FluentIcons.timer,
                                title: UiText.t(context, 'Menunggu peninjauan'),
                                body: UiText.t(
                                  context,
                                  'Pengajuan Anda sedang ditinjau admin. Kami akan mengabari hasilnya.',
                                ),
                              )
                            : rejected
                                ? Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.stretch,
                                    children: [
                                      _StatusCard(
                                        color: context.sekitar.danger,
                                        icon: FluentIcons.error,
                                        title: UiText.t(
                                            context, 'Pengajuan ditolak'),
                                        body: rejectReason.isNotEmpty
                                            ? UiText.t(context, 'Alasan: {0}',
                                                [rejectReason])
                                            : UiText.t(
                                                context,
                                                'Pengajuan Anda sedang ditinjau admin. Kami akan mengabari hasilnya.',
                                              ),
                                      ),
                                      const SizedBox(height: 6),
                                      Text(
                                        canSubmit
                                            ? UiText.t(context, 'Ajukan ulang')
                                            : UiText.t(
                                                context,
                                                'Anda dapat mengajukan ulang setelah 24 jam.',
                                              ),
                                        style: TextStyle(
                                          fontSize: 11.5,
                                          color: muted,
                                        ),
                                      ),
                                    ],
                                  )
                                : _StatusCard(
                                    color: theme.accentColor.normal,
                                    icon: FluentIcons.shield,
                                    title: UiText.t(context, 'Belum terverifikasi'),
                                    body: UiText.t(
                                      context,
                                      'Verifikasi menaikkan kepercayaan: badge hijau tampil di peta, profil, dan chat.',
                                    ),
                                  );

                    final overview = <Widget>[
                      statusWidget,
                      const SizedBox(height: 6),
                      Text(
                        UiText.t(
                          context,
                          'Verifikasi cukup sekali; semua akun bisnis Anda ikut terverifikasi.',
                        ),
                        style: TextStyle(
                          fontSize: 11.5,
                          height: 1.35,
                          color: muted,
                        ),
                      ),
                      if (!verified) ...[
                        const SizedBox(height: 10),
                        Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Expanded(
                              child: _StepTile(
                                number: '1',
                                label: UiText.t(
                                    context, 'Foto dokumen identitas'),
                              ),
                            ),
                            const SizedBox(width: 6),
                            Expanded(
                              child: _StepTile(
                                number: '2',
                                label: UiText.t(context,
                                    'Selfie memegang dokumen identitas'),
                              ),
                            ),
                            const SizedBox(width: 6),
                            Expanded(
                              child: _StepTile(
                                number: '3',
                                label: UiText.t(context, 'Menunggu peninjauan'),
                              ),
                            ),
                          ],
                        ),
                      ],
                    ];

                    final withdrawWidget = status != 'none'
                        ? SizedBox(
                            height: 36,
                            child: Align(
                              alignment: Alignment.centerLeft,
                              child: Button(
                                onPressed: _submitting ? null : _withdraw,
                                style: ButtonStyle(
                                  foregroundColor: WidgetStatePropertyAll(
                                    context.sekitar.danger,
                                  ),
                                  backgroundColor:
                                      const WidgetStatePropertyAll(
                                          Colors.transparent),
                                  padding: const WidgetStatePropertyAll(
                                    EdgeInsets.symmetric(horizontal: 8),
                                  ),
                                  shape: WidgetStatePropertyAll(
                                    RoundedRectangleBorder(
                                      borderRadius: BorderRadius.circular(6),
                                      side: BorderSide(
                                        color: context.sekitar.danger
                                            .withValues(alpha: 0.35),
                                      ),
                                    ),
                                  ),
                                ),
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    const Icon(FluentIcons.delete, size: 15),
                                    const SizedBox(width: 5),
                                    Text(
                                      UiText.t(context,
                                          'Tarik persetujuan & hapus data'),
                                      style: const TextStyle(
                                        fontSize: 11.5,
                                        fontWeight: FontWeight.w600,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          )
                        : null;

                    final privacyLink = SizedBox(
                      height: 32,
                      child: Button(
                        onPressed: _openPrivacyPolicy,
                        style: ButtonStyle(
                          backgroundColor:
                              const WidgetStatePropertyAll(Colors.transparent),
                          foregroundColor: WidgetStatePropertyAll(
                            theme.accentColor.normal,
                          ),
                          padding: const WidgetStatePropertyAll(
                            EdgeInsets.symmetric(horizontal: 6),
                          ),
                          shape: WidgetStatePropertyAll(
                            RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(6),
                              side: BorderSide.none,
                            ),
                          ),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const Icon(FluentIcons.shield, size: 14),
                            const SizedBox(width: 5),
                            Text(
                              UiText.t(context, 'Buka kebijakan privasi'),
                              style: const TextStyle(
                                fontSize: 11.5,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ],
                        ),
                      ),
                    );

                    Widget buildFormCard() {
                      final documentSelector = Row(
                        children: [
                          Expanded(
                            child: ToggleButton(
                              checked: _documentType == 'ktp',
                              onChanged: (_) => setState(() {
                                _documentType = 'ktp';
                                _nik.clear();
                              }),
                              child: Text(
                                UiText.t(context, 'Kartu identitas'),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                          ),
                          const SizedBox(width: 6),
                          Expanded(
                            child: ToggleButton(
                              checked: _documentType == 'sim',
                              onChanged: (_) => setState(() {
                                _documentType = 'sim';
                                _nik.clear();
                              }),
                              child: Text(
                                UiText.t(context, 'Surat izin mengemudi'),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                          ),
                        ],
                      );
                      final nameField = _TField(
                        controller: _name,
                        textCapitalization: TextCapitalization.words,
                        prefixIcon: const Padding(
                          padding:
                              EdgeInsetsDirectional.only(start: 10, end: 6),
                          child: Icon(FluentIcons.contact, size: 18),
                        ),
                        label: UiText.t(context, 'Nama sesuai dokumen'),
                      );
                      final nikField = _TField(
                        controller: _nik,
                        maxLength: _documentType == 'sim' ? 20 : 16,
                        keyboardType: TextInputType.number,
                        prefixIcon: const Padding(
                          padding:
                              EdgeInsetsDirectional.only(start: 10, end: 6),
                          child: Icon(FluentIcons.document, size: 18),
                        ),
                        label: _documentType == 'sim'
                            ? UiText.t(context, 'Nomor SIM')
                            : UiText.t(context, 'Nomor identitas'),
                      );
                      final birthdayButton = SizedBox(
                        height: 38,
                        child: OutlinedButton(
                          onPressed: _pickBirthDate,
                          style: ButtonStyle(
                            padding: const WidgetStatePropertyAll(
                              EdgeInsets.symmetric(horizontal: 10),
                            ),
                            shape: WidgetStatePropertyAll(
                              RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(8),
                              ),
                            ),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              const Icon(FluentIcons.birthday_cake, size: 16),
                              const SizedBox(width: 6),
                              Text(
                                _birthDate == null
                                    ? UiText.t(context, 'Tanggal lahir')
                                    : '${_birthDate!.day}/${_birthDate!.month}/${_birthDate!.year}',
                                style: const TextStyle(fontSize: 12),
                              ),
                              const SizedBox(width: 4),
                              const Icon(FluentIcons.chevron_down, size: 13),
                            ],
                          ),
                        ),
                      );
                      final photosRow = Row(
                        children: [
                          Expanded(
                            child: _PhotoField(
                              label:
                                  UiText.t(context, 'Foto dokumen identitas'),
                              path: _ktpFile?.path,
                              height: compact ? 100 : 124,
                              onTap: () => _pickPhoto(selfie: false),
                              replaceLabel: UiText.t(context, 'Ganti foto'),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: _PhotoField(
                              label: UiText.t(context,
                                  'Selfie memegang dokumen identitas'),
                              path: _selfieFile?.path,
                              height: compact ? 100 : 124,
                              onTap: () => _pickPhoto(selfie: true),
                              replaceLabel: UiText.t(context, 'Ganti foto'),
                            ),
                          ),
                        ],
                      );
                      final consentRow = Row(
                        crossAxisAlignment: CrossAxisAlignment.center,
                        children: [
                          SizedBox(
                            width: 24,
                            height: 24,
                            child: Checkbox(
                              checked: _consent,
                              onChanged: (value) =>
                                  setState(() => _consent = value ?? false),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: GestureDetector(
                              onTap: () =>
                                  setState(() => _consent = !_consent),
                              child: Text(
                                UiText.t(
                                  context,
                                  'Saya menyetujui pemrosesan data identitas saya untuk verifikasi sesuai kebijakan privasi.',
                                ),
                                style: const TextStyle(
                                  fontSize: 11.5,
                                  height: 1.3,
                                ),
                              ),
                            ),
                          ),
                        ],
                      );
                      return Container(
                        padding: const EdgeInsets.fromLTRB(12, 10, 12, 12),
                        decoration: BoxDecoration(
                          color: _cardSurface(theme),
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(
                            color: theme.resources.dividerStrokeColorDefault,
                          ),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            documentSelector,
                            const SizedBox(height: 10),
                            if (compact)
                              Row(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Expanded(child: nameField),
                                  const SizedBox(width: 8),
                                  Expanded(child: nikField),
                                ],
                              )
                            else ...[
                              nameField,
                              const SizedBox(height: 10),
                              nikField,
                            ],
                            const SizedBox(height: 10),
                            Align(
                              alignment: Alignment.centerLeft,
                              child: birthdayButton,
                            ),
                            const SizedBox(height: 10),
                            photosRow,
                            const SizedBox(height: 10),
                            consentRow,
                            const SizedBox(height: 6),
                            Text(
                              UiText.t(
                                context,
                                'Dokumen Anda hanya dilihat admin dan tidak dibagikan ke pengguna lain.',
                              ),
                              style: TextStyle(
                                fontSize: 11,
                                height: 1.3,
                                color: muted,
                              ),
                            ),
                            Align(
                              alignment: Alignment.centerLeft,
                              child: privacyLink,
                            ),
                            const SizedBox(height: 6),
                            SizedBox(
                              height: 44,
                              child: FilledButton(
                                onPressed: _submitting ? null : _submit,
                                child: _submitting
                                    ? const SizedBox(
                                        width: 18,
                                        height: 18,
                                        child: ProgressRing(strokeWidth: 2),
                                      )
                                    : Text(
                                        UiText.t(context, 'Kirim pengajuan')),
                              ),
                            ),
                            if (attempts >= 3 && !verified) ...[
                              const SizedBox(height: 8),
                              Text(
                                UiText.t(
                                  context,
                                  'Batas percobaan tercapai. Hubungi dukungan.',
                                ),
                                style: TextStyle(
                                  color: context.sekitar.danger,
                                  fontSize: 11.5,
                                ),
                              ),
                            ],
                          ],
                        ),
                      );
                    }

                    if (compact) {
                      return ListView(
                        padding: EdgeInsets.fromLTRB(12, 8, 12, bottomPad),
                        children: [
                          Center(
                            child: ConstrainedBox(
                              constraints:
                                  const BoxConstraints(maxWidth: 1000),
                              child: Row(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Expanded(
                                    flex: 5,
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.stretch,
                                      children: [
                                        ...overview,
                                        if (withdrawWidget != null) ...[
                                          const SizedBox(height: 8),
                                          withdrawWidget,
                                        ],
                                      ],
                                    ),
                                  ),
                                  const SizedBox(width: 12),
                                  Expanded(
                                    flex: 6,
                                    child: buildFormCard(),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ],
                      );
                    }

                    final content = <Widget>[
                      ...overview,
                      if (showForm) ...[
                        const SizedBox(height: 12),
                        buildFormCard(),
                      ],
                      if (withdrawWidget != null) ...[
                        const SizedBox(height: 10),
                        withdrawWidget,
                      ],
                      if (verified) ...[
                        const SizedBox(height: 4),
                        Align(
                          alignment: Alignment.centerLeft,
                          child: privacyLink,
                        ),
                      ],
                    ];
                    return ListView(
                      padding: EdgeInsets.fromLTRB(14, 10, 14, bottomPad),
                      children: [
                        Center(
                          child: ConstrainedBox(
                            constraints: const BoxConstraints(maxWidth: 720),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: content,
                            ),
                          ),
                        ),
                      ],
                    );
                  },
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
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 8),
      decoration: BoxDecoration(
        color: _cardSurface(FluentTheme.of(context)),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Column(
        children: [
          Container(
            width: 20,
            height: 20,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: context.sekitar.success,
              shape: BoxShape.circle,
            ),
            child: Text(
              number,
              style: TextStyle(
                color: context.sekitar.success.basedOnLuminance(),
                fontSize: 10,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
          const SizedBox(height: 5),
          Text(
            label,
            textAlign: TextAlign.center,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(fontSize: 10, height: 1.2),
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
    final theme = FluentTheme.of(context);
    final dark = theme.brightness == Brightness.dark;
    return Container(
      padding: const EdgeInsets.fromLTRB(10, 8, 10, 8),
      decoration: BoxDecoration(
        color: Color.alphaBlend(
          color.withValues(alpha: dark ? 0.18 : 0.10),
          _cardSurface(theme),
        ),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: color.withValues(alpha: 0.35)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, color: color, size: 20),
          const SizedBox(width: 8),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                    color: color,
                  ),
                ),
                const SizedBox(height: 2),
                Text(body,
                    style: const TextStyle(fontSize: 11.5, height: 1.3)),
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
    this.height = 124,
  });

  final String label;
  final String? path;
  final VoidCallback onTap;
  final String replaceLabel;
  final double height;

  @override
  Widget build(BuildContext context) {
    final theme = FluentTheme.of(context);
    final accent = theme.accentColor.normal;
    return Semantics(
      button: true,
      label: label,
      child: GestureDetector(
        onTap: onTap,
        child: Container(
          height: height,
          decoration: BoxDecoration(
            color: _cardSurface(theme),
            borderRadius: BorderRadius.circular(8),
            border: Border.all(
              color: theme.resources.dividerStrokeColorDefault,
            ),
          ),
          clipBehavior: Clip.antiAlias,
          child: path == null
              ? Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Container(
                      width: 32,
                      height: 32,
                      decoration: BoxDecoration(
                        color: accent.withValues(alpha: 0.12),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Icon(FluentIcons.photo2_add,
                          size: 18, color: accent),
                    ),
                    const SizedBox(height: 6),
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 6),
                      child: Text(
                        label,
                        textAlign: TextAlign.center,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w600,
                          height: 1.2,
                        ),
                      ),
                    ),
                  ],
                )
              : Stack(
                  fit: StackFit.expand,
                  children: [
                    LocalImage(path!, fit: BoxFit.cover),
                    Positioned(
                      left: 0,
                      right: 0,
                      bottom: 0,
                      child: Container(
                        color: const Color(0x8A000000),
                        padding: const EdgeInsets.symmetric(vertical: 4),
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            const Icon(FluentIcons.edit,
                                size: 12, color: Color(0xFFFFFFFF)),
                            const SizedBox(width: 4),
                            Text(
                              replaceLabel,
                              style: const TextStyle(
                                color: Color(0xFFFFFFFF),
                                fontSize: 11,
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

Color _cardSurface(FluentThemeData theme) => Color.alphaBlend(
  theme.cardColor,
  theme.resources.solidBackgroundFillColorBase,
);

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
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
      style: (style ?? const TextStyle()).copyWith(fontSize: 14),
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
            style: const TextStyle(
              fontSize: 12.5,
              fontWeight: FontWeight.w600,
            ),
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
