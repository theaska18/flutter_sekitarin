import 'package:fluent_ui/fluent_ui.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../services/link_preview_service.dart';
import '../../state/auth_store.dart';
import 'app_network_image.dart';

/// WhatsApp-style link preview rendered under a chat message.
class LinkPreviewCard extends StatefulWidget {
  const LinkPreviewCard({
    super.key,
    required this.url,
    required this.color,
    required this.dark,
    this.previewOverride,
    this.launcher,
  });

  final String url;
  final Color color;
  final bool dark;
  final LinkPreview? previewOverride;
  final Future<bool> Function(Uri uri)? launcher;

  @override
  State<LinkPreviewCard> createState() => _LinkPreviewCardState();
}

class _LinkPreviewCardState extends State<LinkPreviewCard> {
  LinkPreview? _preview;
  bool _requested = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_requested) return;
    _requested = true;
    if (widget.previewOverride != null) {
      _preview = widget.previewOverride;
      return;
    }
    _load();
  }

  Future<void> _load() async {
    final api = context.read<AuthStore>().api;
    final preview = await LinkPreviewService.instance.preview(api, widget.url);
    if (!mounted) return;
    setState(() => _preview = preview);
  }

  Future<void> _open() async {
    final uri = Uri.tryParse(_preview?.url ?? widget.url);
    if (uri == null) return;
    try {
      final launcher = widget.launcher;
      if (launcher != null) {
        await launcher(uri);
      } else {
        await launchUrl(uri, mode: LaunchMode.externalApplication);
      }
    } catch (_) {}
  }

  @override
  Widget build(BuildContext context) {
    final preview = _preview;
    if (preview == null) return const SizedBox.shrink();
    final color = widget.color;
    final dark = widget.dark;
    final bg = color.withValues(alpha: dark ? 0.13 : 0.10);
    final border = color.withValues(alpha: dark ? 0.22 : 0.18);
    final domain = preview.domain.trim().isNotEmpty
        ? preview.domain.trim()
        : (preview.siteName ?? '');
    final sameTitle = domain.isNotEmpty &&
        preview.title.trim().toLowerCase() == domain.trim().toLowerCase();
    final hasImage = preview.image != null && preview.image!.isNotEmpty;
    return Padding(
      padding: const EdgeInsets.only(top: 6),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 260),
        child: Semantics(
          button: true,
          label: '${preview.title} ${preview.url}',
          child: ExcludeSemantics(
            child: HoverButton(
              onPressed: _open,
              builder: (context, states) {
                final hovered = states.isHovered || states.isFocused;
                final pressed = states.isPressed;
                return AnimatedScale(
                  scale: pressed ? 0.985 : 1,
                  duration: const Duration(milliseconds: 100),
                  curve: Curves.easeOut,
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 120),
                    clipBehavior: Clip.antiAlias,
                    decoration: BoxDecoration(
                      color: pressed
                          ? color.withValues(alpha: dark ? 0.19 : 0.15)
                          : bg,
                      borderRadius: BorderRadius.circular(9),
                      border: Border.all(
                        color: hovered
                            ? color.withValues(alpha: 0.40)
                            : border,
                        width: 0.7,
                      ),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.center,
                      children: [
                        Flexible(
                          child: Padding(
                            padding: EdgeInsets.fromLTRB(
                              9,
                              7,
                              hasImage ? 7 : 9,
                              7,
                            ),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                if (domain.isNotEmpty) ...[
                                  Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Icon(
                                        FluentIcons.link,
                                        size: 10,
                                        color: color.withValues(alpha: 0.72),
                                      ),
                                      const SizedBox(width: 3),
                                      Flexible(
                                        child: Text(
                                          domain,
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: TextStyle(
                                            fontSize: sameTitle ? 12.5 : 9.5,
                                            fontWeight: sameTitle
                                                ? FontWeight.w600
                                                : FontWeight.w700,
                                            letterSpacing: sameTitle ? 0 : 0.2,
                                            height: 1.2,
                                            color: sameTitle
                                                ? color
                                                : color.withValues(alpha: 0.72),
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                  if (!sameTitle) const SizedBox(height: 2),
                                ],
                                if (!sameTitle)
                                  Text(
                                    preview.title,
                                    maxLines: 2,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      fontSize: 12.5,
                                      fontWeight: FontWeight.w600,
                                      height: 1.22,
                                      color: color,
                                    ),
                                  ),
                                if (preview.description != null) ...[
                                  const SizedBox(height: 2),
                                  Text(
                                    preview.description!,
                                    maxLines: 2,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      fontSize: 11,
                                      height: 1.22,
                                      color: color.withValues(alpha: 0.74),
                                    ),
                                  ),
                                ],
                              ],
                            ),
                          ),
                        ),
                        if (hasImage)
                          SizedBox(
                            width: 64,
                            height: 64,
                            child: AppNetworkImage(
                              url: preview.image!,
                              fit: BoxFit.cover,
                              lowQuality: true,
                              thumbnailWidth: 180,
                              errorWidget: ColoredBox(
                                color: bg,
                                child: Center(
                                  child: Icon(
                                    FluentIcons.link,
                                    size: 18,
                                    color: color.withValues(alpha: 0.55),
                                  ),
                                ),
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                );
              },
            ),
          ),
        ),
      ),
    );
  }
}
