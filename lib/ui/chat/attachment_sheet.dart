import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:photo_manager/photo_manager.dart';

import '../../l10n/ui_text.dart';

/// Chat attachment picker: a compact grid of actions plus the newest photos
/// from the device gallery.
///
/// Pops with `{'action': ..., 'asset': AssetEntity?}`.
class AttachmentSheet extends StatefulWidget {
  const AttachmentSheet({super.key});

  @override
  State<AttachmentSheet> createState() => _AttachmentSheetState();
}

class _AttachmentSheetState extends State<AttachmentSheet> {
  List<AssetEntity> _photos = const [];
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _loadPhotos();
  }

  Future<void> _loadPhotos() async {
    try {
      final permission = await PhotoManager.requestPermissionExtend();
      if (!permission.hasAccess) {
        if (mounted) setState(() => _loading = false);
        return;
      }
      final albums = await PhotoManager.getAssetPathList(
        type: RequestType.image,
        onlyAll: true,
      );
      if (albums.isEmpty) {
        if (mounted) setState(() => _loading = false);
        return;
      }
      final assets = await albums.first.getAssetListPaged(page: 0, size: 48);
      if (mounted) {
        setState(() {
          _photos = assets;
          _loading = false;
        });
      }
    } catch (_) {
      if (mounted) setState(() => _loading = false);
    }
  }

  void _pick(String action) {
    Navigator.of(context).pop({'action': action});
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final actions = <(String, IconData, Color, String)>[
      ('photo', Icons.photo_library_outlined, const Color(0xFF2563EB),
          UiText.t(context, 'Foto')),
      ('camera', Icons.photo_camera_outlined, const Color(0xFF64748B),
          UiText.t(context, 'Kamera')),
      ('location', Icons.location_on_outlined, const Color(0xFF16A34A),
          UiText.t(context, 'Lokasi')),
      ('contact', Icons.person_outline, const Color(0xFF4F46E5),
          UiText.t(context, 'Kontak')),
      ('file', Icons.insert_drive_file_outlined, const Color(0xFF0EA5E9),
          UiText.t(context, 'File')),
      ('poll', Icons.bar_chart, const Color(0xFFD97706),
          UiText.t(context, 'Poll')),
    ];
    return SafeArea(
      top: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(10, 0, 10, 10),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            GridView.count(
              crossAxisCount: 4,
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              mainAxisSpacing: 4,
              crossAxisSpacing: 4,
              childAspectRatio: 1.15,
              children: [
                for (final action in actions)
                  InkWell(
                    borderRadius: BorderRadius.circular(12),
                    onTap: () => _pick(action.$1),
                    child: Column(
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
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 6),
            if (_loading)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 18),
                child: SizedBox(
                  width: 20,
                  height: 20,
                  child: CircularProgressIndicator(strokeWidth: 2),
                ),
              )
            else if (_photos.isNotEmpty)
              SizedBox(
                height: 82,
                child: GridView.builder(
                  scrollDirection: Axis.vertical,
                  padding: EdgeInsets.zero,
                  gridDelegate:
                      const SliverGridDelegateWithFixedCrossAxisCount(
                    crossAxisCount: 4,
                    mainAxisSpacing: 3,
                    crossAxisSpacing: 3,
                  ),
                  itemCount: _photos.length > 4 ? 4 : _photos.length,
                  itemBuilder: (context, index) {
                    final asset = _photos[index];
                    return InkWell(
                      onTap: () => Navigator.of(context)
                          .pop({'action': 'photo', 'asset': asset}),
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(6),
                        child: FutureBuilder<Uint8List?>(
                          future: asset.thumbnailDataWithSize(
                            const ThumbnailSize.square(180),
                          ),
                          builder: (context, snapshot) {
                            final data = snapshot.data;
                            if (data == null) {
                              return ColoredBox(color: scheme.surfaceContainerHighest);
                            }
                            return Image.memory(
                              data,
                              fit: BoxFit.cover,
                              filterQuality: FilterQuality.low,
                            );
                          },
                        ),
                      ),
                    );
                  },
                ),
              ),
          ],
        ),
      ),
    );
  }
}
