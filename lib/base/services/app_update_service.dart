import 'dart:async';
import 'dart:io';

import 'package:dio/dio.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:sylvakru/base/app.dart';
import 'package:sylvakru/base/data/update_preferences.dart';
import 'package:sylvakru/base/services/logger.dart';
import 'package:sylvakru/base/utils/server_url.dart';

const String appUpdateRepository = 'li7892392/sylvakru';
const String appUpdateApiUrl =
    'https://api.github.com/repos/$appUpdateRepository/releases/latest';
const String appUpdateLatestJsonUrl =
    'https://github.com/$appUpdateRepository/releases/latest/download/latest.json';

const String updateSourceCustom = 'custom';
const String updateSourceGithub = 'github';
const String updateSourceGhfast = 'ghfast';
const String updateSourceGhproxy = 'ghproxy';
const String updateSourceApi = 'api';

// Third-party GitHub mirrors are only fallbacks for reading latest.json when
// github.com's release asset host is unreachable. They are never used as the
// source of truth and carry no credentials.
const List<String> appUpdateMirrorPrefixes = [
  'https://ghfast.top/',
  'https://gh-proxy.com/',
];

String mirrorLatestJsonUrl(String prefix) {
  final normalized = prefix.endsWith('/') ? prefix : '$prefix/';
  return '$normalized$appUpdateLatestJsonUrl';
}

class UpdateSource {
  const UpdateSource(this.id, this.uri, {this.isApi = false});

  final String id;
  final Uri uri;
  final bool isApi;
}

/// Builds the source chain: custom URL first, then the last successful source,
/// then the default order (GitHub html/json, two mirrors, GitHub API last).
List<UpdateSource> buildUpdateSources({
  String? customUrl,
  String? preferredSource,
}) {
  final sources = <UpdateSource>[];

  void add(UpdateSource source) {
    if (!sources.any((existing) => existing.id == source.id)) {
      sources.add(source);
    }
  }

  final custom = _customUpdateSource(customUrl);
  if (custom != null) {
    add(custom);
  }

  final standard = _standardUpdateSources();
  if (preferredSource != null) {
    final preferredCandidates = <UpdateSource>[...standard];
    if (custom != null) {
      preferredCandidates.insert(0, custom);
    }
    for (final source in preferredCandidates) {
      if (source.id == preferredSource) {
        add(source);
        break;
      }
    }
  }

  for (final source in standard) {
    add(source);
  }
  return sources;
}

UpdateSource? _customUpdateSource(String? raw) {
  if (raw == null || raw.trim().isEmpty) return null;
  final normalized = normalizeServerUrl(raw);
  final uri = tryParseServerUrl(normalized);
  if (uri == null) return null;
  return UpdateSource(updateSourceCustom, uri);
}

List<UpdateSource> _standardUpdateSources() {
  return [
    UpdateSource(updateSourceGithub, Uri.parse(appUpdateLatestJsonUrl)),
    for (final prefix in appUpdateMirrorPrefixes)
      UpdateSource(
        prefix.contains('ghfast')
            ? updateSourceGhfast
            : updateSourceGhproxy,
        Uri.parse(mirrorLatestJsonUrl(prefix)),
      ),
    UpdateSource(
      updateSourceApi,
      Uri.parse(appUpdateApiUrl),
      isApi: true,
    ),
  ];
}

typedef UpdateJsonFetcher = Future<Map<String, dynamic>> Function(Uri uri);

enum UpdateErrorKind { network, invalidResponse, missingApk }

class UpdateException implements Exception {
  const UpdateException(
    this.kind, {
    this.cause,
    this.statusCode,
    this.uri,
    this.bodySnippet,
    this.rateLimited = false,
  });

  final UpdateErrorKind kind;
  final Object? cause;
  final int? statusCode;
  final Uri? uri;
  final String? bodySnippet;
  final bool rateLimited;

  @override
  String toString() {
    final parts = [kind.name];
    if (statusCode != null) {
      parts.add('HTTP $statusCode');
    }
    if (rateLimited) {
      parts.add('rate-limited');
    }
    if (uri != null) {
      parts.add(uri.toString());
    }
    return 'UpdateException(${parts.join(', ')}'
        '${cause == null ? '' : '; $cause'})';
  }
}

class AppRelease {
  const AppRelease({
    required this.version,
    required this.tag,
    required this.apkUrl,
    required this.size,
    required this.changelog,
    this.sha256,
  });

  final String version;
  final String tag;
  final String apkUrl;
  final int size;
  final String changelog;
  final String? sha256;

