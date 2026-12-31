// ignore_for_file: unused_element_parameter
import 'package:fluent_ui/fluent_ui.dart';
import 'package:provider/provider.dart';

import '../widgets/route_icon.dart';
import '../../config.dart';
import '../../l10n/business_types.dart';
import '../../l10n/ui_text.dart';
import '../../state/auth_store.dart';
import '../business/chat_order_screen.dart';
import '../chat/chat_room_screen.dart';
import '../common.dart';
import '../map/directions_screen.dart';
import '../../services/direction_service.dart';
import '../widgets/account_type_avatar.dart';
import '../widgets/app_network_image.dart';
import '../feed/post_detail_screen.dart';
import 'create_order_screen.dart';
import '../widgets/app_dialog.dart';
import '../theme.dart';
import '../widgets/fluent/app_scaffold.dart';
import '../widgets/fluent/app_dialogs.dart';
import '../widgets/fluent/app_messenger.dart';
import 'package:flutter/services.dart';

class ProviderScreen extends StatefulWidget {
  const ProviderScreen({super.key, required this.accountId, this.initialName});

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
  int _tab = 0;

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
        FluentPageRoute<void>(
          builder: (_) => ChatRoomScreen(
            conversation: Map<String, dynamic>.from(conversation),
          ),
        ),
      );
    } catch (error) {
      if (mounted) showErrorSnack(context, error);
    }
  }

  bool get _isDriver {
    final type = _account?['type_code'] as String?;
    return type != null && (type.startsWith('driver_') || type == 'courier');
  }

  Future<void> _order() async {
    final account = _account;
    if (account == null) return;
    if (_isDriver) {
      try {
        final auth = context.read<AuthStore>();
        final data = await auth.api.post('conversations', {
          'type': 'direct',
          'account_id': widget.accountId,
          if (auth.personalAccountId != null)
            'my_account_id': auth.personalAccountId,
        });
        final raw = data['conversation'];
        if (!mounted || raw is! Map) return;
        final conversation = Map<String, dynamic>.from(raw);
        final id = conversation['conversation_id'] ?? conversation['id'];
        if (id is! int) return;
        await Navigator.of(context).push(
          FluentPageRoute<void>(
            builder: (_) => ChatOrderScreen(
              conversationId: id,
              driverAccountId: widget.accountId,
              driverName: '${account['display_name'] ?? ''}',
            ),
          ),
        );
      } catch (error) {
        if (mounted) showErrorSnack(context, error);
      }
      return;
    }
    final created = await Navigator.of(context).push<bool>(
      FluentPageRoute(
        builder: (_) =>
            CreateOrderScreen(account: account, services: _services),
      ),
    );
    if (created == true && mounted) Navigator.of(context).pop(true);
  }

  Future<void> _review() async {
    var rating = (_myReview?['rating'] as num?)?.toInt() ?? 5;
    final body = TextEditingController(text: '${_myReview?['body'] ?? ''}');
    final submitted = await showAppDialog(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (dialogContext, setDialogState) => AppAlertDialog(
          title: Text(
            UiText.t(
              dialogContext,
              _myReview == null ? 'Beri ulasan' : 'Ubah ulasan',
            ),
          ),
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
                        star <= rating ? FluentIcons.favorite_star_fill : FluentIcons.favorite_star,
                        color: context.sekitar.warningBright,
                      ),
                    ),
                ],
              ),
              _TField(
                controller: body,
                maxLines: 3,
                maxLength: 500,
                label: UiText.t(dialogContext, 'Ulasan (opsional)'),
              ),
            ],
          ),
          actions: [
            Button(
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
        showAppToast(context, UiText.t(context, 'Ulasan terkirim.'));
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
            i <= rating.round() ? FluentIcons.favorite_star_fill : FluentIcons.favorite_star,
            size: size,
            color: context.sekitar.warningBright,
          ),
      ],
    );
  }

  Future<void> _openRoute(Map<String, dynamic> account) async {
    final loc = account['location'];
    if (loc is! Map) return;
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
    if (active != null && active.accountId != target.accountId) {
      final replace = await showAppDialog(
        context: context,
        builder: (dialogContext) => AppAlertDialog(
          content: Text(
            UiText.t(
              dialogContext,
              'Rute ke {0} sedang aktif. Matikan rute itu dan buat rute baru ke {1}?',
              [active.name, target.name],
            ),
          ),
          actions: [
            Button(
              onPressed: () => Navigator.of(dialogContext).pop(false),
              child: Text(UiText.t(dialogContext, 'Batal')),
            ),
            FilledButton(
              onPressed: () => Navigator.of(dialogContext).pop(true),
              child: Text(UiText.t(dialogContext, 'Ya')),
            ),
          ],
        ),
      );
      if (replace != true || !mounted) return;
    }
    DirectionService.instance.start(target);
    if (!mounted) return;
    await Navigator.of(context).push(
      FluentPageRoute<void>(builder: (_) => DirectionsScreen(target: target)),
    );
  }

  Widget _compactAction({
    required IconData icon,
    Widget? iconWidget,
    required String label,
    required VoidCallback? onTap,
    bool filled = false,
  }) {
    final theme = FluentTheme.of(context);
    final child = Column(
      mainAxisSize: MainAxisSize.min,
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        iconWidget ?? Icon(icon, size: 16),
        Text(
          label,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(fontSize: 10.5, height: 1.1),
        ),
      ],
    );
    final style = ButtonStyle(
      padding: const WidgetStatePropertyAll(
        EdgeInsets.symmetric(horizontal: 6, vertical: 3),
      ),
      shape: WidgetStatePropertyAll(
        RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(6),
          side: filled
              ? BorderSide.none
              : BorderSide(color: theme.resources.dividerStrokeColorDefault),
        ),
      ),
      foregroundColor: WidgetStatePropertyAll(
        filled
            ? theme.accentColor.basedOnLuminance()
            : theme.resources.textFillColorPrimary,
      ),
    );
    return Expanded(
      child: SizedBox(
        height: 38,
        child: filled
            ? FilledButton(onPressed: onTap, style: style, child: child)
            : OutlinedButton(onPressed: onTap, style: style, child: child),
      ),
    );
  }

  Widget _galleryTab(BuildContext context) {
    if (_posts.isEmpty) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 18),
        child: Center(
          child: Text(
            UiText.t(context, 'Belum ada post'),
            style: TextStyle(
              fontSize: 12.5,
              color: FluentTheme.of(context).resources.textFillColorSecondary,
            ),
          ),
        ),
      );
    }
    final token = context.read<AuthStore>().api.accessToken;
    return GridView.builder(
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      padding: EdgeInsets.zero,
      gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: 3,
        crossAxisSpacing: 4,
        mainAxisSpacing: 4,
      ),
      itemCount: _posts.take(9).length,
      itemBuilder: (context, index) {
        final post = _posts[index];
        final media = post['media'] is List ? post['media'] as List : const [];
        final first = media.isNotEmpty && media.first is Map
            ? media.first as Map
            : null;
        final mediaId = first?['media_id'];
        return GestureDetector(
          onTap: () => Navigator.of(context).push(
            FluentPageRoute<void>(
              builder: (_) => PostDetailScreen(
                postId: post['post_id'] as int,
                initial: post,
              ),
            ),
          ),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(6),
            child: mediaId is int
                ? AppNetworkImage(
                    url: '${AppConfig.absoluteUrl('/api/v1/media/$mediaId')}',
                    headers: {
                      if (token != null) 'Authorization': 'Bearer $token',
                    },
                    fit: BoxFit.cover,
                    lowQuality: true,
                    thumbnailWidth: 240,
                  )
                : Container(
                    color: Color.alphaBlend(
                      FluentTheme.of(context).resources.controlFillColorDefault,
                      FluentTheme.of(context).micaBackgroundColor,
                    ),
                    alignment: Alignment.center,
                    child: const Icon(FluentIcons.document),
                  ),
          ),
        );
      },
    );
  }

  Widget _ratingTab(BuildContext context, double average, int reviewCount) {
    final theme = FluentTheme.of(context);
    final muted = theme.resources.textFillColorSecondary;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            if (reviewCount > 0) ...[
              _stars(average),
              const SizedBox(width: 6),
              Text(
                '${average.toStringAsFixed(1)} · $reviewCount',
                style: TextStyle(fontSize: 12, color: muted),
              ),
            ] else
              Text(
                UiText.t(context, 'Belum ada ulasan'),
                style: TextStyle(fontSize: 12, color: muted),
              ),
            const Spacer(),
            if (_canReview)
              SizedBox(
                height: 30,
                child: Button(
                  onPressed: _review,
                  style: ButtonStyle(
                    padding: const WidgetStatePropertyAll(
                      EdgeInsets.symmetric(horizontal: 10),
                    ),
                    shape: WidgetStatePropertyAll(
                      RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(6),
                      ),
                    ),
                  ),
                  child: Text(
                    UiText.t(
                      context,
                      _myReview == null ? 'Beri ulasan' : 'Ubah ulasan',
                    ),
                    style: const TextStyle(fontSize: 11.5),
                  ),
                ),
              ),
          ],
        ),
        if (_reviews.isNotEmpty) ...[
          const SizedBox(height: 4),
          for (final review in _reviews.take(5))
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 4),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          '${review['display_name'] ?? ''}',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 12.5,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                      _stars(
                        (review['rating'] as num? ?? 0).toDouble(),
                        size: 12,
                      ),
                    ],
                  ),
                  if (review['body'] != null)
                    Text(
                      '${review['body']}',
                      style: TextStyle(fontSize: 11.5, color: muted),
                    ),
                ],
              ),
            ),
        ],
      ],
    );
  }

  Widget _profileSection(
    BuildContext context,
    Map<String, dynamic> account, {
    required String currency,
    required bool verified,
    required bool isDriver,
    required String orderLabel,
    required String serviceHeading,
    required List<Map<String, dynamic>> orderServices,
    required List<String> weekdays,
    required Color panel,
  }) {
    final theme = FluentTheme.of(context);
    final muted = theme.resources.textFillColorSecondary;
    final scheme = _schemeOf(context);
    final outline = theme.resources.dividerStrokeColorDefault;
    final type = account['type_code'] as String?;
    final services = <Widget>[
      for (final service in _services)
        ListTile(
          contentPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 0),
          leading: Icon(
            service['kind'] == 'ride'
                ? FluentIcons.car
                : service['kind'] == 'product'
                ? FluentIcons.eat_drink
                : FluentIcons.repair,
            size: 18,
          ),
          title: Text(
            '${service['name'] ?? ''}',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(fontSize: 12.5),
          ),
          subtitle: service['description'] == null
              ? null
              : Text(
                  '${service['description']}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: 11),
                ),
          trailing: Text(
            formatMoney(currency, (service['price'] as num?) ?? 0),
            maxLines: 1,
            style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 12),
          ),
        ),
    ];
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Container(
          decoration: BoxDecoration(
            color: panel,
            borderRadius: BorderRadius.circular(8),
            border: Border.all(color: outline),
          ),
          padding: const EdgeInsets.all(9),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  AccountTypeAvatar(
                    account: account,
                    radius: 22,
                    token: context.read<AuthStore>().api.accessToken,
                    showStatusDot: true,
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Flexible(
                              child: Text(
                                '${account['display_name'] ?? ''}',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  fontSize: 16.5,
                                  fontWeight: FontWeight.w700,
                                  height: 1.15,
                                ),
                              ),
                            ),
                            if (verified) ...[
                              const SizedBox(width: 4),
                              Icon(
                                FluentIcons.verified_brand,
                                size: 16,
                                color: context.sekitar.success,
                              ),
                            ],
                          ],
                        ),
                        Text(
                          '@${account['handle'] ?? ''}',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(fontSize: 11.5, color: muted),
                        ),
                        const SizedBox(height: 1),
                        Text(
                          businessTypeName(
                            context,
                            type,
                            '${account['type_label'] ?? ''}',
                          ),
                          style: TextStyle(
                            fontSize: 11.5,
                            fontWeight: FontWeight.w600,
                            color: theme.accentColor.normal,
                          ),
                        ),
                        if ('${account['bio'] ?? ''}'.trim().isNotEmpty) ...[
                          const SizedBox(height: 4),
                          Text(
                            '${account['bio']}',
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(fontSize: 11.5, color: muted),
                          ),
                        ],
                      ],
                    ),
                  ),
                ],
              ),
              if ('${account['address'] ?? ''}'.trim().isNotEmpty) ...[
                const SizedBox(height: 7),
                Row(
                  children: [
                    Icon(FluentIcons.map_pin, size: 14, color: muted),
                    const SizedBox(width: 4),
                    Expanded(
                      child: Text(
                        '${account['address']}',
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(fontSize: 11.5, color: muted),
                      ),
                    ),
                  ],
                ),
              ],
              if (account['hours'] is List &&
                  (account['hours'] as List).isNotEmpty) ...[
                const SizedBox(height: 6),
                Wrap(
                  spacing: 5,
                  runSpacing: 3,
                  children: [
                    for (final hour in account['hours'] as List)
                      if (hour is Map && hour['is_closed'] != true)
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 6,
                            vertical: 2,
                          ),
                          decoration: BoxDecoration(
                            color: Color.alphaBlend(
                              theme.resources.controlFillColorDefault,
                              panel,
                            ),
                            borderRadius: BorderRadius.circular(8),
                          ),
                          child: Text(
                            '${weekdays[hour['weekday'] as int? ?? 0]} '
                            '${hour['open_time']}-${hour['close_time']}',
                            style: const TextStyle(fontSize: 9.5),
                          ),
                        ),
                  ],
                ),
              ],
            ],
          ),
        ),
        const SizedBox(height: 8),
        Row(
          children: [
            _compactAction(
              icon: FluentIcons.chat,
              label: UiText.t(context, 'Chat'),
              onTap: _chat,
            ),
            const SizedBox(width: 6),
            _compactAction(
              icon: isDriver ? FluentIcons.taxi : FluentIcons.shopping_cart,
              label: orderLabel,
              onTap: isDriver || orderServices.isNotEmpty ? _order : null,
              filled: true,
            ),
            if (account['location'] is Map) ...[
              const SizedBox(width: 6),
              _compactAction(
                icon: FluentIcons.map_directions,
                iconWidget: RouteArrowIcon(
                  size: 16,
                  color: scheme.primary,
                ),
                label: UiText.t(context, 'Rute'),
                onTap: () => _openRoute(account),
              ),
            ],
          ],
        ),
        if (!isDriver && _services.isNotEmpty) ...[
          const SizedBox(height: 10),
          Text(
            serviceHeading,
            style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 4),
          Container(
            decoration: BoxDecoration(
              color: panel,
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: outline),
            ),
            clipBehavior: Clip.antiAlias,
            child: Column(children: services),
          ),
        ],
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final currency = '${_account?['currency_code'] ?? 'IDR'}';
    final account = _account;
    final type = account?['type_code'] as String?;
    final orderType = orderTypeForAccount(type);
    final isDriver = _isDriver;
    final serviceHeading = orderType == 'food'
        ? UiText.t(context, 'Menu')
        : UiText.t(context, 'Layanan');
    final orderLabel = isDriver
        ? UiText.t(context, 'Order')
        : orderType == 'food'
        ? UiText.t(context, 'Pesan makanan')
        : UiText.t(context, 'Pesan jasa');
    final orderServices = _services
        .where(
          (service) =>
              service['kind'] == (orderType == 'food' ? 'product' : orderType),
        )
        .toList();
    final weekdays = [
      UiText.t(context, 'Min'),
      UiText.t(context, 'Sen'),
      UiText.t(context, 'Sel'),
      UiText.t(context, 'Rab'),
      UiText.t(context, 'Kam'),
      UiText.t(context, 'Jum'),
      UiText.t(context, 'Sab'),
    ];
    final verified = account?['verified'] == true;
    final average = (_reviewSummary?['average'] as num? ?? 0).toDouble();
    final reviewCount = (_reviewSummary?['count'] as num? ?? 0).toInt();
    final theme = FluentTheme.of(context);
    final panel = Color.alphaBlend(theme.cardColor, theme.micaBackgroundColor);
    final media = MediaQuery.sizeOf(context);
    final wide = media.width > media.height || media.width >= 700;
    final tabs = Row(
      children: [
        Expanded(
          child: SizedBox(
            height: 34,
            child: ToggleButton(
              checked: _tab == 0,
              onChanged: (_) => setState(() => _tab = 0),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  const Icon(FluentIcons.picture_library, size: 15),
                  const SizedBox(width: 5),
                  Text(
                    UiText.t(context, 'Galeri'),
                    style: const TextStyle(fontSize: 12),
                  ),
                ],
              ),
            ),
          ),
        ),
        const SizedBox(width: 6),
        Expanded(
          child: SizedBox(
            height: 34,
            child: ToggleButton(
              checked: _tab == 1,
              onChanged: (_) => setState(() => _tab = 1),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  const Icon(FluentIcons.favorite_star, size: 15),
                  const SizedBox(width: 5),
                  Text(
                    UiText.t(context, 'Rating'),
                    style: const TextStyle(fontSize: 12),
                  ),
                ],
              ),
            ),
          ),
        ),
      ],
    );
    final tabContent = _tab == 0
        ? _galleryTab(context)
        : _ratingTab(context, average, reviewCount);
    return AppScaffold(
      backgroundColor: theme.micaBackgroundColor,
      appBar: AppBar(
        leading: IconButton(
          iconButtonMode: IconButtonMode.small,
          icon: const Icon(FluentIcons.back),
          onPressed: () => Navigator.of(context).maybePop(),
        ),
        title: Text(
          account?['display_name'] as String? ??
              widget.initialName ??
              UiText.t(context, 'Akun'),
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
      ),
      body: _loading
          ? const Center(child: ProgressRing())
          : account == null
          ? Center(child: Text(UiText.t(context, 'Akun tidak ditemukan')))
          : LayoutBuilder(
              builder: (context, constraints) {
                final profile = _profileSection(
                  context,
                  account,
                  currency: currency,
                  verified: verified,
                  isDriver: isDriver,
                  orderLabel: orderLabel,
                  serviceHeading: serviceHeading,
                  orderServices: orderServices,
                  weekdays: weekdays,
                  panel: panel,
                );
                if (wide) {
                  return Padding(
                    padding: const EdgeInsets.fromLTRB(12, 8, 12, 10),
                    child: Center(
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 960),
                        child: SizedBox(
                          height: constraints.maxHeight - 18,
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              SizedBox(
                                width: 310,
                                child: SingleChildScrollView(child: profile),
                              ),
                              const SizedBox(width: 14),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment:
                                      CrossAxisAlignment.stretch,
                                  children: [
                                    tabs,
                                    const SizedBox(height: 6),
                                    Expanded(
                                      child: Container(
                                        decoration: BoxDecoration(
                                          color: panel,
                                          borderRadius:
                                              BorderRadius.circular(8),
                                          border: Border.all(
                                            color: theme.resources
                                                .dividerStrokeColorDefault,
                                          ),
                                        ),
                                        padding: const EdgeInsets.all(8),
                                        child: SingleChildScrollView(
                                          child: tabContent,
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  );
                }
                return ListView(
                  padding: const EdgeInsets.fromLTRB(10, 8, 10, 20),
                  children: [
                    profile,
                    const SizedBox(height: 8),
                    tabs,
                    const SizedBox(height: 6),
                    Container(
                      decoration: BoxDecoration(
                        color: panel,
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(
                          color: theme.resources.dividerStrokeColorDefault,
                        ),
                      ),
                      padding: const EdgeInsets.all(8),
                      child: tabContent,
                    ),
                  ],
                );
              },
            ),
    );
  }
}

class _TField extends StatelessWidget {
  const _TField({
    super.key,
    this.controller,
    this.focusNode,
    this.label,
    this.placeholder,
    this.prefixText,
    this.prefixIcon,
    this.suffixIcon,
    this.helperText,
    this.errorText,
    this.maxLines = 1,
    this.minLines,
    this.maxLength,
    this.keyboardType,
    this.textCapitalization = TextCapitalization.none,
    this.inputFormatters,
    this.onChanged,
    this.onSubmitted,
    this.onTap,
    this.obscureText = false,
    this.readOnly = false,
    this.autofocus = false,
    this.enabled = true,
    this.autocorrect = true,
    this.style,
    this.textAlign = TextAlign.start,
    this.scrollPadding,
  });

  final TextEditingController? controller;
  final FocusNode? focusNode;
  final String? label;
  final String? placeholder;
  final String? prefixText;
  final Widget? prefixIcon;
  final Widget? suffixIcon;
  final String? helperText;
  final String? errorText;
  final int maxLines;
  final int? minLines;
  final int? maxLength;
  final TextInputType? keyboardType;
  final TextCapitalization textCapitalization;
  final List<TextInputFormatter>? inputFormatters;
  final ValueChanged<String>? onChanged;
  final ValueChanged<String>? onSubmitted;
  final VoidCallback? onTap;
  final bool obscureText;
  final bool readOnly;
  final bool autofocus;
  final bool enabled;
  final bool autocorrect;
  final TextStyle? style;
  final TextAlign textAlign;
  final EdgeInsetsGeometry? scrollPadding;

  @override
  Widget build(BuildContext context) {
    final resources = FluentTheme.of(context).resources;
    final field = TextBox(
      controller: controller,
      focusNode: focusNode,
      placeholder: placeholder,
      prefix: prefixText == null && prefixIcon == null
          ? null
          : Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (prefixIcon != null) prefixIcon!,
                if (prefixText != null)
                  Padding(
                    padding: const EdgeInsets.only(right: 4),
                    child: Text(prefixText!),
                  ),
              ],
            ),
      suffix: suffixIcon,
      maxLines: maxLines,
      minLines: minLines,
      maxLength: maxLength,
      keyboardType: keyboardType,
      textCapitalization: textCapitalization,
      inputFormatters: inputFormatters,
      onChanged: onChanged,
      onSubmitted: onSubmitted,
      onTap: onTap,
      obscureText: obscureText,
      readOnly: readOnly,
      autofocus: autofocus,
      enabled: enabled,
      autocorrect: autocorrect,
      style: style,
      textAlign: textAlign,
      scrollPadding: scrollPadding ?? const EdgeInsetsDirectional.all(20),
    );
    if (label == null && helperText == null && errorText == null) return field;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        if (label != null) ...[
          Text(label!, style: const TextStyle(fontSize: 12)),
          const SizedBox(height: 4),
        ],
        field,
        if (helperText != null) ...[
          const SizedBox(height: 4),
          Text(
            helperText!,
            style: TextStyle(
              fontSize: 11,
              color: resources.textFillColorSecondary,
            ),
          ),
        ],
        if (errorText != null) ...[
          const SizedBox(height: 4),
          Text(
            errorText!,
            style: TextStyle(
              fontSize: 11,
              color: FluentTheme.of(context).resources.systemFillColorCritical,
            ),
          ),
        ],
      ],
    );
  }
}

