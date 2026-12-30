import 'package:fluent_ui/fluent_ui.dart';
import 'package:provider/provider.dart';

import '../../services/location_service.dart';
import '../../l10n/ui_text.dart';
import '../../state/auth_store.dart';
import '../common.dart';
import '../../services/receipt_pdf.dart';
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

  Future<void> _load() async {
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
      });
    } catch (error) {
      if (mounted) showErrorSnack(context, error);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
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
    final saved = await showAppDialog<bool>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (dialogContext, setDialogState) => AppAlertDialog(
          title: Text(_t('Pengaturan lokasi absen')),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                OutlinedButton(
                  onPressed: () async {
                    try {
                      final sample = await LocationService.quick();
                      if (sample != null) {
                        setDialogState(() {
                          lat.text = '${sample.latitude}';
                          lng.text = '${sample.longitude}';
                        });
                      }
                    } catch (_) {}
                  },
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(FluentIcons.location_fill, size: 16),
                      const SizedBox(width: 6),
                      Text(_t('Gunakan lokasi saya')),
                    ],
                  ),
                ),
                const SizedBox(height: 6),
                _labeledField(
                  'Latitude',
                  lat,
                  keyboardType: const TextInputType.numberWithOptions(
                      decimal: true, signed: true),
                ),
                const SizedBox(height: 6),
                _labeledField(
                  'Longitude',
                  lng,
                  keyboardType: const TextInputType.numberWithOptions(
                      decimal: true, signed: true),
                ),
                const SizedBox(height: 6),
                _labeledField(
                  _t('Radius (meter)'),
                  radius,
                  keyboardType: TextInputType.number,
                ),
                const SizedBox(height: 4),
                Text(
                  _t('Kosongkan latitude/longitude untuk menonaktifkan geofence absensi.'),
                  style: const TextStyle(fontSize: 11),
                ),
              ],
            ),
          ),
          actions: [
            Button(
              onPressed: () => Navigator.of(dialogContext).pop(false),
              child: Text(UiText.t(dialogContext, 'Batal')),
            ),
            FilledButton(
              onPressed: () => Navigator.of(dialogContext).pop(true),
              child: Text(UiText.t(dialogContext, 'Simpan')),
            ),
          ],
        ),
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
      showErrorSnack(context, _t('Koordinat lokasi tidak valid.'));
      return;
    }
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
    }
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
    final created = await showAppDialog<bool>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (dialogContext, setDialogState) => AppAlertDialog(
          title: Text(_t('Buat payroll')),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Align(
                  alignment: AlignmentDirectional.centerStart,
                  child: Text(_t('Staf'), style: const TextStyle(fontSize: 12)),
                ),
                const SizedBox(height: 4),
                ComboBox<int>(
                  value: userId,
                  isExpanded: true,
                  items: _members
                      .where((m) => m['user_id'] is int)
                      .map((m) => ComboBoxItem<int>(
                            value: m['user_id'] as int,
                            child: Text(
                              '${m['display_name'] ?? m['name'] ?? m['user_id']}',
                              overflow: TextOverflow.ellipsis,
                            ),
                          ))
                      .toList(),
                  onChanged: (v) => setDialogState(() => userId = v),
                ),
                const SizedBox(height: 6),
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton(
                        onPressed: () async {
                          final picked = await _pickDate(
                            context: dialogContext,
                            initialDate: start,
                            firstDate: DateTime(2020),
                            lastDate: DateTime(2035),
                          );
                          if (picked != null) setDialogState(() => start = picked);
                        },
                        child: Text(fmt(start), style: const TextStyle(fontSize: 12)),
                      ),
                    ),
                    const SizedBox(width: 6),
                    Expanded(
                      child: OutlinedButton(
                        onPressed: () async {
                          final picked = await _pickDate(
                            context: dialogContext,
                            initialDate: end,
                            firstDate: DateTime(2020),
                            lastDate: DateTime(2035),
                          );
                          if (picked != null) setDialogState(() => end = picked);
                        },
                        child: Text(fmt(end), style: const TextStyle(fontSize: 12)),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                _labeledField(
                  _t('Upah per jam'),
                  hourly,
                  keyboardType: TextInputType.number,
                ),
                const SizedBox(height: 6),
                Row(
                  children: [
                    Expanded(
                      child: _labeledField(
                        _t('Bonus'),
                        bonus,
                        keyboardType: TextInputType.number,
                      ),
                    ),
                    const SizedBox(width: 6),
                    Expanded(
                      child: _labeledField(
                        _t('Potongan'),
                        deduction,
                        keyboardType: TextInputType.number,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                _labeledField(
                  _t('Catatan (opsional)'),
                  note,
                ),
              ],
            ),
          ),
          actions: [
            Button(
              onPressed: () => Navigator.of(dialogContext).pop(false),
              child: Text(UiText.t(dialogContext, 'Batal')),
            ),
            FilledButton(
              onPressed: () => Navigator.of(dialogContext).pop(true),
              child: Text(UiText.t(dialogContext, 'Simpan')),
            ),
          ],
        ),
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
      await _load();
      if (mounted) {
        showAppToast(context, _t('Payroll dibuat.'));
      }
    } catch (error) {
      if (mounted) showErrorSnack(context, error);
    }
  }

  Future<void> _pay(Map<String, dynamic> payroll) async {
    try {
      await context.read<AuthStore>().api.post(
            'payroll/${payroll['payroll_id']}/pay',
            {},
            '${widget.accountId}',
          );
      await _load();
      if (mounted) {
        showAppToast(context, _t('Payroll ditandai dibayar.'));
      }
    } catch (error) {
      if (mounted) showErrorSnack(context, error);
    }
  }

  @override
  Widget build(BuildContext context) {
    final scheme = _Scheme(context);
    final geoOn = _settings['enabled'] == true;
    return AppScaffold(
      appBar: AppBar(
        leading: businessBackButton(context),
        title: Text(_t('Payroll & absensi'), maxLines: 1, overflow: TextOverflow.ellipsis),
        actions: [
          Tooltip(
            message: _t('Pengaturan lokasi absen'),
            child: IconButton(
              onPressed: _settingsDialog,
              icon: const Icon(FluentIcons.location),
            ),
          ),
        ],
      ),
      floatingActionButton: FilledButton(
        onPressed: _loading ? null : _createPayroll,
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(FluentIcons.money, size: 18),
            const SizedBox(width: 6),
            Text(_t('Buat payroll')),
          ],
        ),
      ),
      body: SafeArea(
        top: false,
        child: _loading
            ? const Center(child: ProgressRing())
            : ListView(
                padding: const EdgeInsets.fromLTRB(12, 8, 12, 90),
                children: [
                  Card(
                    padding: EdgeInsets.zero,
                    child: ListTile(
                      leading: Icon(
                        geoOn ? FluentIcons.location_fill : FluentIcons.location_outline,
                        size: 20,
                        color: geoOn ? scheme.primary : scheme.outline,
                      ),
                      title: Text(
                        geoOn
                            ? '${_t('Geofence absensi aktif')} · ${_settings['radius_m'] ?? 150} m'
                            : _t('Geofence absensi nonaktif'),
                        style: const TextStyle(fontSize: 12.5),
                      ),
                      trailing: Button(
                        onPressed: _settingsDialog,
                        child: Text(_t('Atur')),
                      ),
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    '${_t('Payroll staf')} (${_payrolls.length})',
                    style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13),
                  ),
                  const SizedBox(height: 4),
                  if (_payrolls.isEmpty)
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 24),
                      child: Center(
                        child: Text(
                          _t('Belum ada payroll.'),
                          style: TextStyle(fontSize: 12, color: scheme.onSurfaceVariant),
                        ),
                      ),
                    )
                  else
                    ..._payrolls.map((p) {
                      final paid = '${p['status']}' == 'paid';
                      return Card(
                        margin: const EdgeInsets.only(bottom: 8),
                        padding: EdgeInsets.zero,
                        child: Padding(
                          padding: const EdgeInsets.all(10),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  Expanded(
                                    child: Text(
                                      '${p['display_name'] ?? ''} · ${p['period_start']} → ${p['period_end']}',
                                      style: const TextStyle(
                                        fontSize: 12.5,
                                        fontWeight: FontWeight.w700,
                                      ),
                                    ),
                                  ),
                                  Text(
                                    formatMoney(_currency, (p['total'] as num?) ?? 0),
                                    style: const TextStyle(
                                      fontSize: 13,
                                      fontWeight: FontWeight.w800,
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 2),
                              Text(
                                '${_t('Jam kerja')}: ${p['hours']} h · ${_t('Periode selesai')}: ${formatMoney(_currency, ((p['commission_total'] as num?) ?? 0))}',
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
                                        horizontal: 8, vertical: 2),
                                    decoration: BoxDecoration(
                                      color: (paid ? context.sekitar.success : scheme.outline)
                                          .withValues(alpha: 0.16),
                                      borderRadius: BorderRadius.circular(999),
                                    ),
                                    child: Text(
                                      paid ? _t('Dibayar') : _t('Draft'),
                                      style: TextStyle(
                                        fontSize: 10.5,
                                        fontWeight: FontWeight.w700,
                                        color: paid ? context.sekitar.success : scheme.onSurfaceVariant,
                                      ),
                                    ),
                                  ),
                                  const Spacer(),
                                  Tooltip(
                                    message: _t('Slip PDF'),
                                    child: IconButton(
                                      icon: const Icon(FluentIcons.pdf, size: 18),
                                      onPressed: () => sharePayrollSlipPdf(
                                        context,
                                        businessName: widget.accountName,
                                        payroll: p,
                                        currency: _currency,
                                      ),
                                    ),
                                  ),
                                  if (!paid)
                                    Button(
                                      onPressed: () => _pay(p),
                                      child: Text(_t('Tandai dibayar'),
                                          style: const TextStyle(fontSize: 11)),
                                    ),
                                ],
                              ),
                            ],
                          ),
                        ),
                      );
                    }),
                ],
              ),
      ),
    );
  }
}

