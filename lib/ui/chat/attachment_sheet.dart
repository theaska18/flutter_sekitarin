import 'dart:typed_data';

import 'package:flutter/foundation.dart' show ValueListenable, kIsWeb;

import 'package:photo_manager/photo_manager.dart';

import '../../l10n/ui_text.dart';
import '../theme.dart';
import 'package:fluent_ui/fluent_ui.dart';

/// Chat attachment picker: a compact action grid followed by the device
/// gallery, which loads progressively as the sheet is dragged up/scrolled.
///
/// Pops with `{'action': ..., 'asset': AssetEntity?}`.
class AttachmentSheet extends StatefulWidget {
  const AttachmentSheet({
    super.key,
    this.scrollController,
    this.sheetSize,
    this.sheetController,
  });

  final ScrollController? scrollController;
  final DraggableScrollableController? sheetController;

  /// Current sheet fraction (0..1). The action grid collapses smoothly as the
  /// sheet is dragged up so the gallery can fill the screen.
  final ValueListenable<double>? sheetSize;

  @override
  State<AttachmentSheet> createState() => _AttachmentSheetState();
}

class _AttachmentSheetState extends State<AttachmentSheet>
    with WidgetsBindingObserver {
  static const int _pageSize = 60;
  bool? _wasWide;

  final List<AssetEntity> _photos = [];
  AssetPathEntity? _album;
  int _page = 0;
  bool _loading = true;
  bool _loadingMore = false;
  bool _hasMore = true;
  final Map<String, Future<Uint8List?>> _thumbs = {};
  final Set<String> _selected = {};

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    widget.scrollController?.addListener(_onScroll);
    if (kIsWeb) {
      _loading = false;
      _hasMore = false;
    } else {
      _loadMore();
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final media = MediaQuery.sizeOf(context);
    _wasWide ??= media.width > media.height && media.width >= 520;
  }

  @override
  void didChangeMetrics() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final media = MediaQuery.sizeOf(context);
      final wide = media.width > media.height && media.width >= 520;
      if (_wasWide == wide) return;
      _wasWide = wide;
      final controller = widget.sheetController;
      if (controller != null && controller.isAttached) {
        controller.jumpTo(wide ? 0.92 : 0.42);
      }
    });
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    widget.scrollController?.removeListener(_onScroll);
    super.dispose();
  }

  void _onScroll() {
    final controller = widget.scrollController;
    if (controller == null || !controller.hasClients) return;
    if (controller.position.extentAfter < 600) _loadMore();
  }

  Future<void> _loadMore() async {
    if (_loadingMore || !_hasMore) return;
    setState(() => _loadingMore = true);
    try {
      if (_album == null) {
        final permission = await PhotoManager.requestPermissionExtend();
        if (!permission.hasAccess) {
          if (mounted) {
            setState(() {
              _loading = false;
              _hasMore = false;
            });
          }
          return;
        }
        final albums = await PhotoManager.getAssetPathList(
          type: RequestType.image,
          onlyAll: true,
        );
        if (albums.isEmpty) {
          if (mounted) {
            setState(() {
              _loading = false;
              _hasMore = false;
            });
          }
          return;
        }
        _album = albums.first;
      }
      final batch =
          await _album!.getAssetListPaged(page: _page, size: _pageSize);
      if (!mounted) return;
      setState(() {
        _photos.addAll(batch);
        _page += 1;
        _loading = false;
        _hasMore = batch.length == _pageSize;
      });
    } catch (_) {
      if (mounted) {
        setState(() {
          _loading = false;
          _hasMore = false;
        });
      }
    } finally {
      if (mounted) setState(() => _loadingMore = false);
    }
  }

  Future<Uint8List?> _thumb(AssetEntity asset) {
    return _thumbs.putIfAbsent(
      asset.id,
      () => asset.thumbnailDataWithSize(const ThumbnailSize.square(160)),
    );
  }

  void _pick(String action) {
    Navigator.of(context).pop({
      'action': kIsWeb && action == 'photo' ? 'web_photos' : action,
    });
  }

  @override
  Widget build(BuildContext context) {
    final media = MediaQuery.sizeOf(context);
    final wide = media.width > media.height && media.width >= 520;
    final size = widget.sheetSize;
    if (size != null && !wide) {
      return ValueListenableBuilder<double>(
        valueListenable: size,
        builder: (context, value, _) => _buildBody(
          context,
          ((0.62 - value) / 0.20).clamp(0.0, 1.0),
          wide: false,
        ),
      );
    }
    return _buildBody(context, 1, wide: wide);
  }

  Widget _dragHandle(BuildContext context, _Cs scheme) {
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onVerticalDragUpdate: (details) {
        final controller = widget.sheetController;
        if (controller == null || !controller.isAttached) return;
        final height = MediaQuery.sizeOf(context).height;
        final next = (controller.size - details.delta.dy / height)
            .clamp(0.30, 0.94);
        controller.jumpTo(next);
      },
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 8),
        child: Center(
          child: Container(
            width: 40,
            height: 4,
            decoration: BoxDecoration(
              color: scheme.onSurfaceVariant.withValues(alpha: 0.35),
              borderRadius: BorderRadius.circular(2),
            ),
          ),
        ),
      ),
    );
  }

  Widget _actionTile(
    BuildContext context,
    _Cs scheme,
    (String, IconData, Color, String) action, {
    bool compact = false,
  }) {
    final dark = FluentTheme.of(context).brightness == Brightness.dark;
    final tint = action.$3;
    final circleSize = compact ? 32.0 : 38.0;
    return HoverButton(
      onPressed: () => _pick(action.$1),
      builder: (context, states) {
        final active = states.isHovered || states.isPressed;
        return Container(
          decoration: BoxDecoration(
            color: active
                ? scheme.surfaceContainerHighest.withValues(alpha: 0.65)
                : Colors.transparent,
            borderRadius: BorderRadius.circular(8),
          ),
          alignment: Alignment.center,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: circleSize,
                height: circleSize,
                decoration: BoxDecoration(
                  color: tint.withValues(alpha: dark ? 0.24 : 0.13),
                  shape: BoxShape.circle,
                ),
                child: Icon(
                  action.$2,
                  size: compact ? 17 : 20,
                  color: tint,
                ),
              ),
              SizedBox(height: compact ? 3 : 5),
              Text(
                action.$4,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: compact ? 11.0 : 11.5,
                  fontWeight: FontWeight.w500,
                  color: scheme.onSurface,
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _actionGrid(
    BuildContext context,
    _Cs scheme, {
    required int columns,
    required double aspect,
    bool compact = false,
  }) {
    final actions = <(String, IconData, Color, String)>[
      ('photo', FluentIcons.picture_library, context.sekitar.info,
          UiText.t(context, 'Foto')),
      ('camera', FluentIcons.camera, context.sekitar.muted,
          UiText.t(context, 'Kamera')),
      ('location', FluentIcons.location_outline, context.sekitar.success,
          UiText.t(context, 'Lokasi')),
      ('contact', FluentIcons.contact, context.sekitar.accent,
          UiText.t(context, 'Kontak')),
      ('file', FluentIcons.document, context.sekitar.info,
          UiText.t(context, 'File')),
      ('poll', FluentIcons.bar_chart_vertical, context.sekitar.warningStrong,
          UiText.t(context, 'Poll')),
      ('code', FluentIcons.code, context.sekitar.accent,
          UiText.t(context, 'Kode')),
      ('sticker', FluentIcons.emoji, context.sekitar.accent,
          UiText.t(context, 'Stiker')),
      ('gif', FluentIcons.gif, context.sekitar.accent, 'GIF'),
    ];
    return GridView.count(
      crossAxisCount: columns,
      shrinkWrap: true,
      padding: EdgeInsets.zero,
      physics: const NeverScrollableScrollPhysics(),
      mainAxisSpacing: 4,
      crossAxisSpacing: 4,
      childAspectRatio: aspect,
      children: [
        for (final action in actions)
          _actionTile(context, scheme, action, compact: compact),
      ],
    );
  }

  Widget _recentHeader(BuildContext context, _Cs scheme) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(14, 8, 14, 6),
      child: Row(
        children: [
          Text(
            UiText.t(context, 'Foto terbaru'),
            style: TextStyle(
              fontSize: 12.5,
              fontWeight: FontWeight.w600,
              color: scheme.onSurfaceVariant,
            ),
          ),
          const Spacer(),
          if (_loadingMore)
            const SizedBox(
              width: 12,
              height: 12,
              child: ProgressRing(strokeWidth: 2),
            ),
        ],
      ),
    );
  }

  Widget _selectionBar(BuildContext context, _Cs scheme) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 0, 12, 4),
      child: Row(
        children: [
          SizedBox(
            height: 34,
            child: Button(
              style: _buttonStyle(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 5,
                ),
              ),
              onPressed: () => Navigator.of(context).pop(),
              child: _btnChild(
                const Icon(FluentIcons.cancel, size: 15),
                Text(
                  UiText.t(context, 'Tutup'),
                  style: const TextStyle(fontSize: 12),
                ),
              ),
            ),
          ),
          const Spacer(),
          if (_selected.isNotEmpty)
            SizedBox(
              height: 34,
              child: FilledButton(
                style: _buttonStyle(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 5,
                  ),
                ),
                onPressed: () {
                  final assets = _photos
                      .where((a) => _selected.contains(a.id))
                      .toList();
                  Navigator.of(context).pop({
                    'action': 'photos',
                    'assets': assets,
                  });
                },
                child: _btnChild(
                  const Icon(FluentIcons.send, size: 14),
                  Text(
                    '${UiText.t(context, 'Kirim')} (${_selected.length})',
                    style: const TextStyle(fontSize: 12),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _webGallerySliver(
    BuildContext context,
    _Cs scheme,
    double bottomInset,
  ) {
    return SliverFillRemaining(
      hasScrollBody: false,
      child: Padding(
        padding: EdgeInsets.fromLTRB(20, 8, 20, 16 + bottomInset),
        child: Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 52,
                height: 52,
                decoration: BoxDecoration(
                  color: scheme.surfaceContainerHighest.withValues(alpha: 0.7),
                  shape: BoxShape.circle,
                ),
                child: Icon(
                  FluentIcons.picture_library,
                  size: 24,
                  color: scheme.primary,
                ),
              ),
              const SizedBox(height: 10),
              Text(
                UiText.t(context, 'Pilih dari galeri'),
                style: TextStyle(
                  fontSize: 13.5,
                  fontWeight: FontWeight.w600,
                  color: scheme.onSurface,
                ),
              ),
              const SizedBox(height: 10),
              FilledButton(
                onPressed: () =>
                    Navigator.of(context).pop({'action': 'web_photos'}),
                child: _btnChild(
                  const Icon(FluentIcons.picture_library, size: 16),
                  Text(UiText.t(context, 'Pilih dari galeri')),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  List<Widget> _gallerySlivers(
    BuildContext context,
    _Cs scheme,
    double bottomInset,
  ) {
    if (kIsWeb) return [_webGallerySliver(context, scheme, bottomInset)];
    return [
      SliverToBoxAdapter(child: _recentHeader(context, scheme)),
      if (_loading && _photos.isEmpty)
        const SliverToBoxAdapter(
          child: Padding(
            padding: EdgeInsets.symmetric(vertical: 24),
            child: Center(
              child: SizedBox(
                width: 20,
                height: 20,
                child: ProgressRing(strokeWidth: 2),
              ),
            ),
          ),
        )
      else
        SliverGrid(
          gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: 4,
            mainAxisSpacing: 3,
            crossAxisSpacing: 3,
          ),
          delegate: SliverChildBuilderDelegate(
            (context, index) {
              final asset = _photos[index];
              final isSelected = _selected.contains(asset.id);
              return GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: () {
                  setState(() {
                    if (isSelected) {
                      _selected.remove(asset.id);
                    } else {
                      _selected.add(asset.id);
                    }
                  });
                },
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    ClipRRect(
                      borderRadius: BorderRadius.circular(6),
                      child: FutureBuilder<Uint8List?>(
                        future: _thumb(asset),
                        builder: (context, snapshot) {
                          final data = snapshot.data;
                          if (data == null) {
                            return ColoredBox(
                                color: scheme.surfaceContainerHighest);
                          }
                          return Image.memory(
                            data,
                            fit: BoxFit.cover,
                            filterQuality: FilterQuality.low,
                            gaplessPlayback: true,
                          );
                        },
                      ),
                    ),
                    if (isSelected)
                      Container(
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(6),
                          color: scheme.primary.withValues(alpha: 0.25),
                          border: Border.all(
                            color: scheme.primary,
                            width: 2,
                          ),
                        ),
                      ),
                    Positioned(
                      top: 4,
                      right: 4,
                      child: Container(
                        width: 19,
                        height: 19,
                        decoration: BoxDecoration(
                          color: isSelected
                              ? scheme.primary
                              : Colors.black.withValues(alpha: 0.25),
                          shape: BoxShape.circle,
                          border: Border.all(color: Colors.white, width: 1),
                        ),
                        child: isSelected
                            ? Icon(FluentIcons.check_mark,
                                size: 12, color: scheme.onPrimary)
                            : null,
                      ),
                    ),
                  ],
                ),
              );
            },
            childCount: _photos.length,
          ),
        ),
      if (_loadingMore)
        const SliverToBoxAdapter(
          child: Padding(
            padding: EdgeInsets.symmetric(vertical: 10),
            child: Center(
              child: SizedBox(
                width: 18,
                height: 18,
                child: ProgressRing(strokeWidth: 2),
              ),
            ),
          ),
        ),
      SliverToBoxAdapter(child: SizedBox(height: 6 + bottomInset)),
    ];
  }

  Widget _buildBody(BuildContext context, double actionsFactor,
      {bool wide = false}) {
    final scheme = _schemeOf(context);
    final expanded = !wide && actionsFactor <= 0.01;
    final showBar = _selected.isNotEmpty || expanded;
    final bottomInset = MediaQuery.paddingOf(context).bottom;

    final body = wide
        ? Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              SizedBox(
                width: 240,
                child: SingleChildScrollView(
                  padding: EdgeInsets.fromLTRB(10, 2, 10, 10 + bottomInset),
                  child: _actionGrid(
                    context,
                    scheme,
                    columns: 2,
                    aspect: 2.16,
                    compact: true,
                  ),
                ),
              ),
              Container(
                width: 1,
                color: scheme.outlineVariant.withValues(alpha: 0.65),
              ),
              Expanded(
                child: CustomScrollView(
                  controller: widget.scrollController,
                  slivers: _gallerySlivers(context, scheme, bottomInset),
                ),
              ),
            ],
          )
        : CustomScrollView(
            controller: widget.scrollController,
            slivers: [
              if (actionsFactor > 0.01)
                SliverToBoxAdapter(
                  child: ClipRect(
                    child: Align(
                      alignment: Alignment.topCenter,
                      heightFactor: actionsFactor,
                      child: Opacity(
                        opacity: actionsFactor,
                        child: Padding(
                          padding: const EdgeInsets.fromLTRB(10, 0, 10, 2),
                          child: _actionGrid(
                            context,
                            scheme,
                            columns: 4,
                            aspect: 1.25,
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ..._gallerySlivers(context, scheme, bottomInset),
            ],
          );

    return Column(
      children: [
        _dragHandle(context, scheme),
        if (showBar) _selectionBar(context, scheme),
        Expanded(child: body),
      ],
    );
  }
}

class _Cs {
  _Cs(BuildContext context) : _t = FluentTheme.of(context) {
    _p = context.sekitar;
  }
  final FluentThemeData _t;
  late final SekitarColors _p;
  Color get primary => _t.accentColor.normal;
  Color get onPrimary => _t.accentColor.basedOnLuminance();
  Color get primaryContainer => _t.accentColor.normal.withValues(alpha: 0.16);
  Color get onPrimaryContainer => _t.resources.textFillColorPrimary;
  Color get secondary => _t.accentColor.normal;
  Color get secondaryContainer => _t.accentColor.normal.withValues(alpha: 0.12);
  Color get onSecondaryContainer => _t.resources.textFillColorPrimary;
  Color get tertiary => _p.accent;
  Color get tertiaryContainer => _p.accent.withValues(alpha: 0.14);
  Color get onTertiaryContainer => _t.resources.textFillColorPrimary;
  Color get surface => _t.micaBackgroundColor;
  Color get onSurface => _t.resources.textFillColorPrimary;
  Color get onSurfaceVariant => _t.resources.textFillColorSecondary;
  Color get surfaceContainer => _t.cardColor;
  Color get surfaceContainerLow => _t.resources.cardBackgroundFillColorSecondary;
  Color get surfaceContainerHigh => _t.resources.cardBackgroundFillColorDefault;
  Color get surfaceContainerHighest => _t.resources.controlFillColorSecondary;
  Color get outline => _t.resources.controlStrokeColorDefault;
  Color get outlineVariant => _t.resources.dividerStrokeColorDefault;
  Color get error => _p.danger;
  Color get onError => Colors.white;
  Color get errorContainer => _p.dangerContainer;
  Color get onErrorContainer => _p.onDangerContainer;
  Color get shadow => _t.shadowColor;
  Color get inverseSurface => _t.brightness == Brightness.dark ? const Color(0xFFE8E8E8) : const Color(0xFF2B2B2B);
  Color get onInverseSurface => _t.brightness == Brightness.dark ? const Color(0xFF1A1A1A) : const Color(0xFFFFFFFF);
}

_Cs _schemeOf(BuildContext context) => _Cs(context);


ButtonStyle _buttonStyle({
  EdgeInsetsGeometry? padding, BorderSide? side,
}) {
  return ButtonStyle(
    padding: padding != null ? WidgetStatePropertyAll(padding) : null,
    shape: WidgetStatePropertyAll(
      RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(4),
        side: side ?? BorderSide.none,
      ),
    ),
  );
}

Widget _btnChild(Widget? icon, Widget? label) {
  return Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      if (icon != null) icon,
      if (icon != null && label != null) const SizedBox(width: 6),
      if (label != null) Flexible(child: label),
    ],
  );
}
