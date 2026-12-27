/// Redacts credentials from URLs before they reach logs or error strings.
///
/// Cassette image/stream URLs may carry `apiKey`; the value must never be
/// persisted in app logs.
String redactUrlForLog(String url) {
  final uri = Uri.tryParse(url);
  if (uri == null) return '<invalid url>';
  if (!uri.hasQuery) return url;

  const secretKeys = {'apikey', 'password', 'p', 'token', 's', 'auth'};
  final parts = uri.query.split('&').map((pair) {
    final separator = pair.indexOf('=');
    if (separator == -1) return pair;
    final key = pair.substring(0, separator);
    final normalizedKey = Uri.decodeComponent(key).toLowerCase();
    return secretKeys.contains(normalizedKey) ? '$key=***' : pair;
  });

  return uri.replace(query: parts.join('&')).toString();
}

/// Redacts credentials from arbitrary log text containing URLs or query maps.
String redactLogText(String text) {
  return text.replaceAllMapped(
    RegExp(
      r'(apiKey|password|pass|token|auth)\s*[=:]\s*([^&\s,}]+)',
      caseSensitive: false,
    ),
    (match) => '${match.group(1)}=***',
  );
}
