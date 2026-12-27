/// A server address that could not be parsed after normalization.
class ServerUrlException implements Exception {
  const ServerUrlException([this.value = '']);

  final String value;

  @override
  String toString() => 'Invalid server URL: $value';
}

/// Trims whitespace, adds `http://` when the user typed a bare host, and
/// removes trailing slashes. Never throws so it is safe to use while typing.
String normalizeServerUrl(String input) {
  var value = input.trim();
  if (value.isEmpty) {
    return '';
  }

  if (!value.contains('://')) {
    value = 'http://$value';
  }

  final schemeEnd = value.indexOf('://');
  final minLength = schemeEnd < 0 ? 0 : schemeEnd + 3;
  while (value.length > minLength && value.endsWith('/')) {
    value = value.substring(0, value.length - 1);
  }
  return value;
}

/// Parses a normalized HTTP(S) server URL, returning null for invalid input.
Uri? tryParseServerUrl(String input) {
  final normalized = normalizeServerUrl(input);
  if (normalized.isEmpty) {
    return null;
  }

  final uri = Uri.tryParse(normalized);
  if (uri == null || !uri.hasScheme || uri.host.isEmpty) {
    return null;
  }

  final scheme = uri.scheme.toLowerCase();
  if (scheme != 'http' && scheme != 'https') {
    return null;
  }
  return uri;
}

bool isValidServerUrl(String input) => tryParseServerUrl(input) != null;

/// Joins an API path to a server base without letting the path replace a base
/// path segment. Throws [ServerUrlException] instead of a FormatException.
Uri buildServerApiUri(String baseUrl, String path) {
  final normalized = normalizeServerUrl(baseUrl);
  final base = tryParseServerUrl(normalized);
  if (base == null) {
    throw ServerUrlException(baseUrl);
  }

  var suffix = path;
  while (suffix.startsWith('/')) {
    suffix = suffix.substring(1);
  }
  final full = suffix.isEmpty ? normalized : '$normalized/$suffix';
  final uri = Uri.tryParse(full);
  if (uri == null || !uri.hasScheme || uri.host.isEmpty) {
    throw ServerUrlException(baseUrl);
  }
  return uri;
}
