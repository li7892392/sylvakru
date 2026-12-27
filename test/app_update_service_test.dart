import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sylvakru/base/services/app_update_service.dart';

Map<String, dynamic> githubRelease({
  String tag = 'v4.6.4',
  String body = 'Fixes and improvements',
}) {
  return {
    'tag_name': tag,
    'body': body,
    'assets': [
      {
        'name': 'latest.json',
        'browser_download_url':
            'https://example.com/download/latest.json',
        'size': 123,
      },
      {
        'name': 'app-release.apk',
        'browser_download_url':
            'https://example.com/download/app-release.apk',
        'size': 209107583,
      },
    ],
  };
}

Map<String, dynamic> latestJson({
  String version = '4.6.4',
  String tag = 'v4.6.4',
  String changelog = 'Fixes and improvements',
}) {
  return {
    'version': version,
    'tag': tag,
    'apkUrl': 'https://example.com/download/app-release.apk',
    'sha256': 'abc123',
    'size': 209107583,
    'changelog': changelog,
  };
}

void main() {
  group('compareSemanticVersions', () {
    test('compares numeric major.minor.patch parts', () {
      expect(compareSemanticVersions('4.6.4', '4.6.3'), greaterThan(0));
      expect(compareSemanticVersions('4.6.3', '4.6.4'), lessThan(0));
      expect(compareSemanticVersions('4.10.0', '4.9.9'), greaterThan(0));
      expect(compareSemanticVersions('5.0', '4.99.99'), greaterThan(0));
    });

    test('ignores a leading v, build metadata and pre-release suffixes', () {
      expect(compareSemanticVersions('v4.6.3', '4.6.3'), 0);
      expect(compareSemanticVersions('4.6.3+15', '4.6.3'), 0);
      expect(compareSemanticVersions('4.6.3-beta.1', '4.6.3'), 0);
    });

    test('treats missing parts as zero', () {
      expect(compareSemanticVersions('4.6', '4.6.0'), 0);
      expect(compareSemanticVersions('4.6.1', '4.6'), greaterThan(0));
    });
  });

  group('AppRelease', () {
    test('parses the GitHub releases API and picks the APK asset', () {
      final release = AppRelease.fromGitHubApi(githubRelease());
      expect(release, isNotNull);
      expect(release!.version, '4.6.4');
      expect(release.tag, 'v4.6.4');
      expect(release.apkUrl, 'https://example.com/download/app-release.apk');
      expect(release.size, 209107583);
      expect(release.changelog, 'Fixes and improvements');
    });

    test('parses the latest.json fallback shape', () {
      final release = AppRelease.fromLatestJson(latestJson());
      expect(release.version, '4.6.4');
      expect(release.tag, 'v4.6.4');
      expect(release.sha256, 'abc123');
      expect(release.size, 209107583);
    });

    test('rejects an API release without an APK asset', () {
      final json = githubRelease();
      json['assets'] = [
        {'name': 'latest.json', 'browser_download_url': 'https://example.com'},
      ];
      expect(AppRelease.fromGitHubApi(json), isNull);
    });
  });

  group('AppUpdateService.check', () {
    test('prefers latest.json and does not call the GitHub API', () async {
      final calls = <String>[];
      final service = AppUpdateService(
        fetcher: (uri) async {
          calls.add(uri.toString());
          if (uri.toString() == appUpdateLatestJsonUrl) {
            return latestJson(version: '4.6.4');
          }
          throw Exception('API should not be called');
        },
      );

      final result = await service.check(current: '4.6.3');

      expect(result.error, isNull);
      expect(result.release!.version, '4.6.4');
      expect(calls, [appUpdateLatestJsonUrl]);
    });

    test('reports no update when the installed version is current', () async {
      final service = AppUpdateService(
        fetcher: (_) async => latestJson(version: '4.6.3'),
      );
      final result = await service.check(current: '4.6.3');

      expect(result.error, isNull);
      expect(result.updateAvailable, isFalse);
      expect(result.release!.version, '4.6.3');
    });

    test('reports an update when latest.json has a newer version', () async {
      final service = AppUpdateService(
        fetcher: (_) async => latestJson(version: '4.6.4'),
      );
      final result = await service.check(current: '4.6.3');

      expect(result.error, isNull);
      expect(result.updateAvailable, isTrue);
      expect(result.release!.version, '4.6.4');
    });

    test('falls back to the GitHub API when latest.json fails', () async {
      final service = AppUpdateService(
        fetcher: (uri) async {
          if (uri.toString() == appUpdateLatestJsonUrl) {
            throw Exception('latest.json unavailable');
          }
          return githubRelease(tag: 'v4.6.4');
        },
      );

      final result = await service.check(current: '4.6.3');

      expect(result.error, isNull);
      expect(result.updateAvailable, isTrue);
      expect(result.release!.version, '4.6.4');
    });

    test('latest.json keeps working while the API is rate limited', () async {
      final requests = <String>[];
      final dio = Dio()
        ..httpClientAdapter = _StubHttpAdapter((options) {
          requests.add(options.uri.toString());
          if (options.uri.toString() == appUpdateLatestJsonUrl) {
            return _jsonResponse(latestJson(version: '4.6.4'));
          }
          return _jsonResponse({
            'message': 'API rate limit exceeded',
          }, status: 403);
        });

      final result = await AppUpdateService(
        dio: dio,
      ).check(current: '4.6.3');

      expect(result.error, isNull);
      expect(result.release!.version, '4.6.4');
      expect(requests, [appUpdateLatestJsonUrl]);
    });

    test('both sources fail with invalidResponse and an HTTP status', () async {
      final dio = Dio()
        ..httpClientAdapter = _StubHttpAdapter((options) {
          if (options.uri.toString() == appUpdateLatestJsonUrl) {
            throw const SocketException('offline');
          }
          return _jsonResponse({
            'message': 'API rate limit exceeded for 1.2.3.4',
          }, status: 403);
        });

      final result = await AppUpdateService(
        dio: dio,
      ).check(current: '4.6.3');

      expect(result.updateAvailable, isFalse);
      expect(result.error, isNotNull);
      expect(result.error!.kind, UpdateErrorKind.invalidResponse);
      expect(result.error!.statusCode, 403);
      expect(result.error!.rateLimited, isTrue);
    });

    test('latest.json missing version/apkUrl fails as invalidResponse',
        () async {
      final service = AppUpdateService(
        fetcher: (uri) async {
          if (uri.toString() == appUpdateLatestJsonUrl) {
            return {'version': '4.6.4'};
          }
          throw UpdateException(
            UpdateErrorKind.invalidResponse,
            statusCode: 500,
            uri: uri,
          );
        },
      );

      final result = await service.check(current: '4.6.3');

      expect(result.updateAvailable, isFalse);
      expect(result.error!.kind, UpdateErrorKind.invalidResponse);
      expect(result.error!.statusCode, 500);
    });
  });

  group('ApkDownloadService.cleanupOldUpdateFiles', () {
    test('removes packages that are not newer than the installed version',
        () async {
      final root = await Directory.systemTemp.createTemp('sylvakru_update_');
      final updates = Directory('${root.path}/updates');
      await updates.create(recursive: true);
      final installed = File('${updates.path}/sylvakru-4.6.3.apk')
        ..writeAsStringSync('old');
      final pending = File('${updates.path}/sylvakru-4.6.4.apk')
        ..writeAsStringSync('new');

      try {
        await ApkDownloadService().cleanupOldUpdateFiles(
          baseDirectory: root,
          installedVersion: '4.6.3',
        );
        expect(await installed.exists(), isFalse);
        expect(await pending.exists(), isTrue);
      } finally {
        await root.delete(recursive: true);
      }
    });
  });
}

class _StubHttpAdapter implements HttpClientAdapter {
  _StubHttpAdapter(this.handler);

  final ResponseBody Function(RequestOptions options) handler;

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    return handler(options);
  }

  @override
  void close({bool force = false}) {}
}

ResponseBody _jsonResponse(Map<String, dynamic> data, {int status = 200}) {
  return ResponseBody.fromString(
    jsonEncode(data),
    status,
    headers: {
      'content-type': ['application/json'],
    },
  );
}
