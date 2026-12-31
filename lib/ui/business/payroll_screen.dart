import 'package:fluent_ui/fluent_ui.dart';
import 'package:provider/provider.dart';

import '../../l10n/ui_text.dart';
import '../../services/location_service.dart';
import '../../services/receipt_pdf.dart';
import '../../state/auth_store.dart';
import '../common.dart';
import '../fluent/theme.dart';
import '../widgets/app_dialog.dart';
import '../widgets/fluent/app_dialogs.dart';
import '../widgets/fluent/app_messenger.dart';
import '../widgets/fluent/app_scaffold.dart';
import 'business_ui.dart';

/// Staff payroll and geofenced attendance settings.
class PayrollScreen extends StatefulWidget {
  const PayrollScreen({
    super.key,
    required this.accountId,
    required this.accountName,
  });

  final int accountId;
  final String accountName;

  @override
  State<PayrollScreen> createState() => _PayrollScreenState();
}

class _PayrollScreenState extends State<PayrollScreen> {
  bool _loading = true;
  bool _busy = false;
  Object? _error;
  String _currency = 'IDR';
  Map<String, dynamic> _settings = {};
  List<Map<String, dynamic>> _payrolls = [];
  List<Map<String, dynamic>> _members = [];

  String _t(String text) => UiText.t(context, text);

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load({bool silent = false}) async {
    if (!silent && mounted) {
      setState(() {
        _loading = true;
        _error = null;
      });
    }
    try {
      final api = context.read<AuthStore>().api;
      final settings = await api.get(
        'accounts/${widget.accountId}/attendance-settings',
        accountId: '${widget.accountId}',
      );
      final payroll = await api.get(
        'accounts/${widget.accountId}/payroll',
        accountId: '${widget.accountId}',
      );
      List<Map<String, dynamic>> members = [];
      try {
        final mem = await api.get(
          'accounts/${widget.accountId}/members',
          accountId: '${widget.accountId}',
        );
        members = (mem['data'] as List? ?? [])
            .whereType<Map>()
            .map((e) => Map<String, dynamic>.from(e))
            .toList();
      } catch (_) {}
      if (!mounted) return;
      setState(() {
        _settings = Map<String, dynamic>.from(settings);
        _currency = '${payroll['currency'] ?? 'IDR'}';
        _payrolls = (payroll['data'] as List? ?? [])
            .whereType<Map>()
            .map((e) => Map<String, dynamic>.from(e))
            .toList();
        _members = members;
        _loading = false;
        _error = null;
      });
    } catch (error) {
      if (!mounted) return;
      if (silent) {
        showErrorSnack(context, error);
      } else {
        setState(() {
          _loading = false;
          _error = error;
        });
      }
    }
  }