class _LocalScheme {
  _LocalScheme(this.context);
  final BuildContext context;
  FluentThemeData get _t => FluentTheme.of(context);

  Color get primary => _t.accentColor.normal;
  Color get onPrimary => _t.accentColor.basedOnLuminance();
  Color get primaryContainer => _t.accentColor.normal.withValues(alpha: 0.16);
  Color get onPrimaryContainer => _t.resources.textFillColorPrimary;
  Color get secondaryContainer => _t.accentColor.normal.withValues(alpha: 0.10);
  Color get onSecondaryContainer => _t.resources.textFillColorPrimary;
  Color get tertiary => context.sekitar.accent;
  Color get onSurface => _t.resources.textFillColorPrimary;
  Color get onSurfaceVariant => _t.resources.textFillColorSecondary;
  Color get surface => _t.micaBackgroundColor;
  Color get surfaceContainer => _t.cardColor;
  Color get surfaceContainerLow =>
      _t.resources.cardBackgroundFillColorSecondary;
  Color get surfaceContainerHigh => _t.resources.cardBackgroundFillColorDefault;
  Color get surfaceContainerHighest => _t.resources.controlFillColorSecondary;
  Color get outline => _t.resources.controlStrokeColorDefault;
  Color get outlineVariant => _t.resources.dividerStrokeColorDefault;
  Color get error => context.sekitar.danger;
  Color get errorContainer => context.sekitar.dangerContainer;
  Color get onErrorContainer => context.sekitar.onDangerContainer;
  Color get shadow => _t.shadowColor;
}

_LocalScheme _schemeOf(BuildContext context) => _LocalScheme(context);