  static AppRelease? fromGitHubApi(Map<String, dynamic> json) {
    final tag = (json['tag_name'] as String?)?.trim();
    if (tag == null || tag.isEmpty) return null;

    String? apkUrl;
    var size = 0;
    final assets = json['assets'];
    if (assets is List) {
      for (final asset in assets) {
        if (asset is! Map) continue;
        final name = (asset['name'] as String?)?.toLowerCase() ?? '';
        final url = asset['browser_download_url'] as String?;
        if (name.endsWith('.apk') && url != null && url.isNotEmpty) {
          apkUrl = url;
          size = (asset['size'] as num?)?.toInt() ?? 0;
          break;
        }
      }
    }
    if (apkUrl == null) return null;

    return AppRelease(
      version: normalizeVersion(tag),
      tag: tag,
      apkUrl: apkUrl,
      size: size,
      changelog: (json['body'] as String?)?.trim() ?? '',
    );
  }

  static AppRelease fromLatestJson(Map<String, dynamic> json) {
    final rawVersion =
        (json['version'] as String?)?.trim() ??
        (json['tag'] as String?)?.trim();
    final apkUrl =
        (json['apkUrl'] as String?)?.trim() ??
        (json['apk_url'] as String?)?.trim();
    if (rawVersion == null ||
        rawVersion.isEmpty ||
        apkUrl == null ||
        apkUrl.isEmpty) {
      throw const FormatException('latest.json is missing version or apkUrl');
    }

    final tag = (json['tag'] as String?)?.trim();
    final version = normalizeVersion(rawVersion);
    return AppRelease(
      version: version,
      tag: tag == null || tag.isEmpty ? 'v$version' : tag,
      apkUrl: apkUrl,
      size: (json['size'] as num?)?.toInt() ?? 0,
      changelog: (json['changelog'] as String?)?.trim() ?? '',
      sha256: (json['sha256'] as String?)?.trim(),
    );
  }
}

class AppUpdateResult {
  const AppUpdateResult({
    required this.currentVersion,
    this.release,
    this.updateAvailable = false,
    this.error,
  });

  final String currentVersion;
  final AppRelease? release;
  final bool updateAvailable;
  final UpdateException? error;
}

String normalizeVersion(String value) {
  var version = value.trim();
  if (version.startsWith('v') || version.startsWith('V')) {
    version = version.substring(1);
  }
  return version;
}

/// Compares semantic versions by their numeric major.minor.patch parts.
/// Build metadata and pre-release suffixes are ignored; missing parts are 0.
int compareSemanticVersions(String a, String b) {
  List<int> parts(String value) {
    var version = normalizeVersion(value).split('+').first.split('-').first;
    final chunks = version.split('.');
    return [
      for (var i = 0; i < 3; i++)
        int.tryParse(i < chunks.length ? chunks[i] : '0') ?? 0,
    ];
  }

  final aParts = parts(a);
  final bParts = parts(b);
  for (var i = 0; i < 3; i++) {
    if (aParts[i] != bParts[i]) {
      return aParts[i].compareTo(bParts[i]);
    }
  }
  return 0;
}

bool isVersionNewer(String latest, String current) {
  return compareSemanticVersions(latest, current) > 0;
}

String formatUpdateSize(int bytes) {
  if (bytes <= 0) return '';
  if (bytes >= 1024 * 1024) {
    return '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MB';
  }
  if (bytes >= 1024) {
    return '${(bytes / 1024).toStringAsFixed(1)} KB';
  }
  return '$bytes B';
}

class AppUpdateService {
  AppUpdateService({Dio? dio, UpdateJsonFetcher? fetcher})
    : _dio =
          dio ??
          Dio(
            BaseOptions(
              connectTimeout: const Duration(seconds: 10),
              receiveTimeout: const Duration(seconds: 20),
            ),
          ),
      _fetcher = fetcher;

  static final AppUpdateService instance = AppUpdateService();

  final Dio _dio;
  final UpdateJsonFetcher? _fetcher;

  Future<Map<String, dynamic>> _fetchJson(Uri uri) async {
    if (_fetcher != null) {
      return _fetcher(uri);
    }

    final response = await _dio.getUri<dynamic>(
      uri,
      options: Options(
        responseType: ResponseType.json,
        headers: const {
          'Accept': 'application/vnd.github+json, application/json',
          'User-Agent': 'Sylvakru-Updater',
        },
      ),
    );
    final data = response.data;
    if (data is Map) {
      return Map<String, dynamic>.from(data);
    }
    throw UpdateException(
      UpdateErrorKind.invalidResponse,
      uri: uri,
      bodySnippet: _bodySnippet(data),
    );
  }

  Future<String> currentVersion() async {
    try {
      final info = await PackageInfo.fromPlatform();
      if (info.version.isNotEmpty) {
        return info.version;
      }
    } catch (_) {
      // Fall back to the compile-time version on unsupported test hosts.
    }
    return versionNumber;
  }

