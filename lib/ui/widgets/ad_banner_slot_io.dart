import 'dart:io' show Platform;

import 'package:flutter/foundation.dart';
import 'package:fluent_ui/fluent_ui.dart';
import 'package:google_mobile_ads/google_mobile_ads.dart';

import '../../services/ads_service_io.dart';

/// Anchored adaptive banner used on safe screens (profile, feed every 30
/// posts). It sizes itself to the available width.
class AdBannerSlot extends StatefulWidget {
  const AdBannerSlot({super.key, this.active = true});

  final bool active;

  @override
  State<AdBannerSlot> createState() => _AdBannerSlotState();
}

class _AdBannerSlotState extends State<AdBannerSlot> {
  BannerAd? _banner;
  bool _loaded = false;
  bool _loading = false;
  bool _failed = false;

  bool get _supported => !kIsWeb && (Platform.isAndroid || Platform.isIOS);

  Future<void> _load(int width) async {
    if (_loading || _banner != null || width <= 0) return;
    _loading = true;
    try {
      // ignore: deprecated_member_use
      final size = await AdSize.getAnchoredAdaptiveBannerAdSize(
        Orientation.portrait,
        width,
      );
      if (!mounted) return;
      final banner = BannerAd(
        adUnitId: AdsService.bannerUnitId,
        size: size ?? AdSize.banner,
        request: const AdRequest(),
        listener: BannerAdListener(
          onAdLoaded: (_) {
            if (mounted) setState(() => _loaded = true);
          },
          onAdFailedToLoad: (ad, _) {
            ad.dispose();
            if (mounted) {
              setState(() {
                _banner = null;
                _loading = false;
                _failed = true;
              });
            }
          },
        ),
      );
      _banner = banner;
      await banner.load();
    } catch (_) {
      _loading = false;
      _failed = true;
    }
  }

  @override
  void didUpdateWidget(covariant AdBannerSlot oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.active && !widget.active) {
      _banner?.dispose();
      _banner = null;
      _loaded = false;
      _loading = false;
      _failed = false;
    }
  }

  @override
  void dispose() {
    _banner?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (!_supported || !widget.active) return const SizedBox.shrink();
    return LayoutBuilder(
      builder: (context, constraints) {
        final maxWidth = constraints.maxWidth.isFinite
            ? constraints.maxWidth
            : MediaQuery.sizeOf(context).width;
        final width = maxWidth.truncate();
        if (_banner == null && !_loading && !_failed && width > 0) {
          WidgetsBinding.instance.addPostFrameCallback((_) => _load(width));
        }
        if (!_loaded || _banner == null) {
          return const SizedBox.shrink();
        }
        final bannerWidth = _banner!.size.width.toDouble().clamp(0.0, maxWidth);
        return Padding(
          padding: const EdgeInsets.symmetric(vertical: 8),
          child: Center(
            child: SizedBox(
              width: bannerWidth,
              height: _banner!.size.height.toDouble(),
              child: AdWidget(ad: _banner!),
            ),
          ),
        );
      },
    );
  }
}
