import 'dart:typed_data';

import 'package:flutter/foundation.dart' show ValueListenable;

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

class _AttachmentSheetState extends State<AttachmentSheet> {
  static const int _pageSize = 60;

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
    widget.scrollController?.addListener(_onScroll);
    _loadMore();
  }

  @override
  void dispose() {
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
    Navigator.of(context).pop({'action': action});
  }

  @override
  Widget build(BuildContext context) {
    final size = widget.sheetSize;
    if (size != null) {
      return ValueListenableBuilder<double>(
        valueListenable: size,
        builder: (context, value, _) => _buildBody(
          context,
          ((0.62 - value) / 0.20).clamp(0.0, 1.0),
        ),
      );
    }
    return _buildBody(context, 1);
  }

  Widget _buildBody(BuildContext context, double actionsFactor) {
    final scheme = _schemeOf(context);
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
      ('sticker', FluentIcons.emoji, context.sekitar.accent,
          UiText.t(context, 'Stiker')),
      ('gif', FluentIcons.gif, context.sekitar.accent, 'GIF'),
    ];
    final expanded = actionsFactor <= 0.01;
    final showBar = expanded || _selected.isNotEmpty;
    return SafeArea(
      top: false,
      child: Column(
        children: [
          GestureDetector(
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
              padding: const EdgeInsets.symmetric(vertical: 6),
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
          ),
          if (showBar)
            Padding(
              padding: const EdgeInsets.fromLTRB(10, 0, 10, 4),
              child: Row(
                children: [
                  OutlinedButton(style: _buttonStyle(
                      minimumSize: const Size(0, 44),
                      padding: const EdgeInsets.symmetric(horizontal: 10),
                      visualDensity: VisualDensity.compact,
                      side: BorderSide(color: scheme.outlineVariant),
                    ), onPressed: () => Navigator.of(context).pop(), child: _btnChild(const Icon(FluentIcons.cancel, size: 17), Text(
                      UiText.t(context, 'Tutup'),
                      style: const TextStyle(fontSize: 12.5),
                    ))),
                  const Spacer(),
                  if (_selected.isNotEmpty)
                    FilledButton(style: _buttonStyle(
                        minimumSize: const Size(0, 44),
                        padding: const EdgeInsets.symmetric(horizontal: 12),
                        visualDensity: VisualDensity.compact,
                      ), onPressed: () {
                        final assets = _photos
                            .where((a) => _selected.contains(a.id))
                            .toList();
                        Navigator.of(context).pop({
                          'action': 'photos',
                          'assets': assets,
                        });
                      }, child: _btnChild(const Icon(FluentIcons.send, size: 16), Text(
                        '${UiText.t(context, 'Kirim')} (${_selected.length})',
                        style: const TextStyle(fontSize: 12.5),
                      ))),
                ],
              ),
            ),
          Expanded(
            child: CustomScrollView(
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
              padding: const EdgeInsets.fromLTRB(8, 0, 8, 2),
              child: GridView.count(
                crossAxisCount: 4,
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                mainAxisSpacing: 2,
                crossAxisSpacing: 2,
                childAspectRatio: 1.15,
                children: [
                  for (final action in actions)
                    GestureDetector(onTap: () => _pick(action.$1), child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Container(
                            width: 40,
                            height: 40,
                            decoration: BoxDecoration(
                              color: action.$3.withValues(alpha: 0.14),
                              shape: BoxShape.circle,
                            ),
                            child: Icon(action.$2, size: 21, color: action.$3),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            action.$4,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(fontSize: 10.5),
                          ),
                        ],
                      )),
                ],
              ),
            ),
                  ),
                ),
              ),
            ),
          if (actionsFactor > 0.01)
          SliverToBoxAdapter(
            child: Opacity(
              opacity: actionsFactor,
              child: Padding(
              padding: const EdgeInsets.fromLTRB(10, 6, 10, 4),
              child: Row(
                children: [
                  Text(
                    UiText.t(context, 'Foto terbaru'),
                    style: TextStyle(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w700,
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
            ),
            ),
          ),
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
                  return GestureDetector(onTap: () {
                      setState(() {
                        if (isSelected) {
                          _selected.remove(asset.id);
                        } else {
                          _selected.add(asset.id);
                        }
                      });
                    }, child: Stack(
                      fit: StackFit.expand,
                      children: [
                        ClipRRect(
                          borderRadius: BorderRadius.circular(5),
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
                              borderRadius: BorderRadius.circular(5),
                              color: scheme.primary.withValues(alpha: 0.25),
                              border: Border.all(
                                color: scheme.primary,
                                width: 2,
                              ),
                            ),
                          ),
                        Positioned(
                          top: 3,
                          right: 3,
                          child: Container(
                            width: 18,
                            height: 18,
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
                    ));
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
          const SliverToBoxAdapter(child: SizedBox(height: 8)),
        ],
            ),
          ),
        ],
      ),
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
  Size? minimumSize, EdgeInsetsGeometry? padding, BorderSide? side, VisualDensity? visualDensity,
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
