import 'dart:io';

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:open_filex/open_filex.dart';
import 'package:path_provider/path_provider.dart';
import 'package:url_launcher/url_launcher.dart';

import '../config.dart';
import '../ui/common.dart';
import 'e2ee_service.dart';
import '../l10n/ui_text.dart';

/// Downloads an authenticated chat attachment to a temporary file and opens it
/// with the platform's viewer.
Future<void> openChatMedia(
  BuildContext context,
  int mediaId,
  String? token, {
  String? filename,
  int? e2eeConversationId,
}) async {
  try {
    if (kIsWeb && e2eeConversationId != null) {
      if (context.mounted) {
        showErrorSnack(
          context,
          UiText.t(
            context,
            'Media terenkripsi hanya dapat dibuka di aplikasi.',
          ),
        );
      }
      return;
    }
    if (kIsWeb) {
      final url = AppConfig.absoluteUrl('/api/v1/media/$mediaId');
      final launched = await launchUrl(
        Uri.parse(url),
        webOnlyWindowName: '_blank',
      );
      if (!launched && context.mounted) {
        showErrorSnack(context, 'Lampiran tidak dapat dibuka.');
      }
      return;
    }
    final safeName = (filename == null || filename.trim().isEmpty)
        ? 'lampiran-$mediaId'
        : filename.trim().replaceAll(RegExp(r'[^A-Za-z0-9._-]'), '_');
    final dir = await getTemporaryDirectory();
    final file = File('${dir.path}/$safeName');
    if (!await file.exists() || await file.length() == 0) {
      final request = http.Request(
        'GET',
        Uri.parse(AppConfig.absoluteUrl('/api/v1/media/$mediaId')),
      );
      if (token != null && token.isNotEmpty) {
        request.headers['Authorization'] = 'Bearer $token';
      }
      final response = await request.send();
      if (response.statusCode != 200) {
        throw Exception('Lampiran tidak dapat diunduh.');
      }
      if (e2eeConversationId != null) {
        final encrypted = await response.stream.toBytes();
        final decrypted =
            E2eeService.decryptBytes(e2eeConversationId, encrypted);
        if (decrypted == null) {
          if (context.mounted) {
            showErrorSnack(
              context,
              UiText.t(
                context,
                'Kunci rahasia diperlukan untuk membuka media ini.',
              ),
            );
          }
          return;
        }
        await file.writeAsBytes(decrypted, flush: true);
      } else {
        final sink = file.openWrite();
        await response.stream.pipe(sink);
        await sink.flush();
        await sink.close();
      }
    }
    await OpenFilex.open(file.path);
  } catch (error) {
    if (context.mounted) showErrorSnack(context, error);
  }
}
