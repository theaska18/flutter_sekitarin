import 'dart:io';

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:open_filex/open_filex.dart';
import 'package:path_provider/path_provider.dart';
import 'package:provider/provider.dart';

import '../../config.dart';
import '../../l10n/ui_text.dart';
import '../../state/auth_store.dart';
import '../common.dart';

/// List of server-side recordings for one call.
class CallRecordingsScreen extends StatefulWidget {
  const CallRecordingsScreen({super.key, required this.callId});

  final int callId;

  @override
  State<CallRecordingsScreen> createState() => _CallRecordingsScreenState();
}

class _CallRecordingsScreenState extends State<CallRecordingsScreen> {
  List<Map<String, dynamic>> _rows = [];
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final data = await context.read<AuthStore>().api.get(
            'calls/${widget.callId}/recordings',
          );
      final rows = data is Map && data['data'] is List
          ? (data['data'] as List)
              .whereType<Map>()
              .map((e) => Map<String, dynamic>.from(e))
              .toList()
          : <Map<String, dynamic>>[];
      if (!mounted) return;
      setState(() {
        _rows = rows;
        _loading = false;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() => _loading = false);
      showErrorSnack(context, error);
    }
  }

  String _statusLabel(String status) {
    return switch (status) {
      'recording' => UiText.t(context, 'Merekam'),
      'processing' => UiText.t(context, 'Diproses'),
      'completed' => UiText.t(context, 'Selesai'),
      _ => status,
    };
  }

  Future<void> _open(Map<String, dynamic> row) async {
    final url = '${row['file_url'] ?? ''}';
    if (url.isEmpty) return;
    if (kIsWeb) {
      showErrorSnack(
        context,
        UiText.t(context, 'Rekaman hanya dapat dibuka di aplikasi.'),
      );
      return;
    }
    try {
      final api = context.read<AuthStore>().api;
      final token = api.accessToken;
      final response = await http.get(
        Uri.parse(AppConfig.absoluteUrl(url)),
        headers: token == null ? null : {'Authorization': 'Bearer $token'},
      );
      if (response.statusCode != 200) {
        throw Exception('HTTP ${response.statusCode}');
      }
      final dir = await getTemporaryDirectory();
      final file = File('${dir.path}/rekaman-${row['recording_id']}.mp4');
      await file.writeAsBytes(response.bodyBytes, flush: true);
      await OpenFilex.open(file.path);
    } catch (error) {
      if (mounted) {
        showErrorSnack(
          context,
          UiText.t(context, 'Rekaman tidak dapat diunduh.'),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Scaffold(
      appBar: AppBar(title: Text(UiText.t(context, 'Rekaman panggilan'))),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _rows.isEmpty
              ? Center(
                  child: Text(
                    UiText.t(context, 'Belum ada rekaman.'),
                    style: TextStyle(color: scheme.onSurfaceVariant),
                  ),
                )
              : RefreshIndicator(
                  onRefresh: _load,
                  child: ListView.separated(
                    itemCount: _rows.length,
                    separatorBuilder: (_, __) => const Divider(height: 1),
                    itemBuilder: (context, index) {
                      final row = _rows[index];
                      final status = '${row['status'] ?? ''}';
                      final completed = status == 'completed';
                      return ListTile(
                        dense: true,
                        leading: Icon(
                          completed
                              ? Icons.play_circle_outline
                              : Icons.fiber_manual_record,
                          color: status == 'recording'
                              ? scheme.error
                              : scheme.primary,
                        ),
                        title: Text(
                          '${UiText.t(context, 'Rekaman')} #${row['recording_id']}',
                          style: const TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        subtitle: Text(
                          '${timeAgo('${row['created_at'] ?? ''}')} · ${_statusLabel(status)}',
                          style: const TextStyle(fontSize: 11.5),
                        ),
                        trailing: completed
                            ? IconButton(
                                icon: const Icon(Icons.download_outlined, size: 20),
                                tooltip: UiText.t(context, 'Unduh rekaman'),
                                onPressed: () => _open(row),
                              )
                            : null,
                        onTap: completed ? () => _open(row) : null,
                      );
                    },
                  ),
                ),
    );
  }
}
