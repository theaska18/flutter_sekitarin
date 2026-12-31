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
    final child = Column(
      mainAxisSize: MainAxisSize.min,
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        iconWidget ?? Icon(icon, size: 17),
        const SizedBox(height: 1),
        Text(
          label,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(fontSize: 11, height: 1.1),
        ),
      ],
    );
    const style = ButtonStyle(
      padding: WidgetStatePropertyAll(
        EdgeInsets.symmetric(horizontal: 6, vertical: 4),
      ),
    );
    return Expanded(
      child: SizedBox(
        height: 46,
        child: filled
            ? FilledButton(onPressed: onTap, style: style, child: child)
            : OutlinedButton(onPressed: onTap, style: style, child: child),
      ),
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
    return AppScaffold(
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
          : ListView(
              padding: const EdgeInsets.fromLTRB(10, 8, 10, 22),
              children: [
                if (account == null)
                  Center(child: Text(UiText.t(context, 'Akun tidak ditemukan')))
                else ...[
                  Card(
                    margin: EdgeInsets.zero,
                    child: Padding(
                      padding: const EdgeInsets.all(10),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              AccountTypeAvatar(
                                account: account,
                                radius: 28,
                                token: context
                                    .read<AuthStore>()
                                    .api
                                    .accessToken,
                                showStatusDot: true,
                              ),
                              const SizedBox(width: 12),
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
                                              fontSize: 18,
                                              fontWeight: FontWeight.w800,
                                              height: 1.1,
                                            ),
                                          ),
                                        ),
                                        if (verified) ...[
                                          const SizedBox(width: 4),
                                          Icon(
                                            FluentIcons.verified_brand,
                                            size: 18,
                                            color: context.sekitar.success,
                                          ),
                                        ],
                                      ],
                                    ),
                                    const SizedBox(height: 2),
                                    Text(
                                      '@${account['handle'] ?? ''}',
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: TextStyle(
                                        fontSize: 12,
                                        color: FluentTheme.of(
                                          context,
                                        ).resources.textFillColorSecondary,
                                      ),
                                    ),
                                    const SizedBox(height: 3),
                                    Text(
                                      businessTypeName(
                                        context,
                                        type,
                                        '${account['type_label'] ?? ''}',
                                      ),
                                      style: TextStyle(
                                        fontSize: 12,
                                        fontWeight: FontWeight.w600,
                                        color: FluentTheme.of(
                                          context,
                                        ).accentColor.normal,
                                      ),
                                    ),
                                    if ('${account['bio'] ?? ''}'
                                        .trim()
                                        .isNotEmpty) ...[
                                      const SizedBox(height: 6),
                                      Text(
                                        '${account['bio']}',
                                        maxLines: 2,
                                        overflow: TextOverflow.ellipsis,
                                        style: TextStyle(
                                          fontSize: 12,
                                          color: FluentTheme.of(
                                            context,
                                          ).resources.textFillColorSecondary,
                                        ),
                                      ),
                                    ],
                                  ],
                                ),
                              ),
                            ],
                          ),
                          if ('${account['address'] ?? ''}'
                              .trim()
                              .isNotEmpty) ...[
                            const SizedBox(height: 10),
                            Row(
                              children: [
                                const Icon(FluentIcons.map_pin, size: 15),
                                const SizedBox(width: 4),
                                Expanded(
                                  child: Text(
                                    '${account['address']}',
                                    maxLines: 2,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      fontSize: 12,
                                      color: FluentTheme.of(
                                        context,
                                      ).resources.textFillColorSecondary,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ],
                          if (account['hours'] is List &&
                              (account['hours'] as List).isNotEmpty) ...[
                            const SizedBox(height: 8),
                            Wrap(
                              spacing: 6,
                              runSpacing: 4,
                              children: [
                                for (final hour in account['hours'] as List)
                                  if (hour is Map && hour['is_closed'] != true)
                                    Container(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 8,
                                        vertical: 3,
                                      ),
                                      decoration: BoxDecoration(
                                        color: _schemeOf(
                                          context,
                                        ).surfaceContainerHigh,
                                        borderRadius: BorderRadius.circular(10),
                                      ),
                                      child: Text(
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
                        icon: isDriver
                            ? FluentIcons.taxi
                            : FluentIcons.shopping_cart,
                        label: orderLabel,
                        onTap: isDriver || orderServices.isNotEmpty
                            ? _order
                            : null,
                        filled: true,
                      ),
                      if (account['location'] is Map) ...[
                        const SizedBox(width: 6),
                        _compactAction(
                          icon: FluentIcons.map_directions,
                          iconWidget: RouteArrowIcon(
                            size: 17,
                            color: _schemeOf(context).primary,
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
                      style: const TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Card(
                      margin: EdgeInsets.zero,
                      child: Column(
                        children: [
                          for (final service in _services)
                            ListTile(
                              leading: Icon(
                                service['kind'] == 'ride'
                                    ? FluentIcons.car
                                    : service['kind'] == 'product'
                                    ? FluentIcons.eat_drink
                                    : FluentIcons.repair,
                                size: 20,
                              ),
                              title: Text(
                                '${service['name'] ?? ''}',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                              subtitle: service['description'] == null
                                  ? null
                                  : Text(
                                      '${service['description']}',
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                    ),
                              trailing: Text(
                                formatMoney(
                                  currency,
                                  (service['price'] as num?) ?? 0,
                                ),
                                maxLines: 1,
                                style: const TextStyle(
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ),
                        ],
                      ),
                    ),
                  ],
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      Expanded(
                        child: ToggleButton(
                          checked: _tab == 0,
                          onChanged: (_) => setState(() => _tab = 0),
                          child: Row(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              const Icon(
                                FluentIcons.picture_library,
                                size: 17,
                              ),
                              const SizedBox(width: 5),
                              Text(UiText.t(context, 'Galeri')),
                            ],
                          ),
                        ),
                      ),
                      const SizedBox(width: 6),
                      Expanded(
                        child: ToggleButton(
                          checked: _tab == 1,
                          onChanged: (_) => setState(() => _tab = 1),
                          child: Row(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              const Icon(FluentIcons.favorite_star, size: 17),
                              const SizedBox(width: 5),
                              Text(UiText.t(context, 'Rating')),
                            ],
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  if (_tab == 0) ...[
                    if (_posts.isEmpty)
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: 18),
                        child: Center(
                          child: Text(UiText.t(context, 'Belum ada post')),
                        ),
                      )
                    else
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
                          return GestureDetector(
                            onTap: () => Navigator.of(context).push(
                              FluentPageRoute<void>(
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
                                    color: _schemeOf(
                                      context,
                                    ).surfaceContainerHighest,
                                    alignment: Alignment.center,
                                    child: const Icon(FluentIcons.document),
                                  ),
                          );
                        },
                      ),
                  ] else ...[
                    Row(
                      children: [
                        if (reviewCount > 0) ...[
                          _stars(average),
                          const SizedBox(width: 6),
                          Text(
                            '${average.toStringAsFixed(1)} · $reviewCount',
                            style: TextStyle(
                              fontSize: 12,
                              color: FluentTheme.of(
                                context,
                              ).resources.textFillColorSecondary,
                            ),
                          ),
                        ] else
                          Text(
                            UiText.t(context, 'Belum ada ulasan'),
                            style: TextStyle(
                              fontSize: 12,
                              color: FluentTheme.of(
                                context,
                              ).resources.textFillColorSecondary,
                            ),
                          ),
                        const Spacer(),
                        if (_canReview)
                          Button(
                            onPressed: _review,
                            child: Text(
                              UiText.t(
                                context,
                                _myReview == null
                                    ? 'Beri ulasan'
                                    : 'Ubah ulasan',
                              ),
                            ),
                          ),
                      ],
                    ),
                    if (_reviews.isNotEmpty) ...[
                      const SizedBox(height: 2),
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
                                        fontSize: 13,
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
                                  style: TextStyle(
                                    fontSize: 12,
                                    color: FluentTheme.of(
                                      context,
                                    ).resources.textFillColorSecondary,
                                  ),
                                ),
                            ],
                          ),
                        ),
                    ],
                  ],
                ],
              ],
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
