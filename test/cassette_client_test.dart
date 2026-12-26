import 'package:flutter_test/flutter_test.dart';
import 'package:sylvakru/base/services/cassette_client.dart';

void main() {
  group('CassetteTrack', () {
    test('parses catalog fields and uses the platform id as identity', () {
      final track = CassetteTrack.fromMap({
        'platform': 'netease',
        'platformId': '123',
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
      expect(track.title, 'Song');
      expect(track.artist, 'Artist');
      expect(track.durationSec, 245);
      expect(track.qualitys, ['320k', 'flac']);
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
