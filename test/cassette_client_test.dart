import 'package:flutter_test/flutter_test.dart';
import 'package:sylvakru/base/services/cassette_client.dart';
import 'package:sylvakru/base/services/emby_client.dart';
import 'package:sylvakru/base/services/navidrome_client.dart';
import 'package:sylvakru/base/services/webdav_client.dart';
import 'package:sylvakru/base/utils/server_url.dart';

void main() {
  group('CassetteClient URL handling', () {
    test('normalize adds a scheme and removes trailing slashes', () {
      expect(
        CassetteClient.normalize('192.168.6.200:3030'),
        'http://192.168.6.200:3030',
      );
      expect(CassetteClient.normalize('http://x:1/'), 'http://x:1');
      expect(CassetteClient.normalize('  http://x:1///  '), 'http://x:1');
      expect(CassetteClient.normalize(''), '');
    });

    test('buildApiUri keeps a base path and appends API paths', () {
      expect(
        CassetteClient.buildApiUri(
          '192.168.6.200:3030',
          '/api/discover/daily',
        ).toString(),
        'http://192.168.6.200:3030/api/discover/daily',
      );
      expect(
        CassetteClient.buildApiUri(
          'http://x:1/cassette',
          'api/discover/daily',
        ).toString(),
        'http://x:1/cassette/api/discover/daily',
      );
    });

    test('invalid URLs throw a catchable ServerUrlException', () {
      expect(
        () => CassetteClient.buildApiUri('', '/api/discover/daily'),
        throwsA(isA<ServerUrlException>()),
      );
      expect(
        () => CassetteClient.buildApiUri('http://', '/api/discover/daily'),
        throwsA(isA<ServerUrlException>()),
      );
      expect(
        () => CassetteClient.buildApiUri('ftp://host', '/api/discover/daily'),
        throwsA(isA<ServerUrlException>()),
      );
    });

    test('the client stores a normalized base URL', () {
      final client = CassetteClient(
        baseUrl: '192.168.6.200:3030/',
        username: 'user',
        password: 'key',
      );

      expect(client.baseUrl, 'http://192.168.6.200:3030');
    });

    test('coverProxyUrl builds the authenticated image proxy URL', () {
      final client = CassetteClient(
        baseUrl: 'http://192.168.6.200:3030',
        username: 'user',
        password: 'secret key',
      );

      final uri = Uri.parse(client.coverProxyUrl('wy', 'id/1?x=2')!);

      expect(uri.origin, 'http://192.168.6.200:3030');
      expect(uri.path, '/api/online/cover');
      expect(uri.queryParameters['platform'], 'wy');
      expect(uri.queryParameters['id'], 'id/1?x=2');
      expect(uri.queryParameters['apiKey'], 'secret key');
      expect(uri.toString(), contains('id=id%2F1%3Fx%3D2'));
    });

    test('coverProxyUrl returns null when platform or id is missing', () {
      final client = CassetteClient(
        baseUrl: 'http://192.168.6.200:3030',
        username: 'user',
        password: 'key',
      );

      expect(client.coverProxyUrl('', '123'), isNull);
      expect(client.coverProxyUrl('wy', ''), isNull);
      expect(client.coverProxyUrl('  ', '  '), isNull);
    });

    test('coverProxyUrl returns null for an invalid base URL', () {
      final client = CassetteClient(
        baseUrl: '',
        username: 'user',
        password: 'key',
      );

      expect(client.coverProxyUrl('wy', '123'), isNull);
    });

    test('streams the server-provided subsonicId through /rest/stream', () {
      final client = CassetteClient(
        baseUrl: 'http://192.168.6.200:3030',
        username: 'user',
        password: 'key',
      );

      final uri = Uri.parse(client.getStreamUrl('on-wy-abc'));

      expect(uri.path, endsWith('/rest/stream.view'));
      expect(uri.queryParameters['id'], 'on-wy-abc');
      expect(uri.queryParameters['apiKey'], 'key');
    });

    test('Navidrome and Emby clients normalize scheme-less URLs too', () {
      final navidrome = NavidromeClient(
        baseUrl: '192.168.6.200:3030',
        username: 'user',
        password: 'password',
      );
      final emby = EmbyClient(
        baseUrl: '192.168.6.200:8096/',
        username: 'user',
        password: 'password',
      );
      final webdav = WebDavClient(
        baseUrl: '192.168.6.200:5005/dav/',
        username: 'user',
        password: 'password',
      );

      expect(navidrome.baseUrl, 'http://192.168.6.200:3030');
      expect(emby.baseUrl, 'http://192.168.6.200:8096');
      expect(webdav.baseUrl, 'http://192.168.6.200:5005/dav');
      expect(webdav.cleanBaseUrl, 'http://192.168.6.200:5005');
      expect(webdav.initialPath, '/dav');
    });
  });

  group('CassetteTrack', () {
    test('parses catalog fields and uses the platform id as identity', () {
      final track = CassetteTrack.fromMap({
        'platform': 'netease',
        'platformId': '123',
        'subsonicId': 'on-wy-abc',
        'title': 'Song',
        'artist': 'Artist',
        'album': 'Album',
        'durationSec': 245,
        'coverUrl': 'http://host/cover.jpg',
        'qualitys': [
          '320k',
          {'name': 'flac'},
        ],
      });

      expect(track.key, 'netease:123');
      expect(track.subsonicId, 'on-wy-abc');
      expect(track.title, 'Song');
      expect(track.artist, 'Artist');
      expect(track.durationSec, 245);
      expect(track.qualitys, ['320k', 'flac']);
    });

    test('uses cassette cover and falls back to legacy coverUrl', () {
      final withCover = CassetteTrack.fromMap({
        'title': 'Song',
        'cover': 'http://host/new.jpg',
      });
      final legacy = CassetteTrack.fromMap({
        'title': 'Song',
        'coverUrl': 'http://host/old.jpg',
      });
      final both = CassetteTrack.fromMap({
        'title': 'Song',
        'cover': 'http://host/new.jpg',
        'coverUrl': 'http://host/old.jpg',
      });

      expect(withCover.coverUrl, 'http://host/new.jpg');
      expect(legacy.coverUrl, 'http://host/old.jpg');
      expect(both.coverUrl, 'http://host/new.jpg');
    });

    test('ignores a blank cover before falling back to coverUrl', () {
      final track = CassetteTrack.fromMap({
        'title': 'Song',
        'cover': '   ',
        'coverUrl': 'http://host/old.jpg',
      });

      expect(track.coverUrl, 'http://host/old.jpg');
    });

    test('keeps subsonicId absent when the server has not deployed it', () {
      final track = CassetteTrack.fromMap({
        'platform': 'netease',
        'platformId': '123',
        'title': 'Song',
      });

      expect(track.subsonicId, isNull);
    });

    test('falls back to title and artist when platformId is missing', () {
      final track = CassetteTrack.fromMap({
        'platform': 'qq',
        'title': 'Song',
        'artist': 'Artist',
      });

      expect(track.key, 'qq:Song:Artist');
    });

    test('skips empty and non-map entries in a list', () {
      final tracks = CassetteTrack.listFrom([
        {'title': 'One', 'platformId': 1},
        'junk',
        {'title': ''},
      ]);

      expect(tracks, hasLength(1));
      expect(tracks.single.platformId, '1');
    });
  });

  group('CassetteDownloadJob', () {
    test('normalizes 0..100 progress to a fraction', () {
      const job = CassetteDownloadJob(status: 'downloading', progress: 50);

      expect(job.isActive, isTrue);
      expect(job.fraction, 0.5);
    });

    test('keeps 0..1 progress and recognizes finished statuses', () {
      const job = CassetteDownloadJob(status: 'COMPLETED', progress: 1);

      expect(job.isCompleted, isTrue);
      expect(job.isActive, isFalse);
      expect(job.fraction, 1);
    });

    test('recognizes failure statuses', () {
      const job = CassetteDownloadJob(status: 'failed');

      expect(job.isFailed, isTrue);
      expect(job.isActive, isFalse);
    });
  });

  test('parses chart metadata', () {
    final chart = CassetteChart.fromMap({
      'id': 'hot',
      'name': 'Hot',
      'description': 'desc',
      'count': 30,
    });

    expect(chart.id, 'hot');
    expect(chart.name, 'Hot');
    expect(chart.count, 30);
  });
}
