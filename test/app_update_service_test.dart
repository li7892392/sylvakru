import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:sylvakru/base/data/update_preferences.dart';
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

  group('update source order', () {
    test('default order is GitHub, mirrors, then API', () {
      final sources = buildUpdateSources();

      expect(
        sources.map((source) => source.id),
        [
          updateSourceGithub,
          updateSourceGhfast,
          updateSourceGhproxy,
          updateSourceApi,
        ],
      );
      expect(sources[0].uri.toString(), appUpdateLatestJsonUrl);
      expect(
        sources[1].uri.toString(),
        'https://ghfast.top/https://github.com/li7892392/sylvakru/releases/latest/download/latest.json',
      );
      expect(
        sources[2].uri.toString(),
        'https://gh-proxy.com/https://github.com/li7892392/sylvakru/releases/latest/download/latest.json',
      );
      expect(sources.last.uri.toString(), appUpdateApiUrl);
    });

    test('custom URL is first and a previously working source is preferred',
        () {
      final sources = buildUpdateSources(
        customUrl: 'https://my.example/update.json',
        preferredSource: updateSourceGhproxy,
      );

      expect(
        sources.map((source) => source.id),
        [
          updateSourceCustom,
          updateSourceGhproxy,
          updateSourceGithub,
          updateSourceGhfast,
          updateSourceApi,
        ],
      );
      expect(sources.first.uri.toString(), 'https://my.example/update.json');
    });

    test('invalid custom URL is ignored', () {
      final sources = buildUpdateSources(customUrl: 'http://');
      expect(sources.first.id, updateSourceGithub);
      expect(sources.length, 4);
    });
  });

  group('AppUpdateService.check', () {
    setUp(() {
      customUpdateUrlNotifier.value = '';
      lastUpdateSourceNotifier.value = '';
    });

    test('uses GitHub latest.json first', () async {
      final calls = <String>[];
      final service = AppUpdateService(
        fetcher: (uri) async {
          calls.add(uri.toString());
          return latestJson(version: '4.6.4');
        },
      );

      final result = await service.check(current: '4.6.3');

      expect(result.error, isNull);
      expect(result.release!.version, '4.6.4');
      expect(calls, [appUpdateLatestJsonUrl]);
      expect(lastUpdateSourceNotifier.value, updateSourceGithub);
    });

    test('custom URL takes priority', () async {
      final calls = <String>[];
      final service = AppUpdateService(
        fetcher: (uri) async {
          calls.add(uri.toString());
          return latestJson(version: '4.6.4');
        },
      );

      final result = await service.check(
        current: '4.6.3',
        customUrl: 'https://my.example/update.json',
      );

      expect(result.error, isNull);
      expect(result.release!.version, '4.6.4');
      expect(calls, ['https://my.example/update.json']);
      expect(lastUpdateSourceNotifier.value, updateSourceCustom);
    });

    test('falls through GitHub then mirrors in order', () async {
      final calls = <String>[];
      final service = AppUpdateService(
        fetcher: (uri) async {
          calls.add(uri.toString());
          if (uri.host == 'gh-proxy.com') {
            return latestJson(version: '4.6.4');
          }
          throw const SocketException('unreachable');
        },
      );

      final result = await service.check(current: '4.6.3');

      expect(result.error, isNull);
      expect(result.release!.version, '4.6.4');
      expect(calls, [
        appUpdateLatestJsonUrl,
        'https://ghfast.top/https://github.com/li7892392/sylvakru/releases/latest/download/latest.json',
        'https://gh-proxy.com/https://github.com/li7892392/sylvakru/releases/latest/download/latest.json',
      ]);
      expect(lastUpdateSourceNotifier.value, updateSourceGhproxy);
    });

    test('uses the API only after all latest.json sources fail', () async {
      final calls = <String>[];
      final service = AppUpdateService(
        fetcher: (uri) async {
          calls.add(uri.toString());
          if (uri.host == 'api.github.com') {
            return githubRelease(tag: 'v4.6.4');
          }
          throw const SocketException('unreachable');
        },
      );

      final result = await service.check(current: '4.6.3');

      expect(result.error, isNull);
      expect(result.release!.version, '4.6.4');
      expect(calls.last, appUpdateApiUrl);
      expect(calls.length, 4);
    });

    test('a rate-limited API is skipped and not surfaced', () async {
      final service = AppUpdateService(
        fetcher: (uri) async {
          if (uri.host == 'api.github.com') {
            throw UpdateException(
              UpdateErrorKind.invalidResponse,
              statusCode: 403,
              uri: uri,
              bodySnippet: 'API rate limit exceeded',
              rateLimited: true,
            );
          }
          throw const SocketException('unreachable');
        },
      );

      final result = await service.check(current: '4.6.3');

      expect(result.error, isNotNull);
      expect(result.error!.kind, UpdateErrorKind.network);
      expect(result.error!.statusCode, isNull);
      expect(result.error!.rateLimited, isFalse);
      expect((result.error!.cause as List).length, 4);
    });

    test('all sources failing returns a readable network error', () async {
      final service = AppUpdateService(
        fetcher: (uri) async {
          throw const SocketException('offline');
        },
      );

      final result = await service.check(current: '4.6.3');

      expect(result.updateAvailable, isFalse);
      expect(result.error, isNotNull);
      expect(result.error!.kind, UpdateErrorKind.network);
      expect((result.error!.cause as List).length, 4);
    });

    test('latest.json missing version/apkUrl fails as invalidResponse',
        () async {
      final service = AppUpdateService(
        fetcher: (uri) async {
          if (uri.host == 'api.github.com') {
            throw UpdateException(
              UpdateErrorKind.invalidResponse,
              statusCode: 500,
              uri: uri,
            );
          }
          return {'version': '4.6.4'};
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