Widget _labeledField(
  String label,
  TextEditingController controller, {
  String? hint,
  TextInputType? keyboardType,
}) {
  return Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    mainAxisSize: MainAxisSize.min,
    children: [
      Text(label, style: const TextStyle(fontSize: 12)),
      const SizedBox(height: 4),
      TextBox(
        controller: controller,
        placeholder: hint,
        keyboardType: keyboardType,
      ),
    ],
  );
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
    builder: (dialogContext) => AppAlertDialog(
      title: Text(UiText.t(dialogContext, 'Tanggal')),
      content: SizedBox(
        width: 320,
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
    ),
  );
}

class _Scheme {
  _Scheme(BuildContext context)
      : theme = FluentTheme.of(context),
        palette = context.sekitar;
  final FluentThemeData theme;
  final SekitarColors palette;
  Color get primary => theme.accentColor.normal;
  Color get onPrimary => theme.accentColor.basedOnLuminance();
  Color get primaryContainer => theme.accentColor.lightest;
  Color get onPrimaryContainer => theme.accentColor.darkest;
  Color get secondary => theme.accentColor.normal;
  Color get onSecondary => theme.accentColor.basedOnLuminance();
  Color get secondaryContainer => theme.accentColor.lighter;
  Color get onSecondaryContainer => theme.accentColor.darkest;
  Color get tertiary => palette.accent;
  Color get tertiaryContainer => palette.accent.withValues(alpha: 0.16);
  Color get onTertiaryContainer => palette.accent;
  Color get surface => theme.micaBackgroundColor;
  Color get onSurface => theme.resources.textFillColorPrimary;
  Color get onSurfaceVariant => theme.resources.textFillColorSecondary;
  Color get surfaceContainerLowest => theme.micaBackgroundColor;
  Color get surfaceContainerLow => theme.cardColor;
  Color get surfaceContainer => theme.cardColor;
  Color get surfaceContainerHigh => theme.cardColor;
  Color get surfaceContainerHighest => theme.cardColor;
  Color get outline => theme.resources.controlStrokeColorDefault;
  Color get outlineVariant => theme.resources.dividerStrokeColorDefault;
  Color get error => palette.danger;
  Color get onError => palette.danger.basedOnLuminance();
  Color get errorContainer => palette.dangerContainer;
  Color get onErrorContainer => palette.onDangerContainer;
  Color get shadow => Colors.black;
  Brightness get brightness => theme.brightness;
}
