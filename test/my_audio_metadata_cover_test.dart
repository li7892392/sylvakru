import 'dart:io';

import 'package:audio_tags_lofty/audio_tags_lofty.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sylvakru/base/app.dart';
import 'package:sylvakru/base/data/library.dart';
import 'package:sylvakru/base/my_audio_metadata.dart';

void main() {
  setUpAll(() {
    appSupportDir = Directory.systemTemp.createTempSync(
      'sylvakru_cover_test',
    );
    sourceType = .navidrome;
    isStreamSource = true;
    isNotStreamSource = false;
    library = Library();
  });

  setUp(() {
    library.id2Song.clear();
    library.songList.clear();
  });

  group('MyAudioMetadata Subsonic cover art', () {
    test('preview metadata uses subsonic id and external cover', () {
      final metadata = MyAudioMetadata(
        AudioMetadata(title: 'Preview', artist: 'Artist'),
        id: 'on-wy-abc',
        isPreview: true,
        pictureUrl: 'https://cdn.example/cover.jpg',
      );

      expect(metadata.isPreview, isTrue);
      expect(metadata.id, 'on-wy-abc');
      expect(metadata.picture.id, 'on-wy-abc');
      expect(
        metadata.picture.networkUrl,
        'https://cdn.example/cover.jpg',
      );
      expect(metadata.playCount, 0);
      expect(metadata.cachePath, isNull);
    });

    test('uses coverArt instead of the bare song id', () {
      final metadata = MyAudioMetadata.fromMap({
        'id': 'tr-40',
        'title': 'G-BLOCK CYPHER',
        'coverArt': 'al-9',
      }, .navidrome);

      expect(metadata.id, 'tr-40');
      expect(metadata.coverId, 'al-9');
      expect(metadata.picture.id, 'al-9');
    });

    test('falls back to the song id when coverArt is missing', () {
      final metadata = MyAudioMetadata.fromMap({
        'id': 'tr-40',
        'title': 'G-BLOCK CYPHER',
      }, .navidrome);

      expect(metadata.coverId, isNull);
      expect(metadata.picture.id, 'tr-40');
    });

    test('treats a blank coverArt as missing', () {
      final metadata = MyAudioMetadata.fromMap({
        'id': 'tr-41',
        'title': 'Blank cover art',
        'coverArt': '   ',
      }, .navidrome);

      expect(metadata.coverId, isNull);
      expect(metadata.picture.id, 'tr-41');
    });

    test('blank coverArt still uses the legacy coverId when present', () {
      final metadata = MyAudioMetadata.fromMap({
        'id': 'tr-45',
        'title': 'Blank coverArt with legacy field',
        'coverArt': ' ',
        'coverId': 'legacy-cover-2',
      }, .navidrome);

      expect(metadata.coverId, 'legacy-cover-2');
      expect(metadata.picture.id, 'legacy-cover-2');
    });

    test('keeps the legacy coverId field as a fallback', () {
      final metadata = MyAudioMetadata.fromMap({
        'id': 'tr-42',
        'title': 'Legacy field',
        'coverId': 'legacy-cover',
      }, .navidrome);

      expect(metadata.coverId, 'legacy-cover');
      expect(metadata.picture.id, 'legacy-cover');
    });

    test('prefers coverArt over legacy coverId', () {
      final metadata = MyAudioMetadata.fromMap({
        'id': 'tr-43',
        'title': 'Both fields',
        'coverArt': 'al-10',
        'coverId': 'legacy-cover',
      }, .navidrome);

      expect(metadata.coverId, 'al-10');
      expect(metadata.picture.id, 'al-10');
    });

    test('refreshes the cached metadata object with a new cover id', () {
      final first = MyAudioMetadata.fromMap({
        'id': 'tr-44',
        'title': 'Cached row',
        'coverArt': 'al-1',
      }, .navidrome);
      final refreshed = MyAudioMetadata.fromMap({
        'id': 'tr-44',
        'title': 'Cached row',
        'coverArt': 'al-2',
      }, .navidrome);

      expect(identical(first, refreshed), isTrue);
      expect(refreshed.coverId, 'al-2');
      expect(refreshed.picture.id, 'al-2');
    });
  });
}