  Widget _fieldLabel(BuildContext context, String text) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 4),
      child: Text(
        text,
        style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600),
      ),
    );
  }

  Widget _textField({
    required BuildContext context,
    required String label,
    required TextEditingController controller,
    TextInputType? keyboardType,
    String? placeholder,
    IconData? icon,
    String? suffixText,
    String? errorText,
    VoidCallback? onChanged,
  }) {
    final scheme = _Scheme(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        _fieldLabel(context, label),
        TextBox(
          controller: controller,
          keyboardType: keyboardType,
          placeholder: placeholder,
          style: const TextStyle(fontSize: 13),
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
          prefix: icon == null
              ? null
              : Padding(
                  padding: const EdgeInsetsDirectional.only(start: 10),
                  child: Icon(icon, size: 15),
                ),
          suffix: errorText != null
              ? Padding(
                  padding: const EdgeInsetsDirectional.only(end: 8),
                  child: Icon(
                    FluentIcons.error_badge,
                    size: 15,
                    color: scheme.error,
                  ),
                )
              : suffixText == null
                  ? null
                  : Padding(
                      padding: const EdgeInsetsDirectional.only(end: 10),
                      child: Text(
                        suffixText,
                        style: TextStyle(
                          fontSize: 12,
                          color: scheme.onSurfaceVariant,
                        ),
                      ),
                    ),
          onChanged: onChanged == null ? null : (_) => onChanged(),
        ),
        if (errorText != null)
          Padding(
            padding: const EdgeInsets.only(top: 3),
            child: Text(
              errorText,
              style: TextStyle(fontSize: 11, color: scheme.error),
            ),
          ),
      ],
    );
  }

  Widget _sheetHeader(
    BuildContext sheetContext, {
    required IconData icon,
    required String title,
    required VoidCallback onClose,
  }) {
    final scheme = _Scheme(sheetContext);
    return Row(
      children: [
        Container(
          width: 28,
          height: 28,
          decoration: BoxDecoration(
            color: Color.alphaBlend(
              scheme.primary.withValues(alpha: 0.12),
              scheme.surfaceContainerHigh,
            ),
            borderRadius: BorderRadius.circular(7),
          ),
          child: Icon(icon, size: 15, color: scheme.primary),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: Text(
            title,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(fontSize: 14.5, fontWeight: FontWeight.w800),
          ),
        ),
        IconButton(
          iconButtonMode: IconButtonMode.small,
          onPressed: onClose,
          icon: const Icon(FluentIcons.cancel, size: 17),
        ),
      ],
    );
  }

  Widget _sheetHandle(BuildContext sheetContext) {
    final scheme = _Scheme(sheetContext);
    return Padding(
      padding: const EdgeInsets.only(top: 6, bottom: 4),
      child: Center(
        child: Container(
          width: 36,
          height: 4,
          decoration: BoxDecoration(
            color: scheme.outlineVariant,
            borderRadius: BorderRadius.circular(2),
          ),
        ),
      ),
    );
  }

  Widget _sheetFooter(
    BuildContext sheetContext, {
    required VoidCallback onCancel,
    required VoidCallback onSave,
  }) {
    final scheme = _Scheme(sheetContext);
    return Container(
      padding: const EdgeInsets.fromLTRB(12, 8, 12, 10),
      decoration: BoxDecoration(
        border: Border(
          top: BorderSide(color: scheme.outlineVariant, width: 0.5),
        ),
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.end,
        children: [
          Button(
            onPressed: onCancel,
            child: Text(UiText.t(sheetContext, 'Batal')),
          ),
          const SizedBox(width: 8),
          FilledButton(
            onPressed: onSave,
            child: Text(UiText.t(sheetContext, 'Simpan')),
          ),
        ],
      ),
    );
  }

  Future<void> _settingsDialog() async {
    final lat = TextEditingController(
      text: _settings['lat'] is num ? '${_settings['lat']}' : '',
    );
    final lng = TextEditingController(
      text: _settings['lng'] is num ? '${_settings['lng']}' : '',
    );
    final radius = TextEditingController(
      text: '${_settings['radius_m'] ?? 150}',
    );
    var locating = false;
    String? coordError;
    final saved = await showAppSheet<bool>(
      context: context,
      isScrollControlled: true,
      maxWidth: 520,
      builder: (sheetContext) => StatefulBuilder(
        builder: (sheetContext, setSheetState) {
          final scheme = _Scheme(sheetContext);
          final media = MediaQuery.sizeOf(sheetContext);
          final insets = MediaQuery.viewInsetsOf(sheetContext).bottom;
          final available = media.height - insets - 12;
          final maxHeight = available < 180 ? 180.0 : available;
          return SafeArea(
            top: false,
            child: ConstrainedBox(
              constraints: BoxConstraints(maxHeight: maxHeight),
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    _sheetHandle(sheetContext),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(12, 0, 6, 6),
                      child: _sheetHeader(
                        sheetContext,
                        icon: FluentIcons.location,
                        title: _t('Pengaturan lokasi absen'),
                        onClose: () => Navigator.of(sheetContext).pop(false),
                      ),
                    ),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(12, 2, 12, 8),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          SizedBox(
                            height: 36,
                            child: Button(
                              onPressed: locating
                                  ? null
                                  : () async {
                                      setSheetState(() => locating = true);
                                      try {
                                        final sample =
                                            await LocationService.quick();
                                        if (sample != null) {
                                          setSheetState(() {
                                            lat.text = '${sample.latitude}';
                                            lng.text = '${sample.longitude}';
                                            coordError = null;
                                          });
                                        }
                                      } catch (_) {
                                      } finally {
                                        if (sheetContext.mounted) {
                                          setSheetState(() => locating = false);
                                        }
                                      }
                                    },
                              style: ButtonStyle(
                                padding: const WidgetStatePropertyAll(
                                  EdgeInsets.symmetric(horizontal: 9),
                                ),
                                backgroundColor: WidgetStatePropertyAll(
                                  Color.alphaBlend(
                                    scheme.primary.withValues(alpha: 0.1),
                                    scheme.surfaceContainerHigh,
                                  ),
                                ),
                                foregroundColor:
                                    WidgetStatePropertyAll(scheme.primary),
                                shape: WidgetStatePropertyAll(
                                  RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(7),
                                  ),
                                ),
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  if (locating)
                                    const SizedBox(
                                      width: 13,
                                      height: 13,
                                      child: ProgressRing(strokeWidth: 2),
                                    )
                                  else
                                    const Icon(
                                      FluentIcons.location_fill,
                                      size: 14,
                                    ),
                                  const SizedBox(width: 6),
                                  Text(
                                    _t('Gunakan lokasi saya'),
                                    style: const TextStyle(
                                      fontSize: 11.5,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                          const SizedBox(height: 8),
                          Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Expanded(
                                child: _textField(
                                  context: sheetContext,
                                  label: 'Latitude',
                                  controller: lat,
                                  icon: FluentIcons.location,
                                  keyboardType:
                                      const TextInputType.numberWithOptions(
                                    decimal: true,
                                    signed: true,
                                  ),
                                  errorText: coordError,
                                  onChanged: () {
                                    if (coordError != null) {
                                      setSheetState(() => coordError = null);
                                    }
                                  },
                                ),
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: _textField(
                                  context: sheetContext,
                                  label: 'Longitude',
                                  controller: lng,
                                  icon: FluentIcons.location,
                                  keyboardType:
                                      const TextInputType.numberWithOptions(
                                    decimal: true,
                                    signed: true,
                                  ),
                                  errorText: coordError,
                                  onChanged: () {
                                    if (coordError != null) {
                                      setSheetState(() => coordError = null);
                                    }
                                  },
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 8),
                          _textField(
                            context: sheetContext,
                            label: _t('Radius (meter)'),
                            controller: radius,
                            keyboardType: TextInputType.number,
                            suffixText: 'm',
                            icon: FluentIcons.location,
                          ),
                          const SizedBox(height: 8),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 6,
                            ),
                            decoration: BoxDecoration(
                              color: Color.alphaBlend(
                                scheme.primary.withValues(alpha: 0.06),
                                scheme.surfaceContainerHigh,
                              ),
                              borderRadius: BorderRadius.circular(7),
                            ),
                            child: Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Padding(
                                  padding: const EdgeInsets.only(top: 1),
                                  child: Icon(
                                    FluentIcons.info,
                                    size: 12,
                                    color: scheme.primary,
                                  ),
                                ),
                                const SizedBox(width: 5),
                                Expanded(
                                  child: Text(
                                    _t(
                                      'Kosongkan latitude/longitude untuk menonaktifkan geofence absensi.',
                                    ),
                                    style: TextStyle(
                                      fontSize: 10.5,
                                      height: 1.3,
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
                    _sheetFooter(
                      sheetContext,
                      onCancel: () => Navigator.of(sheetContext).pop(false),
                      onSave: () {
                        final latText = lat.text.trim();
                        final lngText = lng.text.trim();
                        final latVal = double.tryParse(latText);
                        final lngVal = double.tryParse(lngText);
                        final invalid = (latText.isEmpty != lngText.isEmpty) ||
                            (latText.isNotEmpty &&
                                (latVal == null || lngVal == null));
                        if (invalid) {
                          setSheetState(
                            () => coordError =
                                _t('Koordinat lokasi tidak valid.'),
                          );
                          return;
                        }
                        Navigator.of(sheetContext).pop(true);
                      },
                    ),
                  ],
                ),
              ),
            ),
          );
        },
      ),
    );
    final latText = lat.text.trim();
    final lngText = lng.text.trim();
    final radiusText = radius.text.trim();
    await Future<void>.delayed(const Duration(milliseconds: 300));
    lat.dispose();
    lng.dispose();
    radius.dispose();
    if (saved != true || !mounted) return;
    final latVal = double.tryParse(latText);
    final lngVal = double.tryParse(lngText);
    final radiusVal = int.tryParse(radiusText) ?? 150;
    if ((latText.isEmpty) != (lngText.isEmpty) ||
        (latText.isNotEmpty && (latVal == null || lngVal == null))) {
      return;
    }
    setState(() => _busy = true);
    try {
      final res = await context.read<AuthStore>().api.post(
            'accounts/${widget.accountId}/attendance-settings',
            {
              'lat': latVal,
              'lng': lngVal,
              'radius_m': radiusVal,
            },
            '${widget.accountId}',
          );
      if (!mounted) return;
      setState(() => _settings = Map<String, dynamic>.from(res));
      showAppToast(context, _t('Lokasi absen tersimpan.'));
    } catch (error) {
      if (mounted) showErrorSnack(context, error);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Widget _dateButton({
    required BuildContext context,
    required DateTime date,
    required VoidCallback onTap,
  }) {
    final scheme = _Scheme(context);
    return SizedBox(
      height: 38,
      child: Button(
        onPressed: onTap,
        style: ButtonStyle(
          padding: const WidgetStatePropertyAll(
            EdgeInsets.symmetric(horizontal: 8),
          ),
          backgroundColor: WidgetStatePropertyAll(
            Color.alphaBlend(
              scheme.controlFill,
              scheme.surfaceContainerHigh,
            ),
          ),
          shape: WidgetStatePropertyAll(
            RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(7),
              side: BorderSide(color: scheme.outlineVariant),
            ),
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(FluentIcons.calendar, size: 13, color: scheme.primary),
            const SizedBox(width: 5),
            Expanded(
              child: Text(
                chatDateLabel(
                  '${date.year.toString().padLeft(4, '0')}-${date.month.toString().padLeft(2, '0')}-${date.day.toString().padLeft(2, '0')}',
                ),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontSize: 11.5,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _createPayroll() async {
    if (_members.isEmpty) {
      showErrorSnack(context, _t('Belum ada anggota staf.'));
      return;
    }
    final now = DateTime.now();
    final first = DateTime(now.year, now.month, 1);
    final last = DateTime(now.year, now.month + 1, 0);
    String fmt(DateTime d) =>
        '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';
    int? userId = _members.first['user_id'] as int?;
    var start = first;
    var end = last;
    final hourly = TextEditingController();
    final bonus = TextEditingController();
    final deduction = TextEditingController();
    final note = TextEditingController();
    final created = await showAppSheet<bool>(
      context: context,
      isScrollControlled: true,
      maxWidth: 560,
      builder: (sheetContext) => StatefulBuilder(
        builder: (sheetContext, setSheetState) {
          final scheme = _Scheme(sheetContext);
          final media = MediaQuery.sizeOf(sheetContext);
          final insets = MediaQuery.viewInsetsOf(sheetContext).bottom;
          final landscape = media.width > media.height;
          final available = media.height - insets - 12;
          final maxHeight = available < 180 ? 180.0 : available;

          final staffField = Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              _fieldLabel(sheetContext, _t('Staf')),
              ComboBox<int>(
                value: userId,
                isExpanded: true,
                items: _members
                    .where((m) => m['user_id'] is int)
                    .map(
                      (m) => ComboBoxItem<int>(
                        value: m['user_id'] as int,
                        child: Text(
                          '${m['display_name'] ?? m['name'] ?? m['user_id']}',
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    )
                    .toList(),
                onChanged: (v) => setSheetState(() => userId = v),
              ),
            ],
          );
          final periodField = Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              _fieldLabel(sheetContext, _t('Periode')),
              Row(
                children: [
                  Expanded(
                    child: _dateButton(
                      context: sheetContext,
                      date: start,
                      onTap: () async {
                        final picked = await _pickDate(
                          context: sheetContext,
                          initialDate: start,
                          firstDate: DateTime(2020),
                          lastDate: DateTime(2035),
                        );
                        if (picked != null) {
                          setSheetState(() => start = picked);
                        }
                      },
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 4),
                    child: Icon(
                      FluentIcons.chevron_right,
                      size: 11,
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
                  Expanded(
                    child: _dateButton(
                      context: sheetContext,
                      date: end,
                      onTap: () async {
                        final picked = await _pickDate(
                          context: sheetContext,
                          initialDate: end,
                          firstDate: DateTime(2020),
                          lastDate: DateTime(2035),
                        );
                        if (picked != null) {
                          setSheetState(() => end = picked);
                        }
                      },
                    ),
                  ),
                ],
              ),
            ],
          );
          final hourlyField = _textField(
            context: sheetContext,
            label: _t('Upah per jam'),
            controller: hourly,
            keyboardType: TextInputType.number,
            icon: FluentIcons.money,
          );
          final bonusDeduction = Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: _textField(
                  context: sheetContext,
                  label: _t('Bonus'),
                  controller: bonus,
                  keyboardType: TextInputType.number,
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: _textField(
                  context: sheetContext,
                  label: _t('Potongan'),
                  controller: deduction,
                  keyboardType: TextInputType.number,
                ),
              ),
            ],
          );
          final noteField = _textField(
            context: sheetContext,
            label: _t('Catatan (opsional)'),
            controller: note,
            icon: FluentIcons.edit,
          );

          return SafeArea(
            top: false,
            child: ConstrainedBox(
              constraints: BoxConstraints(maxHeight: maxHeight),
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    _sheetHandle(sheetContext),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(12, 0, 6, 6),
                      child: _sheetHeader(
                        sheetContext,
                        icon: FluentIcons.money,
                        title: _t('Buat payroll'),
                        onClose: () => Navigator.of(sheetContext).pop(false),
                      ),
                    ),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(12, 2, 12, 8),
                      child: landscape
                          ? Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Expanded(
                                  child: Column(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      staffField,
                                      const SizedBox(height: 8),
                                      periodField,
                                      const SizedBox(height: 8),
                                      noteField,
                                    ],
                                  ),
                                ),
                                const SizedBox(width: 10),
                                Expanded(
                                  child: Column(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      hourlyField,
                                      const SizedBox(height: 8),
                                      bonusDeduction,
                                    ],
                                  ),
                                ),
                              ],
                            )
                          : Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                staffField,
                                const SizedBox(height: 8),
                                periodField,
                                const SizedBox(height: 8),
                                hourlyField,
                                const SizedBox(height: 8),
                                bonusDeduction,
                                const SizedBox(height: 8),
                                noteField,
                              ],
                            ),
                    ),
                    _sheetFooter(
                      sheetContext,
                      onCancel: () => Navigator.of(sheetContext).pop(false),
                      onSave: () => Navigator.of(sheetContext).pop(true),
                    ),
                  ],
                ),
              ),
            ),
          );
        },
      ),
    );
    final chosenUser = userId;
    final startVal = fmt(start);
    final endVal = fmt(end);
    final hourlyVal = hourly.text.trim();
    final bonusVal = bonus.text.trim();
    final deductionVal = deduction.text.trim();
    final noteVal = note.text.trim();
    await Future<void>.delayed(const Duration(milliseconds: 300));
    hourly.dispose();
    bonus.dispose();
    deduction.dispose();
    note.dispose();
    if (created != true || !mounted || chosenUser == null) return;
    setState(() => _busy = true);
    try {
      await context.read<AuthStore>().api.post(
            'accounts/${widget.accountId}/payroll',
            {
              'user_id': chosenUser,
              'period_start': startVal,
              'period_end': endVal,
              'hourly_rate': double.tryParse(hourlyVal) ?? 0,
              'bonus': double.tryParse(bonusVal) ?? 0,
              'deduction': double.tryParse(deductionVal) ?? 0,
              if (noteVal.isNotEmpty) 'note': noteVal,
            },
            '${widget.accountId}',
          );
      await _load(silent: true);
      if (mounted) {
        showAppToast(context, _t('Payroll dibuat.'));
      }
    } catch (error) {
      if (mounted) showErrorSnack(context, error);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _pay(Map<String, dynamic> payroll) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      await context.read<AuthStore>().api.post(
            'payroll/${payroll['payroll_id']}/pay',
            {},
            '${widget.accountId}',
          );
      await _load(silent: true);
      if (mounted) {
        showAppToast(context, _t('Payroll ditandai dibayar.'));
      }
    } catch (error) {
      if (mounted) showErrorSnack(context, error);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Widget _geofenceCard(BuildContext context) {
    final scheme = _Scheme(context);
    final geoOn = _settings['enabled'] == true;
    final radius = _settings['radius_m'] ?? 150;
    final lat = _settings['lat'];
    final lng = _settings['lng'];
    return Container(
      padding: const EdgeInsets.fromLTRB(10, 9, 8, 9),
      decoration: BoxDecoration(
        color: scheme.surfaceContainerHigh,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: scheme.outlineVariant),
      ),
      child: Row(
        children: [
          Container(
            width: 32,
            height: 32,
            decoration: BoxDecoration(
              color: Color.alphaBlend(
                (geoOn ? scheme.primary : scheme.onSurfaceVariant)
                    .withValues(alpha: 0.12),
                scheme.surfaceContainerHigh,
              ),
              borderRadius: BorderRadius.circular(8),
            ),
            child: Icon(
              geoOn
                  ? FluentIcons.location_fill
                  : FluentIcons.location_outline,
              size: 16,
              color: geoOn ? scheme.primary : scheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(width: 9),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  geoOn
                      ? '${_t('Geofence absensi aktif')} · $radius m'
                      : _t('Geofence absensi nonaktif'),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                if (geoOn && lat is num && lng is num)
                  Padding(
                    padding: const EdgeInsets.only(top: 1),
                    child: Text(
                      '$lat, $lng',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 10.5,
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(width: 6),
          SizedBox(
            height: 30,
            child: Button(
              onPressed: _busy ? null : _settingsDialog,
              style: ButtonStyle(
                padding: const WidgetStatePropertyAll(
                  EdgeInsets.symmetric(horizontal: 10),
                ),
                backgroundColor: WidgetStatePropertyAll(
                  Color.alphaBlend(
                    scheme.primary.withValues(alpha: 0.09),
                    scheme.surfaceContainerHigh,
                  ),
                ),
                foregroundColor: WidgetStatePropertyAll(scheme.primary),
                shape: WidgetStatePropertyAll(
                  RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(7),
                    side: BorderSide(
                      color: scheme.primary.withValues(alpha: 0.3),
                    ),
                  ),
                ),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(FluentIcons.settings, size: 12),
                  const SizedBox(width: 4),
                  Text(
                    _t('Atur'),
                    style: const TextStyle(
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
    );
  }

  Widget _payrollCard(BuildContext context, Map<String, dynamic> p) {
    final scheme = _Scheme(context);
    final paid = '${p['status']}' == 'paid';
    final name = '${p['display_name'] ?? ''}';
    final initial = name.trim().isEmpty
        ? '?'
        : name.trim().characters.first.toUpperCase();
    final statusColor = paid ? scheme.success : scheme.onSurfaceVariant;
    final start = chatDateLabel(p['period_start']);
    final end = chatDateLabel(p['period_end']);

    return Container(
      padding: const EdgeInsets.fromLTRB(10, 9, 8, 9),
      decoration: BoxDecoration(
        color: scheme.surfaceContainerHigh,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: scheme.outlineVariant),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 30,
                height: 30,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: Color.alphaBlend(
                    scheme.primary.withValues(alpha: 0.14),
                    scheme.surfaceContainerHigh,
                  ),
                  shape: BoxShape.circle,
                ),
                child: Text(
                  initial,
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    color: scheme.primary,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 1),
                    Row(
                      children: [
                        Icon(
                          FluentIcons.calendar,
                          size: 11,
                          color: scheme.onSurfaceVariant,
                        ),
                        const SizedBox(width: 4),
                        Expanded(
                          child: Text(
                            start.isEmpty && end.isEmpty
                                ? '${p['period_start'] ?? ''} → ${p['period_end'] ?? ''}'
                                : '$start → $end',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 10.5,
                              color: scheme.onSurfaceVariant,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Text(
                formatMoney(_currency, (p['total'] as num?) ?? 0),
                style: const TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            '${_t('Jam kerja')}: ${p['hours']} h · ${_t('Periode selesai')}: ${formatMoney(_currency, ((p['commission_total'] as num?) ?? 0))}',
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: 10.5,
              color: scheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 6),
          Row(
            children: [
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 6,
                  vertical: 2.5,
                ),
                decoration: BoxDecoration(
                  color: Color.alphaBlend(
                    statusColor.withValues(alpha: 0.12),
                    scheme.surfaceContainerHigh,
                  ),
                  borderRadius: BorderRadius.circular(5),
                  border: Border.all(
                    color: paid
                        ? scheme.success.withValues(alpha: 0.35)
                        : scheme.outlineVariant,
                  ),
                ),
                child: Text(
                  paid ? _t('Dibayar') : _t('Draft'),
                  style: TextStyle(
                    fontSize: 9.5,
                    fontWeight: FontWeight.w700,
                    color: statusColor,
                  ),
                ),
              ),
              const Spacer(),
              Tooltip(
                message: _t('Slip PDF'),
                child: IconButton(
                  iconButtonMode: IconButtonMode.small,
                  onPressed: () => sharePayrollSlipPdf(
                    context,
                    businessName: widget.accountName,
                    payroll: p,
                    currency: _currency,
                  ),
                  icon: const Icon(FluentIcons.pdf, size: 15),
                ),
              ),
              if (!paid) ...[
                const SizedBox(width: 4),
                SizedBox(
                  height: 30,
                  child: Button(
                    onPressed: _busy ? null : () => _pay(p),
                    style: ButtonStyle(
                      padding: const WidgetStatePropertyAll(
                        EdgeInsets.symmetric(horizontal: 9),
                      ),
                      backgroundColor: WidgetStatePropertyAll(scheme.success),
                      foregroundColor: WidgetStatePropertyAll(
                        scheme.success.basedOnLuminance(),
                      ),
                      shape: WidgetStatePropertyAll(
                        RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(7),
                        ),
                      ),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(FluentIcons.check_mark, size: 12),
                        const SizedBox(width: 4),
                        Text(
                          _t('Tandai dibayar'),
                          style: const TextStyle(
                            fontSize: 10.5,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ],
          ),
        ],
      ),
    );
  }

  Widget _emptyState(BuildContext context) {
    final scheme = _Scheme(context);
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 20),
      decoration: BoxDecoration(
        color: scheme.surfaceContainerHigh,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: scheme.outlineVariant),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 42,
            height: 42,
            decoration: BoxDecoration(
              color: Color.alphaBlend(
                scheme.primary.withValues(alpha: 0.12),
                scheme.surfaceContainerHigh,
              ),
              shape: BoxShape.circle,
            ),
            child: Icon(
              FluentIcons.money,
              size: 20,
              color: scheme.primary,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            _t('Belum ada payroll.'),
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 12.5,
              fontWeight: FontWeight.w600,
              color: scheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 9),
          SizedBox(
            height: 34,
            child: FilledButton(
              onPressed: _busy ? null : _createPayroll,
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(FluentIcons.add, size: 14),
                  const SizedBox(width: 5),
                  Text(
                    _t('Buat payroll'),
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
  }

  Widget _errorState(BuildContext context) {
    final scheme = _Scheme(context);
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 46,
              height: 46,
              decoration: BoxDecoration(
                color: scheme.errorContainer,
                shape: BoxShape.circle,
              ),
              child: Icon(
                FluentIcons.error_badge,
                size: 21,
                color: scheme.onErrorContainer,
              ),
            ),
            const SizedBox(height: 9),
            Text(
              _t('Gagal memuat data.'),
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 12.5,
                fontWeight: FontWeight.w600,
                color: scheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 10),
            SizedBox(
              height: 34,
              child: OutlinedButton(
                onPressed: _load,
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(FluentIcons.refresh, size: 15),
                    const SizedBox(width: 6),
                    Text(
                      _t('Coba lagi'),
                      style: const TextStyle(
                        fontSize: 12,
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
    );
  }

  @override
  Widget build(BuildContext context) {
    final scheme = _Scheme(context);

    Widget body() {
      if (_loading) {
        return const Center(child: ProgressRing());
      }
      if (_error != null) {
        return _errorState(context);
      }
      return LayoutBuilder(
        builder: (context, constraints) {
          final width = constraints.maxWidth;
          final wide = width >= 720 &&
              (width > constraints.maxHeight || width >= 900);
          final payrollColumn = Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Icon(
                    FluentIcons.money,
                    size: 14,
                    color: scheme.primary,
                  ),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      '${_t('Payroll staf')} (${_payrolls.length})',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  if (_busy)
                    const SizedBox(
                      width: 14,
                      height: 14,
                      child: ProgressRing(strokeWidth: 2),
                    ),
                ],
              ),
              const SizedBox(height: 6),
              if (_payrolls.isEmpty)
                _emptyState(context)
              else
                Column(
                  children: [
                    for (var i = 0; i < _payrolls.length; i++) ...[
                      if (i > 0) const SizedBox(height: 6),
                      _payrollCard(context, _payrolls[i]),
                    ],
                  ],
                ),
            ],
          );

          return SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(10, 10, 10, 16),
            child: Align(
              alignment: Alignment.topCenter,
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 960),
                child: wide
                    ? Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Expanded(child: _geofenceCard(context)),
                          const SizedBox(width: 10),
                          Expanded(child: payrollColumn),
                        ],
                      )
                    : Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          _geofenceCard(context),
                          const SizedBox(height: 10),
                          payrollColumn,
                        ],
                      ),
              ),
            ),
          );
        },
      );
    }

    return AppScaffold(
      appBar: AppBar(
        backgroundColor: scheme.surface,
        leading: businessBackButton(context),
        title: Text(
          _t('Payroll & absensi'),
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
        actions: [
          Tooltip(
            message: _t('Muat ulang'),
            child: IconButton(
              iconButtonMode: IconButtonMode.small,
              onPressed: _busy ? null : () => _load(silent: true),
              icon: const Icon(FluentIcons.refresh, size: 18),
            ),
          ),
          Tooltip(
            message: _t('Pengaturan lokasi absen'),
            child: IconButton(
              iconButtonMode: IconButtonMode.small,
              onPressed: _busy ? null : _settingsDialog,
              icon: const Icon(FluentIcons.location, size: 18),
            ),
          ),
          Tooltip(
            message: _t('Buat payroll'),
            child: IconButton(
              iconButtonMode: IconButtonMode.small,
              onPressed: _busy || _loading ? null : _createPayroll,
              icon: const Icon(FluentIcons.add, size: 18),
            ),
          ),
          const SizedBox(width: 4),
        ],
      ),
      body: body(),
    );
  }
}

Future<DateTime?> _pickDate({
  required BuildContext context,
  required DateTime initialDate,
  required DateTime firstDate,
  required DateTime lastDate,
}) {
  var selected = initialDate.isBefore(firstDate)
      ? firstDate
      : (initialDate.isAfter(lastDate) ? lastDate : initialDate);
  return showAppDialog<DateTime>(
    context: context,
    builder: (dialogContext) {
      final scheme = _Scheme(dialogContext);
      return AppAlertDialog(
        title: Row(
          children: [
            Icon(FluentIcons.calendar, size: 18, color: scheme.primary),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                UiText.t(dialogContext, 'Tanggal'),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ),
          ],
        ),
        content: SizedBox(
          width: 300,
          child: DatePicker(
            selected: selected,
            startDate: firstDate,
            endDate: lastDate,
            onChanged: (d) => selected = d,
          ),
        ),
        actions: [
          Button(
            onPressed: () => Navigator.of(dialogContext).pop(),
            child: Text(UiText.t(dialogContext, 'Batal')),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(selected),
            child: Text(UiText.t(dialogContext, 'Simpan')),
          ),
        ],
      );
    },
  );
}

class _Scheme {
  _Scheme(BuildContext context)
      : theme = FluentTheme.of(context),
        palette = context.sekitar;
  final FluentThemeData theme;
  final SekitarColors palette;
  Color get primary => theme.accentColor.normal;
  Color get onSurfaceVariant => theme.resources.textFillColorSecondary;
  Color get surface => Color.alphaBlend(
        theme.cardColor,
        theme.resources.solidBackgroundFillColorBase,
      );
  Color get surfaceContainerHigh => surface;
  Color get controlFill => theme.resources.controlFillColorDefault;
  Color get outlineVariant => theme.resources.dividerStrokeColorDefault;
  Color get error => palette.danger;
  Color get success => palette.success;
  Color get errorContainer => palette.dangerContainer;
  Color get onErrorContainer => palette.onDangerContainer;
}