  Future<AppRelease> fetchLatestRelease({
    String? customUrl,
    String? preferredSource,
  }) async {
    final sources = buildUpdateSources(
      customUrl: customUrl ?? customUpdateUrlNotifier.value,
      preferredSource: preferredSource ?? lastUpdateSourceNotifier.value,
    );
    final failures =
        <({UpdateSource source, UpdateException error})>[];

    for (final source in sources) {
      try {
        final release = await _fetchSource(source);
        lastUpdateSourceNotifier.value = source.id;
        return release;
      } catch (e) {
        final error = _toUpdateException(e, source.uri);
        _logFailure(source.id, error);
        failures.add((source: source, error: error));
        // A rate-limited API is a degradable failure: continue silently. If
        // every source fails, the UI shows the generic "cannot reach any
        // update source" message and never surfaces the API's 403 body.
      }
    }

    throw _allSourcesFailed(failures);
  }

  Future<AppRelease> _fetchSource(UpdateSource source) async {
    final data = await _fetchJson(source.uri);
    if (source.isApi) {
      final release = AppRelease.fromGitHubApi(data);
      if (release == null) {
        throw UpdateException(
          UpdateErrorKind.invalidResponse,
          uri: source.uri,
          bodySnippet: _bodySnippet(data),
        );
      }
      return release;
    }
    return AppRelease.fromLatestJson(data);
  }

  UpdateException _allSourcesFailed(
    List<({UpdateSource source, UpdateException error})> failures,
  ) {
    // API 403/429 rate limits are not a user-facing reason: the user cannot
    // act on them and they are only the last-resort source.
    final meaningful = failures
        .where((failure) {
          return !(failure.source.isApi && failure.error.rateLimited);
        })
        .toList();
    final chosen = meaningful.isEmpty ? null : meaningful.last.error;
    final hasNetworkFailure = failures.any(
      (failure) => failure.error.kind == UpdateErrorKind.network,
    );

    return UpdateException(
      hasNetworkFailure
          ? UpdateErrorKind.network
          : UpdateErrorKind.invalidResponse,
      cause: [for (final failure in failures) failure.error],
      statusCode: chosen?.statusCode,
      uri: chosen?.uri,
      bodySnippet: chosen?.bodySnippet,
    );
  }

  Future<AppUpdateResult> check({
    String? current,
    String? customUrl,
    String? preferredSource,
  }) async {
    final currentVersion = current ?? await this.currentVersion();
    try {
      final release = await fetchLatestRelease(
        customUrl: customUrl,
        preferredSource: preferredSource,
      );
      return AppUpdateResult(
        currentVersion: currentVersion,
        release: release,
        updateAvailable: isVersionNewer(release.version, currentVersion),
      );
    } on UpdateException catch (e) {
      return AppUpdateResult(currentVersion: currentVersion, error: e);
    } catch (e) {
      return AppUpdateResult(
        currentVersion: currentVersion,
        error: UpdateException(UpdateErrorKind.invalidResponse, cause: e),
      );
    }
  }

  UpdateException _toUpdateException(Object error, Uri uri) {
    if (error is UpdateException) {
      if (error.uri != null) return error;
      return UpdateException(
        error.kind,
        cause: error.cause,
        statusCode: error.statusCode,
        uri: uri,
        bodySnippet: error.bodySnippet,
        rateLimited: error.rateLimited,
      );
    }

    if (error is DioException) {
      final status = error.response?.statusCode;
      final body = _bodySnippet(error.response?.data ?? error.message);
      if (status != null) {
        return UpdateException(
          UpdateErrorKind.invalidResponse,
          cause: error,
          statusCode: status,
          uri: uri,
          bodySnippet: body,
          rateLimited: _isRateLimited(status, body),
        );
      }
      return UpdateException(
        _isNetworkError(error)
            ? UpdateErrorKind.network
            : UpdateErrorKind.invalidResponse,
        cause: error,
        uri: uri,
        bodySnippet: body,
      );
    }

    if (error is FormatException) {
      return UpdateException(
        UpdateErrorKind.invalidResponse,
        cause: error,
        uri: uri,
        bodySnippet: _bodySnippet(error.message),
      );
    }

    return UpdateException(
      _isNetworkError(error)
          ? UpdateErrorKind.network
          : UpdateErrorKind.invalidResponse,
      cause: error,
      uri: uri,
      bodySnippet: _bodySnippet(error.toString()),
    );
  }

