import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../config.dart';
import '../../l10n/business_types.dart';
import '../../l10n/ui_text.dart';
import '../../state/auth_store.dart';
import '../chat/chat_room_screen.dart';
import '../common.dart';
import '../map/directions_screen.dart';
import '../../services/direction_service.dart';
import '../widgets/account_avatar.dart';
import '../widgets/app_network_image.dart';
import '../feed/post_detail_screen.dart';
import 'create_order_screen.dart';

class ProviderScreen extends StatefulWidget {
  const ProviderScreen({
    super.key,
    required this.accountId,
    this.initialName,
  });

  final int accountId;
  final String? initialName;

  @override
  State<ProviderScreen> createState() => _ProviderScreenState();
}

class _ProviderScreenState extends State<ProviderScreen> {
  Map<String, dynamic>? _account;
  List<Map<String, dynamic>> _services = [];
  List<Map<String, dynamic>> _posts = [];
  List<Map<String, dynamic>> _reviews = [];
  Map<String, dynamic>? _reviewSummary;
  Map<String, dynamic>? _myReview;
  bool _canReview = false;
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final api = context.read<AuthStore>().api;
    try {
      final results = await Future.wait([
        api.get('accounts/${widget.accountId}'),
        api.get('accounts/${widget.accountId}/services'),
        api.get('accounts/${widget.accountId}/posts'),
        api.get('accounts/${widget.accountId}/reviews'),
      ]);
      final accountData = results[0];
      final serviceData = results[1];
      final postData = results[2];
      final reviewData = results[3];
      if (!mounted) return;
      setState(() {
        _account = accountData is Map && accountData['account'] is Map
            ? Map<String, dynamic>.from(accountData['account'] as Map)
            : null;
        _services = serviceData is Map && serviceData['data'] is List
            ? (serviceData['data'] as List)
                .whereType<Map>()
                .map((item) => Map<String, dynamic>.from(item))
                .toList()
            : [];
        _posts = postData is Map && postData['data'] is List
            ? (postData['data'] as List)
                .whereType<Map>()
                .map((item) => Map<String, dynamic>.from(item))
                .toList()
            : [];
        _reviews = reviewData is Map && reviewData['data'] is List
            ? (reviewData['data'] as List)
                .whereType<Map>()
                .map((item) => Map<String, dynamic>.from(item))
                .toList()
            : [];
        _reviewSummary = reviewData is Map && reviewData['summary'] is Map
            ? Map<String, dynamic>.from(reviewData['summary'] as Map)
            : null;
        _myReview = reviewData is Map && reviewData['mine'] is Map
            ? Map<String, dynamic>.from(reviewData['mine'] as Map)
            : null;
        _canReview = reviewData is Map && reviewData['can_review'] == true;
      });
    } catch (error) {
      if (mounted) showErrorSnack(context, error);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _chat() async {
    try {
      final auth = context.read<AuthStore>();
      final data = await auth.api.post('conversations', {
        'type': 'direct',
        'account_id': widget.accountId,
        if (auth.personalAccountId != null)
          'my_account_id': auth.personalAccountId,
      });
      final conversation = data['conversation'];
      if (!mounted || conversation is! Map) return;
      await Navigator.of(context).push(
        MaterialPageRoute<void>(
          builder: (_) => ChatRoomScreen(
            conversation: Map<String, dynamic>.from(conversation),
          ),
        ),
      );
    } catch (error) {
      if (mounted) showErrorSnack(context, error);
    }
  }

  Future<void> _order() async {
    final account = _account;
    if (account == null) return;
    final created = await Navigator.of(context).push<bool>(
      MaterialPageRoute(
        builder: (_) => CreateOrderScreen(
          account: account,
          services: _services,
        ),
      ),
    );
    if (created == true && mounted) Navigator.of(context).pop(true);
  }

  Future<void> _review() async {
    var rating = (_myReview?['rating'] as num?)?.toInt() ?? 5;
    final body = TextEditingController(text: '${_myReview?['body'] ?? ''}');
    final submitted = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (dialogContext, setDialogState) => AlertDialog(
          title: Text(UiText.t(
            dialogContext,
            _myReview == null ? 'Beri ulasan' : 'Ubah ulasan',
          )),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  for (var star = 1; star <= 5; star++)
                    IconButton(
                      onPressed: () => setDialogState(() => rating = star),
                      icon: Icon(
                        star <= rating ? Icons.star : Icons.star_border,
                        color: const Color(0xFFF59E0B),
                      ),
                    ),
                ],
              ),
              TextField(
                controller: body,
                maxLength: 500,
                maxLines: 3,
                decoration: InputDecoration(
                  labelText: UiText.t(dialogContext, 'Ulasan (opsional)'),
                ),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(false),
              child: Text(UiText.t(dialogContext, 'Batal')),
            ),
            FilledButton(
              onPressed: () => Navigator.of(dialogContext).pop(true),
              child: Text(UiText.t(dialogContext, 'Kirim ulasan')),
            ),
          ],
        ),
      ),
    );
    if (submitted != true || !mounted) {
      body.dispose();
      return;
    }
    try {
      await context.read<AuthStore>().api.post(
        'accounts/${widget.accountId}/reviews',
        {'rating': rating, 'body': body.text.trim()},
      );
      body.dispose();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(UiText.t(context, 'Ulasan terkirim.'))),
        );
        await _load();
      }
    } catch (error) {
      body.dispose();
      if (mounted) showErrorSnack(context, error);
    }
  }

  Widget _stars(double rating, {double size = 14}) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        for (var i = 1; i <= 5; i++)
          Icon(
            i <= rating.round() ? Icons.star : Icons.star_border,
            size: size,
            color: const Color(0xFFF59E0B),
          ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final account = _account;
    final type = account?['type_code'] as String?;
    final orderType = orderTypeForAccount(type);
    final serviceHeading = orderType == 'food'
        ? UiText.t(context, 'Menu')
        : UiText.t(context, 'Layanan');
    final orderLabel = orderType == 'food'
        ? UiText.t(context, 'Pesan makanan')
        : orderType == 'ride'
            ? UiText.t(context, 'Pesan antar')
            : UiText.t(context, 'Pesan jasa');
    final weekdays = [
      UiText.t(context, 'Min'),
      UiText.t(context, 'Sen'),
      UiText.t(context, 'Sel'),
      UiText.t(context, 'Rab'),
      UiText.t(context, 'Kam'),
      UiText.t(context, 'Jum'),
      UiText.t(context, 'Sab'),
    ];
    final orderServices = _services
        .where((service) =>
            service['kind'] == (orderType == 'food' ? 'product' : orderType))
        .toList();
    return Scaffold(
      appBar: AppBar(
        title: Text(account?['display_name'] as String? ??
            widget.initialName ??
            UiText.t(context, 'Akun')),
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : ListView(
              padding: const EdgeInsets.all(16),
              children: [
                if (account == null)
                  Center(child: Text(UiText.t(context, 'Akun tidak ditemukan')))
                else ...[
                  Card(
                    child: Padding(
                      padding: const EdgeInsets.all(18),
                      child: Column(
                        children: [
                          AccountAvatar(
                            account: account,
                            radius: 36,
                            token: context.read<AuthStore>().api.accessToken,
                            fallbackIcon: typeIcon(type),
                            backgroundColor:
                                typeColor(type).withValues(alpha: 0.15),
                            foregroundColor: typeColor(type),
                          ),
                          const SizedBox(height: 12),
                          Text('${account['display_name'] ?? ''}',
                              style: const TextStyle(
                                  fontSize: 22, fontWeight: FontWeight.w800)),
                          Text('@${account['handle'] ?? ''}'),
                          const SizedBox(height: 4),
                          Text(
                              businessTypeName(context, type,
                                  '${account['type_label'] ?? ''}'),
                              style: Theme.of(context).textTheme.bodySmall),
                          if ('${account['bio'] ?? ''}'.isNotEmpty) ...[
                            const SizedBox(height: 10),
                            Text('${account['bio']}',
                                textAlign: TextAlign.center),
                          ],
                          if ('${account['address'] ?? ''}'.isNotEmpty) ...[
                            const SizedBox(height: 8),
                            Row(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                const Icon(Icons.place_outlined, size: 16),
                                const SizedBox(width: 4),
                                Flexible(
                                  child: Text('${account['address']}',
                                      style: Theme.of(context)
                                          .textTheme
                                          .bodySmall),
                                ),
                              ],
                            ),
                          ],
                          if (account['hours'] is List &&
                              (account['hours'] as List).isNotEmpty) ...[
                            const SizedBox(height: 10),
                            Wrap(
                              spacing: 6,
                              runSpacing: 4,
                              alignment: WrapAlignment.center,
                              children: [
                                for (final hour in account['hours'] as List)
                                  if (hour is Map && hour['is_closed'] != true)
                                    Chip(
                                      visualDensity: VisualDensity.compact,
                                      label: Text(
                                        '${weekdays[hour['weekday'] as int? ?? 0]} '
                                        '${hour['open_time']}-${hour['close_time']}',
                                        style: const TextStyle(fontSize: 10),
                                      ),
                                    ),
                              ],
                            ),
                          ],
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Expanded(
                        child: OutlinedButton.icon(
                          onPressed: _chat,
                          icon: const Icon(Icons.chat_bubble_outline),
                          label: Text(UiText.t(context, 'Chat')),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: FilledButton.icon(
                          onPressed: orderServices.isEmpty ? null : _order,
                          icon: const Icon(Icons.shopping_bag_outlined),
                          label: Text(orderLabel),
                        ),
                      ),
                    ],
                  ),
                  if (account['location'] is Map) ...[
                    const SizedBox(height: 8),
                    SizedBox(
                      width: double.infinity,
                      child: OutlinedButton.icon(
                        onPressed: () async {
                          final loc = account['location'] as Map;
                          final lat = loc['lat'];
                          final lng = loc['lng'];
                          if (lat is! num || lng is! num) return;
                          final target = DirectionTarget(
                            accountId: widget.accountId,
                            name: '${account['display_name'] ?? ''}',
                            lat: lat.toDouble(),
                            lng: lng.toDouble(),
                          );
                          final active = DirectionService.instance.active;
                          if (active != null &&
                              active.accountId != target.accountId) {
                            final replace = await showDialog<bool>(
                              context: context,
                              builder: (dialogContext) => AlertDialog(
                                content: Text(
                                  UiText.t(
                                    dialogContext,
                                    'Rute ke {0} sedang aktif. Matikan rute itu dan buat rute baru ke {1}?',
                                    [active.name, target.name],
                                  ),
                                ),
                                actions: [
                                  TextButton(
                                    onPressed: () =>
                                        Navigator.of(dialogContext).pop(false),
                                    child:
                                        Text(UiText.t(dialogContext, 'Batal')),
                                  ),
                                  FilledButton(
                                    onPressed: () =>
                                        Navigator.of(dialogContext).pop(true),
                                    child: Text(UiText.t(dialogContext, 'Ya')),
                                  ),
                                ],
                              ),
                            );
                            if (replace != true || !mounted) return;
                          }
                          DirectionService.instance.start(target);
                          Navigator.of(context).push(
                            MaterialPageRoute<void>(
                              builder: (_) => DirectionsScreen(target: target),
                            ),
                          );
                        },
                        icon: const Icon(Icons.directions),
                        label: Text(UiText.t(context, 'Rute')),
                      ),
                    ),
                  ],
                  const SizedBox(height: 18),
                  Text(serviceHeading,
                      style: Theme.of(context)
                          .textTheme
                          .titleMedium
                          ?.copyWith(fontWeight: FontWeight.w700)),
                  const SizedBox(height: 8),
                  if (_services.isEmpty)
                    Card(
                      child: Padding(
                        padding: const EdgeInsets.all(18),
                        child: Text(UiText.t(
                            context, 'Akun ini belum menambahkan layanan.')),
                      ),
                    )
                  else
                    Card(
                      child: Column(
                        children: [
                          for (final service in _services)
                            ListTile(
                              leading: Icon(
                                service['kind'] == 'ride'
                                    ? Icons.two_wheeler
                                    : service['kind'] == 'product'
                                        ? Icons.fastfood
                                        : Icons.handyman,
                              ),
                              title: Text('${service['name'] ?? ''}'),
                              subtitle: service['description'] == null
                                  ? null
                                  : Text('${service['description']}'),
                              trailing: Text(
                                rupiah((service['price'] as num?) ?? 0),
                                style: const TextStyle(
                                    fontWeight: FontWeight.w700),
                              ),
                            ),
                        ],
                      ),
                    ),
                  if (_posts.isNotEmpty) ...[
                    const SizedBox(height: 18),
                    Text(UiText.t(context, 'Galeri'),
                        style: Theme.of(context)
                            .textTheme
                            .titleMedium
                            ?.copyWith(fontWeight: FontWeight.w700)),
                    const SizedBox(height: 8),
                    GridView.builder(
                      shrinkWrap: true,
                      physics: const NeverScrollableScrollPhysics(),
                      gridDelegate:
                          const SliverGridDelegateWithFixedCrossAxisCount(
                        crossAxisCount: 3,
                        crossAxisSpacing: 4,
                        mainAxisSpacing: 4,
                      ),
                      itemCount: _posts.take(9).length,
                      itemBuilder: (context, index) {
                        final post = _posts[index];
                        final media = post['media'] is List
                            ? post['media'] as List
                            : const [];
                        final first = media.isNotEmpty && media.first is Map
                            ? media.first as Map
                            : null;
                        final mediaId = first?['media_id'];
                        return InkWell(
                          onTap: () => Navigator.of(context).push(
                            MaterialPageRoute<void>(
                              builder: (_) => PostDetailScreen(
                                postId: post['post_id'] as int,
                                initial: post,
                              ),
                            ),
                          ),
                          child: mediaId is int
                              ? AppNetworkImage(
                                  url:
                                      '${AppConfig.absoluteUrl('/api/v1/media/$mediaId')}',
                                  headers: {
                                    if (context
                                            .read<AuthStore>()
                                            .api
                                            .accessToken !=
                                        null)
                                      'Authorization':
                                          'Bearer ${context.read<AuthStore>().api.accessToken}',
                                  },
                                  fit: BoxFit.cover,
                                  lowQuality: true,
                                  thumbnailWidth: 240,
                                )
                              : Container(
                                  color: Theme.of(context)
                                      .colorScheme
                                      .surfaceContainerHighest,
                                  alignment: Alignment.center,
                                  child: const Icon(Icons.article_outlined),
                                ),
                        );
                      },
                    ),
                  ],
                  const SizedBox(height: 18),
                  Row(
                    children: [
                      Text(UiText.t(context, 'Ulasan'),
                          style: Theme.of(context)
                              .textTheme
                              .titleMedium
                              ?.copyWith(fontWeight: FontWeight.w700)),
                      const Spacer(),
                      if (_canReview)
                        TextButton(
                          onPressed: _review,
                          child: Text(UiText.t(
                            context,
                            _myReview == null ? 'Beri ulasan' : 'Ubah ulasan',
                          )),
                        ),
                    ],
                  ),
                  if (_reviewSummary != null &&
                      (_reviewSummary!['count'] as num? ?? 0) > 0)
                    Row(
                      children: [
                        _stars((_reviewSummary!['average'] as num? ?? 0)
                            .toDouble()),
                        const SizedBox(width: 6),
                        Text(
                          '${_reviewSummary!['average']} · '
                          '${_reviewSummary!['count']}',
                          style: Theme.of(context).textTheme.bodySmall,
                        ),
                      ],
                    ),
                  if (_reviews.isEmpty)
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 8),
                      child: Text(UiText.t(context, 'Belum ada ulasan')),
                    )
                  else
                    for (final review in _reviews.take(5))
                      ListTile(
                        contentPadding: EdgeInsets.zero,
                        title: Row(
                          children: [
                            Expanded(
                              child: Text(
                                '${review['display_name'] ?? ''}',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                            _stars(
                              (review['rating'] as num? ?? 0).toDouble(),
                              size: 12,
                            ),
                          ],
                        ),
                        subtitle: review['body'] == null
                            ? null
                            : Text('${review['body']}'),
                      ),
                ],
              ],
            ),
    );
  }
}
