import 'package:fluent_ui/fluent_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:url_launcher/url_launcher.dart';

import '../config.dart';
import '../l10n/ui_text.dart';
import '../state/locale_controller.dart';
import 'widgets/language_sheet.dart';
import 'widgets/fluent/app_scaffold.dart';

/// Shows the first-run onboarding once, then the normal auth flow.
class OnboardingGate extends StatefulWidget {
  const OnboardingGate({super.key, required this.child});

  final Widget child;

  @override
  State<OnboardingGate> createState() => _OnboardingGateState();
}

class _OnboardingGateState extends State<OnboardingGate> {
  static const _key = 'sekitar_onboarding_v1';
  bool? _done;

  @override
  void initState() {
    super.initState();
    SharedPreferences.getInstance().then((prefs) {
      if (mounted) setState(() => _done = prefs.getBool(_key) ?? false);
    });
  }

  Future<void> _finish() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_key, true);
    if (mounted) setState(() => _done = true);
  }

  @override
  Widget build(BuildContext context) {
    if (_done == null) {
      return const AppScaffold(body: Center(child: ProgressRing()));
    }
    if (_done == true) return widget.child;
    return OnboardingScreen(onDone: _finish);
  }
}

class OnboardingScreen extends StatefulWidget {
  const OnboardingScreen({super.key, required this.onDone});

  final Future<void> Function() onDone;

  @override
  State<OnboardingScreen> createState() => _OnboardingScreenState();
}

class _OnboardingScreenState extends State<OnboardingScreen> {
  final _controller = PageController();
  int _page = 0;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  List<({String title, String body})> _pages(BuildContext context) => [
        (
          title: UiText.t(context, 'Selamat datang di ByDerr Beta'),
          body: UiText.t(
            context,
            'Chat, panggilan, peta, dan bisnis lokal dalam satu aplikasi.',
          ),
        ),
        (
          title: UiText.t(context, 'Temukan usaha di sekitar'),
          body: UiText.t(
            context,
            'Lihat UMKM di peta, posting jualan, dan buka rute.',
          ),
        ),
        (
          title: UiText.t(context, 'Pesan, bayar, dan lacak'),
          body: UiText.t(
            context,
            'Order warung atau driver, pilih pembayaran, dan lacak di peta.',
          ),
        ),
      ];

  Future<void> _open(String url) async {
    final uri = Uri.tryParse(url);
    if (uri == null) return;
    await launchUrl(uri, mode: LaunchMode.externalApplication);
  }

