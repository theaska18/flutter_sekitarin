import 'package:file_picker/file_picker.dart';
import 'package:fluent_ui/fluent_ui.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:http/http.dart' as http;

import '../../l10n/ui_text.dart';
import 'app_network_image.dart';
import 'fluent/app_messenger.dart';

/// Standard in-app photo viewer: full-screen black backdrop, pinch-to-zoom
/// (0.5x–4x), download + close buttons, and no extra actions. Use this for
/// every photo preview so the interaction is identical across the app.
Future<void> showPhotoViewer(
  BuildContext context, {
  required String url,
  Map<String, String>? headers,
}) async {
  await Navigator.of(context, rootNavigator: true).push<void>(
    FluentPageRoute<void>(
      builder: (viewerContext) => _PhotoViewer(
        url: url,
        headers: headers,
      ),
    ),
  );
}

class _PhotoViewer extends StatefulWidget {
  const _PhotoViewer({required this.url, this.headers});

  final String url;
  final Map<String, String>? headers;

  @override
  State<_PhotoViewer> createState() => _PhotoViewerState();
}

class _PhotoViewerState extends State<_PhotoViewer> {
  bool _downloading = false;

  String _extensionFor(Uri uri, String? contentType) {
    final segment = uri.pathSegments.isNotEmpty ? uri.pathSegments.last : '';
    final dot = segment.lastIndexOf('.');
    if (dot >= 0 && dot < segment.length - 1) {
      final ext = segment.substring(dot + 1).toLowerCase();
      if (const ['jpg', 'jpeg', 'png', 'gif', 'webp', 'bmp'].contains(ext)) {
        return ext;
      }
    }
    final type = (contentType ?? '').toLowerCase();
    if (type.contains('png')) return 'png';
    if (type.contains('gif')) return 'gif';
    if (type.contains('webp')) return 'webp';
    if (type.contains('jpeg') || type.contains('jpg')) return 'jpg';
    return 'jpg';
  }

  Future<void> _download() async {
    if (_downloading) return;
    setState(() => _downloading = true);
    try {
      final uri = Uri.parse(widget.url);
      final response = await http
          .get(uri, headers: widget.headers)
          .timeout(const Duration(seconds: 30));
      if (response.statusCode >= 400 || response.bodyBytes.isEmpty) {
        throw Exception('download_failed');
      }
      final ext = _extensionFor(uri, response.headers['content-type']);
      final name = 'byderr-${DateTime.now().millisecondsSinceEpoch}.$ext';
      final saved = await FilePicker.platform.saveFile(
        dialogTitle: UiText.t(context, 'Unduh'),
        fileName: name,
        type: FileType.custom,
        allowedExtensions: [ext],
        bytes: response.bodyBytes,
      );
      if (!mounted) return;
      if (saved != null || kIsWeb) {
        showAppToast(context, UiText.t(context, 'Foto tersimpan.'));
      }
    } catch (_) {
      if (mounted) {
        showAppToast(context, UiText.t(context, 'Gagal mengunduh foto.'));
      }
    } finally {
      if (mounted) setState(() => _downloading = false);
    }
  }

  Widget _circleButton({
    required Widget icon,
    required String tooltip,
    required VoidCallback? onPressed,
  }) {
    return Tooltip(
      message: tooltip,
      child: SizedBox(
        width: 40,
        height: 40,
        child: IconButton(
          style: ButtonStyle(
            padding: const WidgetStatePropertyAll(EdgeInsets.zero),
            backgroundColor: WidgetStatePropertyAll(
              Colors.black.withValues(alpha: 0.52),
            ),
            foregroundColor: const WidgetStatePropertyAll(Colors.white),
            shape: WidgetStatePropertyAll(
              RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(20),
                side: BorderSide(
                  color: Colors.white.withValues(alpha: 0.22),
                  width: 0.8,
                ),
              ),
            ),
          ),
          icon: icon,
          onPressed: onPressed,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return ColoredBox(
      color: Colors.black,
      child: Stack(
        fit: StackFit.expand,
        children: [
          LayoutBuilder(
            builder: (context, constraints) {
              final width = constraints.maxWidth;
              final height = constraints.maxHeight;
              return InteractiveViewer(
                minScale: 0.5,
                maxScale: 4,
                boundaryMargin: const EdgeInsets.all(32),
                clipBehavior: Clip.none,
                child: SizedBox(
                  width: width,
                  height: height,
                  child: AppNetworkImage(
                    url: widget.url,
                    headers: widget.headers,
                    width: width,
                    height: height,
                    fit: BoxFit.contain,
                    errorWidget: Center(
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            FluentIcons.photo_error,
                            size: 38,
                            color: Colors.white.withValues(alpha: 0.65),
                          ),
                          const SizedBox(height: 8),
                          Text(
                            UiText.t(context, 'Foto tidak dapat dimuat.'),
                            style: TextStyle(
                              color: Colors.white.withValues(alpha: 0.75),
                              fontSize: 13,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              );
            },
          ),
          Positioned.fill(
            child: IgnorePointer(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [
                      Colors.black.withValues(alpha: 0.45),
                      Colors.transparent,
                      Colors.transparent,
                      Colors.black.withValues(alpha: 0.28),
                    ],
                    stops: const [0, 0.18, 0.82, 1],
                  ),
                ),
              ),
            ),
          ),
          SafeArea(
            child: Align(
              alignment: AlignmentDirectional.topEnd,
              child: Padding(
                padding: const EdgeInsetsDirectional.fromSTEB(8, 8, 8, 0),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    _circleButton(
                      tooltip: UiText.t(context, 'Unduh'),
                      onPressed: _downloading ? null : _download,
                      icon: _downloading
                          ? const SizedBox(
                              width: 16,
                              height: 16,
                              child: ProgressRing(strokeWidth: 1.6),
                            )
                          : const Icon(FluentIcons.download, size: 17),
                    ),
                    const SizedBox(width: 8),
                    _circleButton(
                      tooltip: UiText.t(context, 'Tutup'),
                      onPressed: () => Navigator.of(context).maybePop(),
                      icon: const Icon(FluentIcons.chrome_close, size: 17),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
