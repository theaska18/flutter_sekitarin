import 'dart:io';

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:provider/provider.dart';

import '../../l10n/ui_text.dart';
import '../../state/auth_store.dart';
import '../common.dart';

class CreatePostScreen extends StatefulWidget {
  const CreatePostScreen({super.key});

  @override
  State<CreatePostScreen> createState() => _CreatePostScreenState();
}

class _CreatePostScreenState extends State<CreatePostScreen> {
  final _caption = TextEditingController();
  final _promo = TextEditingController();
  final List<XFile> _images = [];
  bool _busy = false;
  bool _isPromo = false;

  @override
  void dispose() {
    _caption.dispose();
    _promo.dispose();
    super.dispose();
  }

  /// Promo only exists for business accounts; personal posts never show it.
  bool get _businessAccount {
    final account = context.read<AuthStore>().activeAccount;
    final type = account?['type_code'];
    return type != null && '$type' != 'personal';
  }

  Future<void> _pick() async {
    if (_images.length >= 5) return;
    final picked = await ImagePicker().pickMultiImage(
      imageQuality: 85,
      maxWidth: 1600,
    );
    if (picked.isEmpty) return;
    setState(() {
      _images.addAll(picked.take(5 - _images.length));
    });
  }

  Future<void> _submit() async {
    final caption = _caption.text.trim();
    if (caption.isEmpty && _images.isEmpty) {
      showErrorSnack(
          context, UiText.t(context, 'Isi caption atau pilih foto.'));
      return;
    }
    setState(() => _busy = true);
    final api = context.read<AuthStore>().api;
    try {
      final mediaIds = <int>[];
      for (final image in _images) {
        final media = await api.uploadFile(
          'media',
          filePath: image.path,
          purpose: 'post',
        );
        final payload = media['media'];
        if (payload is Map && payload['media_id'] != null) {
          mediaIds.add(payload['media_id'] as int);
        }
      }
      final business = _businessAccount;
      await api.post('posts', {
        'caption': caption,
        'media_ids': mediaIds,
        'is_promo': business && _isPromo,
        'promo_text': business && _isPromo ? _promo.text.trim() : '',
      });
      if (mounted) Navigator.of(context).pop(true);
    } catch (error) {
      if (mounted) showErrorSnack(context, error);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final account = context.watch<AuthStore>().activeAccount;
    final business = account?['type_code'] != null &&
        '${account!['type_code']}' != 'personal';
    return Scaffold(
      appBar: AppBar(
        title: Text(UiText.t(context, 'Buat Post')),
        actions: [
          TextButton(
            onPressed: _busy ? null : _submit,
            child: _busy
                ? const SizedBox(
                    width: 16,
                    height: 16,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : Text(UiText.t(context, 'Bagikan')),
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Text(UiText.t(context, 'Posting sebagai {0}', [accountName(account)]),
              style: Theme.of(context).textTheme.labelLarge),
          const SizedBox(height: 12),
          TextField(
            controller: _caption,
            minLines: 4,
            maxLines: 8,
            maxLength: 2200,
            decoration: InputDecoration(
              hintText: UiText.t(context, 'Apa yang terjadi di sekitar?'),
              alignLabelWithHint: true,
            ),
          ),
          if (business) ...[
            const SizedBox(height: 4),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              value: _isPromo,
              onChanged: (value) => setState(() => _isPromo = value),
              title: Text(UiText.t(context, 'Promo')),
              subtitle: const Text(''),
            ),
            if (_isPromo)
              TextField(
                controller: _promo,
                maxLength: 80,
                decoration: InputDecoration(
                  labelText: UiText.t(context, 'Teks promo (opsional)'),
                ),
              ),
          ],
          const SizedBox(height: 12),
          if (_images.isNotEmpty)
            SizedBox(
              height: 118,
              child: ReorderableListView.builder(
                scrollDirection: Axis.horizontal,
                itemCount: _images.length,
                onReorder: (oldIndex, newIndex) {
                  setState(() {
                    if (newIndex > oldIndex) newIndex--;
                    final image = _images.removeAt(oldIndex);
                    _images.insert(newIndex, image);
                  });
                },
                itemBuilder: (context, index) {
                  final image = _images[index];
                  return Padding(
                    key: ValueKey(image.path),
                    padding: const EdgeInsets.only(right: 8, top: 8),
                    child: Stack(
                      clipBehavior: Clip.none,
                      children: [
                        ClipRRect(
                          borderRadius: BorderRadius.circular(12),
                          child: Image.file(
                            File(image.path),
                            width: 100,
                            height: 110,
                            fit: BoxFit.cover,
                            frameBuilder: (context, child, frame, sync) {
                              if (sync || frame != null) return child;
                              return const SizedBox(
                                width: 100,
                                height: 110,
                                child: ColoredBox(
                                  color: Colors.black12,
                                  child: Center(
                                    child: SizedBox(
                                      width: 20,
                                      height: 20,
                                      child: CircularProgressIndicator(
                                        strokeWidth: 2,
                                      ),
                                    ),
                                  ),
                                ),
                              );
                            },
                          ),
                        ),
                        Positioned(
                          left: 4,
                          top: 4,
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 6, vertical: 2),
                            decoration: BoxDecoration(
                              color: Colors.black54,
                              borderRadius: BorderRadius.circular(10),
                            ),
                            child: Text(
                              '${index + 1}',
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 11,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                        ),
                        Positioned(
                          right: -6,
                          top: -6,
                          child: IconButton(
                            visualDensity: VisualDensity.compact,
                            iconSize: 18,
                            icon: const Icon(Icons.cancel, color: Colors.red),
                            tooltip: UiText.t(context, 'Hapus foto'),
                            onPressed: _busy
                                ? null
                                : () => setState(() => _images.removeAt(index)),
                          ),
                        ),
                      ],
                    ),
                  );
                },
              ),
            ),
          const SizedBox(height: 12),
          OutlinedButton.icon(
            onPressed: _busy ? null : _pick,
            icon: const Icon(Icons.photo_library_outlined),
            label: Text(
              UiText.t(context, _images.isEmpty ? 'Pilih foto' : 'Tambah foto'),
            ),
          ),
          const SizedBox(height: 8),
          Text(
            UiText.t(
              context,
              'Maksimal 5 foto. Tahan & geser thumbnail untuk mengatur urutan. '
              'Post tampil untuk kontak dan akun dalam radius 2 km.',
            ),
            style: Theme.of(context).textTheme.bodySmall,
          ),
        ],
      ),
    );
  }
}