  ButtonStyle _topButtonStyle(BuildContext context) {
    final theme = FluentTheme.of(context);
    return ButtonStyle(
      backgroundColor: WidgetStatePropertyAll(
        theme.resources.controlFillColorDefault,
      ),
      shape: WidgetStatePropertyAll(
        RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(8),
          side: BorderSide(
            color: theme.resources.controlStrokeColorDefault
                .withValues(alpha: 0.6),
          ),
        ),
      ),
    );
  }

  Widget _languageButton(BuildContext context) {
    final theme = FluentTheme.of(context);
    return Tooltip(
      message: UiText.t(context, 'Bahasa'),
      child: IconButton(
        icon: const Icon(FluentIcons.translate, size: 18),
        style: ButtonStyle(
          backgroundColor: WidgetStatePropertyAll(
            theme.resources.controlFillColorDefault,
          ),
          foregroundColor: WidgetStatePropertyAll(
            theme.resources.textFillColorPrimary,
          ),
          padding: const WidgetStatePropertyAll(EdgeInsets.zero),
          shape: WidgetStatePropertyAll(
            RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(8),
              side: BorderSide(
                color: theme.resources.controlStrokeColorDefault
                    .withValues(alpha: 0.6),
              ),
            ),
          ),
        ),
        onPressed: () async {
          final selected = await showLanguageSheet(context);
          if (selected != null) {
            await LocaleController.instance.select(selected);
          }
        },
      ),
    );
  }

  Widget _privacyLinks(BuildContext context, bool wide) {
    final theme = FluentTheme.of(context);
    final accent = theme.accentColor.normal;
    final muted = theme.resources.textFillColorSecondary;
    final linkStyle = TextStyle(
      fontSize: 11,
      color: accent,
      fontWeight: FontWeight.w600,
    );
    return Wrap(
      alignment: wide ? WrapAlignment.start : WrapAlignment.center,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        Text(
          '${UiText.t(context, 'Dengan melanjutkan, Anda menyetujui')} ',
          style: TextStyle(fontSize: 11, color: muted),
        ),
        GestureDetector(
          onTap: () => _open(AppConfig.privacyUrl),
          child: Text(
            UiText.t(context, 'Kebijakan Privasi'),
            style: linkStyle,
          ),
        ),
        Text(
          ' · ',
          style: TextStyle(fontSize: 11, color: muted),
        ),
        GestureDetector(
          onTap: () => _open(AppConfig.termsUrl),
          child: Text(
            UiText.t(context, 'Syarat & Ketentuan'),
            style: linkStyle,
          ),
        ),
      ],
    );
  }

  Widget _pageContent(
    BuildContext context,
    ({String title, String body}) page,
    int total,
    bool wide,
  ) {
    final theme = FluentTheme.of(context);
    final accent = theme.accentColor.normal;
    final muted = theme.resources.textFillColorSecondary;
    final divider = theme.resources.dividerStrokeColorDefault;
    final last = _page == total - 1;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment:
          wide ? CrossAxisAlignment.start : CrossAxisAlignment.center,
      children: [
        Text(
          page.title,
          textAlign: wide ? TextAlign.start : TextAlign.center,
          style: TextStyle(
            fontSize: wide ? 27 : 22,
            height: 1.15,
            fontWeight: FontWeight.w800,
          ),
        ),
        const SizedBox(height: 8),
        Text(
          page.body,
          textAlign: wide ? TextAlign.start : TextAlign.center,
          style: TextStyle(
            fontSize: wide ? 13.5 : 12.5,
            height: 1.4,
            color: muted,
          ),
        ),
        SizedBox(height: wide ? 14 : 16),
        Row(
          mainAxisAlignment:
              wide ? MainAxisAlignment.start : MainAxisAlignment.center,
          children: [
            Text(
              '${_page + 1}/$total',
              style: TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w700,
                color: muted,
              ),
            ),
            const SizedBox(width: 10),
            for (var i = 0; i < total; i++)
              Container(
                width: i == _page ? 18 : 7,
                height: 7,
                margin: const EdgeInsets.symmetric(horizontal: 2.5),
                decoration: BoxDecoration(
                  color: i == _page ? accent : divider,
                  borderRadius: BorderRadius.circular(4),
                ),
              ),
          ],
        ),
        SizedBox(height: wide ? 12 : 14),
        SizedBox(
          width: double.infinity,
          height: 44,
          child: FilledButton(
            onPressed: () {
              if (last) {
                widget.onDone();
              } else {
                _controller.nextPage(
                  duration: const Duration(milliseconds: 250),
                  curve: Curves.easeOut,
                );
              }
            },
            child: Text(UiText.t(context, last ? 'Mulai' : 'Lanjut')),
          ),
        ),
        const SizedBox(height: 10),
        _privacyLinks(context, wide),
      ],
    );
  }

  Widget _preview(
    BuildContext context,
    int index,
    bool wide,
    double height,
  ) {
    final theme = FluentTheme.of(context);
    final accent = theme.accentColor.normal;
    return Container(
      height: height,
      width: double.infinity,
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            accent.withValues(alpha: 0.18),
            accent.withValues(alpha: 0.04),
          ],
        ),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: accent.withValues(alpha: 0.16)),
      ),
      child: switch (index) {
        0 => const _ChatPreview(),
        1 => const _MapPreview(),
        _ => const _OrderPreview(),
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = FluentTheme.of(context);
    final muted = theme.resources.textFillColorSecondary;
    final pages = _pages(context);
    return AppScaffold(
      body: SafeArea(
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 4, 10, 0),
              child: SizedBox(
                height: 38,
                child: Row(
                  children: [
                    SizedBox(
                      height: 38,
                      child: Button(
                        onPressed: () => widget.onDone(),
                        style: _topButtonStyle(context).merge(
                          const ButtonStyle(
                            padding: WidgetStatePropertyAll(
                              EdgeInsets.symmetric(horizontal: 12),
                            ),
                          ),
                        ),
                        child: Text(
                          UiText.t(context, 'Masuk'),
                          style: const TextStyle(
                            fontSize: 12.5,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    ),
                    const Spacer(),
                    SizedBox(
                      width: 38,
                      height: 38,
                      child: _languageButton(context),
                    ),
                    const SizedBox(width: 6),
                    SizedBox(
                      height: 38,
                      child: Button(
                        onPressed: () {
                          if (_page == pages.length - 1) {
                            widget.onDone();
                          } else {
                            _controller.animateToPage(
                              pages.length - 1,
                              duration: const Duration(milliseconds: 300),
                              curve: Curves.easeOut,
                            );
                          }
                        },
                        style: _topButtonStyle(context).merge(
                          const ButtonStyle(
                            padding: WidgetStatePropertyAll(
                              EdgeInsets.symmetric(horizontal: 12),
                            ),
                          ),
                        ),
                        child: Text(
                          UiText.t(context, 'Lewati'),
                          style: const TextStyle(
                            fontSize: 12.5,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            Expanded(
              child: PageView.builder(
                controller: _controller,
                itemCount: pages.length,
                onPageChanged: (value) => setState(() => _page = value),
                itemBuilder: (context, index) {
                  return LayoutBuilder(
                    builder: (context, constraints) {
                      final wide = constraints.maxWidth >= 640 &&
                          constraints.maxWidth > constraints.maxHeight;
                      final previewHeight = wide
                          ? (constraints.maxHeight - 20).clamp(200.0, 340.0)
                          : 208.0;
                      final preview =
                          _preview(context, index, wide, previewHeight);
                      final content = _pageContent(
                        context,
                        pages[index],
                        pages.length,
                        wide,
                      );
                      final top = wide ? 8.0 : 4.0;
                      const bottom = 14.0;
                      final minHeight =
                          constraints.maxHeight - top - bottom;
                      return SingleChildScrollView(
                        padding: EdgeInsets.fromLTRB(
                          wide ? 28 : 20,
                          top,
                          wide ? 28 : 20,
                          bottom,
                        ),
                        child: ConstrainedBox(
                          constraints: BoxConstraints(
                            minHeight: minHeight > 0 ? minHeight : 0,
                          ),
                          child: Center(
                            child: ConstrainedBox(
                              constraints: BoxConstraints(
                                maxWidth: wide ? 1040 : 520,
                              ),
                              child: wide
                                  ? Row(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.center,
                                      children: [
                                        Expanded(child: preview),
                                        const SizedBox(width: 28),
                                        Expanded(child: content),
                                      ],
                                    )
                                  : Column(
                                      children: [
                                        preview,
                                        const SizedBox(height: 18),
                                        content,
                                      ],
                                    ),
                            ),
                          ),
                        ),
                      );
                    },
                  );
                },
              ),
            ),
            Padding(
              padding: const EdgeInsets.only(bottom: 6),
              child: Text(
                'ByDerr Beta',
                style: TextStyle(
                  fontSize: 10,
                  fontWeight: FontWeight.w700,
                  letterSpacing: 0.4,
                  color: muted,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

Widget _avatarIcon(IconData icon, Color accent, double size) {
  return Container(
    width: size,
    height: size,
    decoration: BoxDecoration(
      color: accent.withValues(alpha: 0.16),
      shape: BoxShape.circle,
    ),
    child: Icon(icon, size: size * 0.55, color: accent),
  );
}

class _ChatPreview extends StatelessWidget {
  const _ChatPreview();

  @override
  Widget build(BuildContext context) {
    final theme = FluentTheme.of(context);
    final accent = theme.accentColor.normal;
    final surface = theme.micaBackgroundColor;
    final muted = theme.resources.textFillColorSecondary;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            _avatarIcon(FluentIcons.shop, accent, 30),
            const SizedBox(width: 8),
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Warung Aska',
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    color: theme.resources.textFillColorPrimary,
                  ),
                ),
                Text(
                  UiText.t(context, 'Online'),
                  style: TextStyle(fontSize: 9, color: accent),
                ),
              ],
            ),
          ],
        ),
        const Spacer(),
        Align(
          alignment: AlignmentDirectional.centerStart,
          child: _bubble(
            context,
            UiText.t(context, 'Halo, pesanan saya sudah siap?'),
            incoming: true,
          ),
        ),
        const SizedBox(height: 8),
        Align(
          alignment: AlignmentDirectional.centerEnd,
          child: _bubble(
            context,
            UiText.t(context, 'Siap kak, 10 menit lagi'),
            incoming: false,
            trailingIcon: FluentIcons.delivery_truck,
          ),
        ),
        const Spacer(),
        Align(
          alignment: AlignmentDirectional.centerStart,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
            decoration: BoxDecoration(
              color: surface.withValues(alpha: 0.7),
              borderRadius: BorderRadius.circular(8),
            ),
            child: Text(
              UiText.t(context, 'sedang mengetik…'),
              style: TextStyle(fontSize: 9, color: muted),
            ),
          ),
        ),
      ],
    );
  }

  Widget _bubble(
    BuildContext context,
    String text, {
    required bool incoming,
    IconData? trailingIcon,
  }) {
    final theme = FluentTheme.of(context);
    final accent = theme.accentColor.normal;
    final onAccent = accent.basedOnLuminance();
    return Container(
      constraints: const BoxConstraints(maxWidth: 220),
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
      decoration: BoxDecoration(
        color: incoming
            ? theme.micaBackgroundColor.withValues(alpha: 0.9)
            : accent,
        borderRadius: BorderRadiusDirectional.only(
          topStart: const Radius.circular(8),
          topEnd: const Radius.circular(8),
          bottomStart: Radius.circular(incoming ? 3 : 8),
          bottomEnd: Radius.circular(incoming ? 8 : 3),
        ),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Flexible(
            child: Text(
              text,
              style: TextStyle(
                fontSize: 10.5,
                color: incoming
                    ? theme.resources.textFillColorPrimary
                    : onAccent,
              ),
            ),
          ),
          if (trailingIcon != null) ...[
            const SizedBox(width: 4),
            Icon(
              trailingIcon,
              size: 13,
              color: incoming
                  ? theme.resources.textFillColorPrimary
                  : onAccent,
            ),
          ],
        ],
      ),
    );
  }
}

class _MapPreview extends StatelessWidget {
  const _MapPreview();

  @override
  Widget build(BuildContext context) {
    final theme = FluentTheme.of(context);
    final accent = theme.accentColor.normal;
    final road = theme.resources.dividerStrokeColorDefault.withValues(alpha: 0.55);
    final surface = theme.micaBackgroundColor;
    return ClipRRect(
      borderRadius: BorderRadius.circular(8),
      child: Stack(
        children: [
          Positioned.fill(
            child: ColoredBox(
              color: surface.withValues(alpha: 0.55),
            ),
          ),
          for (var i = 1; i < 5; i++)
            Positioned(
              left: 0,
              right: 0,
              top: 40.0 * i,
              child: Container(height: 3, color: road),
            ),
          for (var i = 1; i < 5; i++)
            Positioned(
              top: 0,
              bottom: 0,
              left: 50.0 * i,
              child: Container(width: 3, color: road),
            ),
          Positioned(
            left: 40,
            top: 82,
            child: Transform.rotate(
              angle: 0.5,
              child: Container(
                width: 150,
                height: 5,
                decoration: BoxDecoration(
                  color: accent,
                  borderRadius: BorderRadius.circular(4),
                ),
              ),
            ),
          ),
          Positioned(
            left: 145,
            top: 60,
            child: Icon(FluentIcons.location, color: accent, size: 26),
          ),
          Positioned(
            right: 52,
            bottom: 34,
            child: Container(
              width: 18,
              height: 18,
              decoration: BoxDecoration(
                color: accent,
                shape: BoxShape.circle,
                border: Border.all(color: surface, width: 2),
              ),
            ),
          ),
          Positioned(
            right: 44,
            bottom: 58,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
              decoration: BoxDecoration(
                color: surface,
                borderRadius: BorderRadius.circular(4),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: 0.26),
                    blurRadius: 4,
                  ),
                ],
              ),
              child: Text(
                UiText.t(context, '2,1 km · 8 mnt'),
                style: TextStyle(
                  fontSize: 9,
                  fontWeight: FontWeight.w700,
                  color: accent,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _OrderPreview extends StatelessWidget {
  const _OrderPreview();

  @override
  Widget build(BuildContext context) {
    final theme = FluentTheme.of(context);
    final accent = theme.accentColor.normal;
    final onAccent = accent.basedOnLuminance();
    final surface = theme.micaBackgroundColor;
    final muted = theme.resources.textFillColorSecondary;
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: surface.withValues(alpha: 0.92),
        borderRadius: BorderRadius.circular(8),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.26),
            blurRadius: 8,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              _avatarIcon(FluentIcons.shop, accent, 28),
              const SizedBox(width: 8),
              const Expanded(
                child: Text(
                  'Warung Aska',
                  style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700),
                ),
              ),
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                decoration: BoxDecoration(
                  color: accent.withValues(alpha: 0.14),
                  borderRadius: BorderRadius.circular(4),
                ),
                child: Text(
                  UiText.t(context, 'Mengantar'),
                  style: TextStyle(
                    fontSize: 8.5,
                    fontWeight: FontWeight.w800,
                    color: accent,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          _row(context, UiText.t(context, 'Nasi goreng ×2'), 'Rp 30.000', muted),
          _row(context, UiText.t(context, 'Es teh ×1'), 'Rp 5.000', muted),
          const Divider(),
          Row(
            children: [
              Text(
                UiText.t(context, 'Total'),
                style: const TextStyle(fontSize: 10, fontWeight: FontWeight.w700),
              ),
              const Spacer(),
              Text(
                'Rp 35.000',
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w800,
                  color: accent,
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: Container(
                  padding: const EdgeInsets.symmetric(vertical: 6),
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: accent,
                    borderRadius: BorderRadius.circular(4),
                  ),
                  child: Text(
                    UiText.t(context, 'Lacak'),
                    style: TextStyle(
                      fontSize: 10,
                      fontWeight: FontWeight.w700,
                      color: onAccent,
                    ),
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _row(BuildContext context, String name, String price, Color muted) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 2),
      child: Row(
        children: [
          Expanded(
            child: Text(
              name,
              style: TextStyle(fontSize: 9.5, color: muted),
            ),
          ),
          Text(
            price,
            style: const TextStyle(fontSize: 9.5, fontWeight: FontWeight.w600),
          ),
        ],
      ),
    );
  }
}