  void _logFailure(String source, UpdateException error) {
    final status = error.statusCode == null
        ? error.kind.name
        : 'HTTP ${error.statusCode}';
    try {
      logger.output(
        '[Update] $source ${error.uri} -> $status'
        '${error.rateLimited ? ' (rate limited)' : ''}'
        '${error.bodySnippet == null ? '' : ' body=${error.bodySnippet}'}',
      );
    } catch (_) {
      // Logging is best-effort and must not replace the update error, especially
      // in tests where the logger file has not been initialized.
    }
  }

  static String _bodySnippet(Object? body) {
    final text = body is String ? body : body?.toString() ?? '';
    final compact = text.replaceAll(RegExp(r'\s+'), ' ').trim();
    return compact.length <= 200 ? compact : '${compact.substring(0, 200)}…';
  }

  static bool _isRateLimited(int? status, String body) {
    return (status == 403 || status == 429) &&
        body.toLowerCase().contains('rate limit');
  }

  static bool _isNetworkError(Object? error) {
    if (error == null) return false;
    if (error is UpdateException) {
      return error.kind == UpdateErrorKind.network;
    }
    if (error is DioException) {
      return error.type == DioExceptionType.connectionError ||
          error.type == DioExceptionType.connectionTimeout ||
          error.type == DioExceptionType.receiveTimeout ||
          error.type == DioExceptionType.sendTimeout ||
          error.type == DioExceptionType.badCertificate ||
          _isNetworkError(error.error);
    }
    return error is SocketException ||
        error is TimeoutException ||
        error is HandshakeException;
  }
}

class UpdateDownloadCancelled implements Exception {
  const UpdateDownloadCancelled();
}

class ApkDownloadService {
  ApkDownloadService({Dio? dio}) : _dio = dio ?? Dio();

  final Dio _dio;
  CancelToken? _cancelToken;

  Future<File> download(
    AppRelease release, {
    required Directory baseDirectory,
    void Function(int received, int total)? onProgress,
  }) async {
    final updatesDirectory = Directory('${baseDirectory.path}/updates');
    if (!await updatesDirectory.exists()) {
      await updatesDirectory.create(recursive: true);
    }
    await _deleteDownloadedApks(updatesDirectory);

    final file = File(
      '${updatesDirectory.path}/sylvakru-${release.version}.apk',
    );
    final cancelToken = CancelToken();
    _cancelToken = cancelToken;
    try {
      await _dio.download(
        release.apkUrl,
        file.path,
        cancelToken: cancelToken,
        onReceiveProgress: onProgress,
        options: Options(
          followRedirects: true,
          receiveTimeout: const Duration(minutes: 10),
        ),
      );
      return file;
    } on DioException catch (e) {
      await _deletePartialFile(file);
      if (CancelToken.isCancel(e)) {
        throw const UpdateDownloadCancelled();
      }
      rethrow;
    } catch (_) {
      await _deletePartialFile(file);
      rethrow;
    } finally {
      _cancelToken = null;
    }
  }

  void cancel() {
    _cancelToken?.cancel();
  }

  Future<void> _deletePartialFile(File file) async {
    try {
      if (await file.exists()) {
        await file.delete();
      }
    } catch (_) {
      // A failed cleanup must not hide the original download error.
    }
  }

  Future<void> _deleteDownloadedApks(Directory directory) async {
    await for (final entity in directory.list()) {
      if (entity is File && entity.path.toLowerCase().endsWith('.apk')) {
        try {
          await entity.delete();
        } catch (_) {
          // Ignore files that are still held by the system installer.
        }
      }
    }
  }

  /// Removes update packages left behind by earlier sessions. A package is
  /// removed when it is no longer newer than the installed app (the update
  /// succeeded) or when it has been sitting in cache for over a day.
  Future<void> cleanupOldUpdateFiles({
    Directory? baseDirectory,
    String? installedVersion,
  }) async {
    final root = baseDirectory ?? tmpDir;
    final updatesDirectory = Directory('${root.path}/updates');
    if (!await updatesDirectory.exists()) {
      return;
    }
    final currentVersion =
        installedVersion ?? await AppUpdateService().currentVersion();
    final cutoff = DateTime.now().subtract(const Duration(days: 1));
    await for (final entity in updatesDirectory.list()) {
      if (entity is! File || !entity.path.toLowerCase().endsWith('.apk')) {
        continue;
      }
      try {
        final name = entity.uri.pathSegments.last;
        final match = RegExp(r'^sylvakru-(.+)\.apk$').firstMatch(name);
        final fileVersion = match?.group(1);
        final stat = await entity.stat();
        final isInstalledVersion =
            fileVersion != null &&
            compareSemanticVersions(fileVersion, currentVersion) <= 0;
        if (isInstalledVersion || stat.modified.isBefore(cutoff)) {
          await entity.delete();
        }
      } catch (_) {
        // Best-effort cleanup only.
      }
    }
  }
}
