import 'dart:typed_data';

import 'package:fluent_ui/fluent_ui.dart';
import 'package:http/http.dart' as http;

import '../../config.dart';
import '../../services/e2ee_service.dart';

/// Downloads and decrypts an E2EE image message in memory.
class E2eeImage extends StatefulWidget {
  const E2eeImage({
    required this.mediaId,
    required this.headers,
    required this.conversationId,
    this.width,
    this.height,
  });

  final int mediaId;
  final Map<String, String>? headers;
  final int conversationId;
  final double? width;
  final double? height;

  @override
  State<E2eeImage> createState() => E2eeImageState();
}

class E2eeImageState extends State<E2eeImage> {
  late Future<Uint8List?> _future = _load();

  Future<Uint8List?> _load() async {
    try {
      final response = await http.get(
        Uri.parse(AppConfig.absoluteUrl('/api/v1/media/${widget.mediaId}')),
        headers: widget.headers,
      ).timeout(const Duration(seconds: 30));
      if (response.statusCode != 200) return null;
      return E2eeService.decryptBytes(widget.conversationId, response.bodyBytes);
    } catch (_) {
      return null;
    }
  }

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: widget.width,
      height: widget.height,
      child: FutureBuilder<Uint8List?>(
        future: _future,
        builder: (context, snapshot) {
          if (snapshot.connectionState != ConnectionState.done) {
            return const Center(
              child: SizedBox(
                width: 18,
                height: 18,
                child: ProgressRing(strokeWidth: 2),
              ),
            );
          }
          final bytes = snapshot.data;
          if (bytes == null) {
            return Container(
              color: const Color(0x1F000000),
              alignment: Alignment.center,
              padding: const EdgeInsets.all(8),
              child: const Icon(FluentIcons.lock, size: 22),
            );
          }
          return Image.memory(
            bytes,
            width: widget.width,
            height: widget.height,
            fit: BoxFit.cover,
            gaplessPlayback: true,
          );
        },
      ),
    );
  }
}


