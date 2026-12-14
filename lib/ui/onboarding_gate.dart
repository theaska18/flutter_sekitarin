import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:url_launcher/url_launcher.dart';

import '../config.dart';
import '../l10n/ui_text.dart';
import '../state/locale_controller.dart';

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
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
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

  Widget _languageButton(BuildContext context) {
    final current = LocaleController.instance.effectiveLanguage;
    return IconButton(
      tooltip: UiText.t(context, 'Bahasa'),
      icon: const Icon(Icons.translate, size: 20),
      onPressed: () async {
        final selected = await showModalBottomSheet<String>(
          context: context,
          isScrollControlled: true,
          showDragHandle: true,
          builder: (sheetContext) {
            final scheme = Theme.of(sheetContext).colorScheme;
            return SizedBox(
              height: MediaQuery.sizeOf(sheetContext).height * 0.72,
              child: Column(
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(20, 0, 20, 6),
                    child: Align(
                      alignment: AlignmentDirectional.centerStart,
                      child: Text(
                        UiText.t(sheetContext, 'Bahasa'),
                        style: const TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                  ),
                  Expanded(
                    child: ListView.separated(
                      itemCount: LocaleController.languages.length,
                      separatorBuilder: (_, __) => const Divider(height: 1),
                      itemBuilder: (context, index) {
                        final language =
                            LocaleController.languages[index];
                        final selected = current == language.$1;
                        return ListTile(
                          dense: true,
                          title: Text(
                            language.$2,
                            style: const TextStyle(fontSize: 13.5),
                          ),
                          trailing: selected
                              ? Icon(Icons.check,
                                  size: 20, color: scheme.primary)
                              : null,
                          onTap: () =>
                              Navigator.of(context).pop(language.$1),
                        );
                      },
                    ),
                  ),
                ],
              ),
            );
          },
        );
        if (selected != null) {
          await LocaleController.instance.select(selected);
        }
      },
    );
  }

  Widget _privacyLinks(BuildContext context, bool wide) {
    final scheme = Theme.of(context).colorScheme;
    final linkStyle = TextStyle(
      fontSize: 10.5,
      color: scheme.primary,
      fontWeight: FontWeight.w600,
    );
    return Wrap(
      alignment: wide ? WrapAlignment.start : WrapAlignment.center,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        Text(
          '${UiText.t(context, 'Dengan melanjutkan, Anda menyetujui')} ',
          style: TextStyle(fontSize: 10.5, color: scheme.onSurfaceVariant),
        ),
        InkWell(
          onTap: () => _open(AppConfig.privacyUrl),
          child: Text(
            UiText.t(context, 'Kebijakan Privasi'),
            style: linkStyle,
          ),
        ),
        Text(
          ' · ',
          style: TextStyle(fontSize: 10.5, color: scheme.onSurfaceVariant),
        ),
        InkWell(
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
    final scheme = Theme.of(context).colorScheme;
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
            fontSize: wide ? 30 : 24,
            height: 1.15,
            fontWeight: FontWeight.w800,
          ),
        ),
        const SizedBox(height: 10),
        Text(
          page.body,
          textAlign: wide ? TextAlign.start : TextAlign.center,
          style: TextStyle(
            fontSize: wide ? 14.5 : 13.5,
            height: 1.5,
            color: scheme.onSurfaceVariant,
          ),
        ),
        const SizedBox(height: 22),
        Row(
          mainAxisAlignment:
              wide ? MainAxisAlignment.start : MainAxisAlignment.center,
          children: [
            Text(
              '${_page + 1}/$total',
              style: TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w700,
                color: scheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(width: 10),
            for (var i = 0; i < total; i++)
              Container(
                width: i == _page ? 18 : 7,
                height: 7,
                margin: const EdgeInsets.symmetric(horizontal: 2.5),
                decoration: BoxDecoration(
                  color: i == _page
                      ? scheme.primary
                      : scheme.outlineVariant,
                  borderRadius: BorderRadius.circular(4),
                ),
              ),
          ],
        ),
        const SizedBox(height: 18),
        SizedBox(
          width: wide ? 340 : double.infinity,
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
        const SizedBox(height: 14),
        _privacyLinks(context, wide),
      ],
    );
  }

  Widget _preview(BuildContext context, int index, bool wide) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      height: wide ? 360 : 240,
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            scheme.primary.withValues(alpha: 0.18),
            scheme.primary.withValues(alpha: 0.04),
          ],
        ),
        borderRadius: BorderRadius.circular(26),
        border: Border.all(color: scheme.primary.withValues(alpha: 0.16)),
      ),
      child: switch (index) {
        0 => _ChatPreview(scheme: scheme),
        1 => _MapPreview(scheme: scheme),
        _ => _OrderPreview(scheme: scheme),
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final pages = _pages(context);
    return Scaffold(
      body: SafeArea(
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(8, 2, 6, 0),
              child: Row(
                children: [
                  TextButton(
                    onPressed: () => widget.onDone(),
                    child: Text(UiText.t(context, 'Masuk')),
                  ),
                  const Spacer(),
                  _languageButton(context),
                  TextButton(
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
                    child: Text(UiText.t(context, 'Lewati')),
                  ),
                ],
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
                      final wide = constraints.maxWidth >= 900;
                      final preview = _preview(context, index, wide);
                      final content = _pageContent(
                        context,
                        pages[index],
                        pages.length,
                        wide,
                      );
                      final top = wide ? 24.0 : 8.0;
                      const bottom = 24.0;
                      final minHeight =
                          constraints.maxHeight - top - bottom;
                      return SingleChildScrollView(
                        padding: EdgeInsets.fromLTRB(
                          wide ? 40 : 24,
                          top,
                          wide ? 40 : 24,
                          bottom,
                        ),
                        child: ConstrainedBox(
                          constraints: BoxConstraints(
                            minHeight: minHeight > 0 ? minHeight : 0,
                          ),
                          child: Center(
                            child: ConstrainedBox(
                              constraints: BoxConstraints(
                                maxWidth: wide ? 1080 : 560,
                              ),
                              child: wide
                                  ? Row(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.center,
                                      children: [
                                        Expanded(child: preview),
                                        const SizedBox(width: 56),
                                        Expanded(child: content),
                                      ],
                                    )
                                  : Column(
                                      children: [
                                        preview,
                                        const SizedBox(height: 26),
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
                  color: scheme.onSurfaceVariant,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

Widget _avatarIcon(IconData icon, ColorScheme scheme, double size) {
  return Container(
    width: size,
    height: size,
    decoration: BoxDecoration(
      color: scheme.primary.withValues(alpha: 0.16),
      shape: BoxShape.circle,
    ),
    child: Icon(icon, size: size * 0.55, color: scheme.primary),
  );
}

class _ChatPreview extends StatelessWidget {
  const _ChatPreview({required this.scheme});

  final ColorScheme scheme;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            _avatarIcon(Icons.storefront, scheme, 30),
            const SizedBox(width: 8),
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Warung Aska',
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    color: scheme.onSurface,
                  ),
                ),
                Text(
                  'Online',
                  style: TextStyle(fontSize: 9, color: scheme.primary),
                ),
              ],
            ),
          ],
        ),
        const Spacer(),
        Align(
          alignment: AlignmentDirectional.centerStart,
          child: _bubble(
            scheme,
            'Halo, pesanan saya sudah siap?',
            incoming: true,
          ),
        ),
        const SizedBox(height: 8),
        Align(
          alignment: AlignmentDirectional.centerEnd,
          child: _bubble(
            scheme,
            'Siap kak, 10 menit lagi 🛵',
            incoming: false,
          ),
        ),
        const Spacer(),
        Align(
          alignment: AlignmentDirectional.centerStart,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
            decoration: BoxDecoration(
              color: scheme.surface.withValues(alpha: 0.7),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Text(
              'sedang mengetik…',
              style: TextStyle(fontSize: 9, color: scheme.onSurfaceVariant),
            ),
          ),
        ),
      ],
    );
  }

  Widget _bubble(ColorScheme scheme, String text, {required bool incoming}) {
    return Container(
      constraints: const BoxConstraints(maxWidth: 220),
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
      decoration: BoxDecoration(
        color: incoming
            ? scheme.surface.withValues(alpha: 0.9)
            : scheme.primary,
        borderRadius: BorderRadiusDirectional.only(
          topStart: const Radius.circular(12),
          topEnd: const Radius.circular(12),
          bottomStart: Radius.circular(incoming ? 3 : 12),
          bottomEnd: Radius.circular(incoming ? 12 : 3),
        ),
      ),
      child: Text(
        text,
        style: TextStyle(
          fontSize: 10.5,
          color: incoming ? scheme.onSurface : scheme.onPrimary,
        ),
      ),
    );
  }
}

class _MapPreview extends StatelessWidget {
  const _MapPreview({required this.scheme});

  final ColorScheme scheme;

  @override
  Widget build(BuildContext context) {
    final road = scheme.outlineVariant.withValues(alpha: 0.55);
    return ClipRRect(
      borderRadius: BorderRadius.circular(18),
      child: Stack(
        children: [
          Positioned.fill(
            child: ColoredBox(
              color: scheme.surface.withValues(alpha: 0.55),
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
                  color: scheme.primary,
                  borderRadius: BorderRadius.circular(4),
                ),
              ),
            ),
          ),
          Positioned(
            left: 145,
            top: 60,
            child: Icon(Icons.location_on, color: scheme.primary, size: 26),
          ),
          Positioned(
            right: 52,
            bottom: 34,
            child: Container(
              width: 18,
              height: 18,
              decoration: BoxDecoration(
                color: scheme.primary,
                shape: BoxShape.circle,
                border: Border.all(color: scheme.surface, width: 2),
              ),
            ),
          ),
          Positioned(
            right: 44,
            bottom: 58,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
              decoration: BoxDecoration(
                color: scheme.surface,
                borderRadius: BorderRadius.circular(8),
                boxShadow: const [
                  BoxShadow(color: Colors.black26, blurRadius: 4),
                ],
              ),
              child: Text(
                '2,1 km · 8 mnt',
                style: TextStyle(
                  fontSize: 9,
                  fontWeight: FontWeight.w700,
                  color: scheme.primary,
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
  const _OrderPreview({required this.scheme});

  final ColorScheme scheme;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: scheme.surface.withValues(alpha: 0.92),
        borderRadius: BorderRadius.circular(16),
        boxShadow: const [
          BoxShadow(color: Colors.black26, blurRadius: 8, offset: Offset(0, 3)),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              _avatarIcon(Icons.storefront, scheme, 28),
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
                  color: scheme.primary.withValues(alpha: 0.14),
                  borderRadius: BorderRadius.circular(6),
                ),
                child: Text(
                  'Mengantar',
                  style: TextStyle(
                    fontSize: 8.5,
                    fontWeight: FontWeight.w800,
                    color: scheme.primary,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          _row('Nasi goreng ×2', 'Rp 30.000', scheme),
          _row('Es teh ×1', 'Rp 5.000', scheme),
          Divider(height: 14, color: scheme.outlineVariant),
          Row(
            children: [
              const Text(
                'Total',
                style: TextStyle(fontSize: 10, fontWeight: FontWeight.w700),
              ),
              const Spacer(),
              Text(
                'Rp 35.000',
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w800,
                  color: scheme.primary,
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
                    color: scheme.primary,
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Text(
                    'Lacak',
                    style: TextStyle(
                      fontSize: 10,
                      fontWeight: FontWeight.w700,
                      color: scheme.onPrimary,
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

  Widget _row(String name, String price, ColorScheme scheme) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 2),
      child: Row(
        children: [
          Expanded(
            child: Text(
              name,
              style: TextStyle(fontSize: 9.5, color: scheme.onSurfaceVariant),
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
