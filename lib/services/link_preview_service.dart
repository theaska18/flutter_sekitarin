import '../../core/api_client.dart';

class LinkPreview {
  const LinkPreview({
    required this.url,
    required this.domain,
    required this.title,
    this.description,
    this.image,
    this.siteName,
  });

  final String url;
  final String domain;
  final String title;
  final String? description;
  final String? image;
  final String? siteName;

  static LinkPreview? fromJson(dynamic raw) {
    if (raw is! Map) return null;
    final url = '${raw['url'] ?? ''}'.trim();
    final title = '${raw['title'] ?? ''}'.trim();
    if (url.isEmpty || title.isEmpty) return null;
    final description = '${raw['description'] ?? ''}'.trim();
    final image = '${raw['image'] ?? ''}'.trim();
    final siteName = '${raw['site_name'] ?? ''}'.trim();
    return LinkPreview(
      url: url,
      domain: '${raw['domain'] ?? ''}'.trim(),
      title: title,
      description: description.isEmpty ? null : description,
      image: image.isEmpty ? null : image,
      siteName: siteName.isEmpty ? null : siteName,
    );
  }
}

/// Returns the first http(s)/www link found in a message, normalised and
/// stripped of trailing punctuation.
String? firstLinkInText(String text) {
  final match = RegExp(
    r'''(?:(?:https?://)|(?:www\.))[^\s<>"']+|(?<![\w@.-])(?:[a-z0-9](?:[a-z0-9-]{0,61}[a-z0-9])?\.)+[a-z]{2,}(?:/[^\s<>"']*)?''',
    caseSensitive: false,
  ).firstMatch(text);
  if (match == null) return null;
  var value = match.group(0)!;
  while (value.isNotEmpty) {
    final last = value[value.length - 1];
    if ('.,;:!?)]}'.contains(last)) {
      value = value.substring(0, value.length - 1);
    } else {
      break;
    }
  }
  if (value.isEmpty) return null;
  if (!value.toLowerCase().startsWith('http://') &&
      !value.toLowerCase().startsWith('https://')) {
    value = 'https://$value';
  }
  final uri = Uri.tryParse(value);
  if (uri == null || !uri.hasAuthority || uri.host.isEmpty) return null;
  if (uri.scheme != 'http' && uri.scheme != 'https') return null;
  if (!uri.host.contains('.')) return null;
  return value;
}

class LinkPreviewService {
  LinkPreviewService._();

  static final LinkPreviewService instance = LinkPreviewService._();
  final Map<String, Future<LinkPreview?>> _cache = {};

  Future<LinkPreview?> preview(ApiClient api, String url) {
    return _cache.putIfAbsent(url, () => _fetch(api, url));
  }

  Future<LinkPreview?> _fetch(ApiClient api, String url) async {
    try {
      final data = await api.get('links/preview', query: {'url': url});
      if (data is Map) {
        return LinkPreview.fromJson(data['preview']);
      }
    } catch (_) {
      // Fall through to a lightweight link card when metadata is unavailable.
    }
    return _fallback(url);
  }

  LinkPreview _fallback(String url) {
    final host = Uri.tryParse(url)?.host ?? url;
    final domain = host.toLowerCase().startsWith('www.')
        ? host.substring(4)
        : host;
    return LinkPreview(
      url: url,
      domain: domain,
      title: domain,
    );
  }
}
