import 'dart:io';

import 'package:audio_tags_lofty/audio_tags_lofty.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sylvakru/base/app.dart';
import 'package:sylvakru/base/audio_handler.dart';
import 'package:sylvakru/base/my_audio_metadata.dart';
import 'package:sylvakru/base/services/cassette_client.dart';
import 'package:sylvakru/base/services/cassette_downloads.dart';
import 'package:sylvakru/base/services/cassette_preview.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUpAll(() {
    appSupportDir = Directory.systemTemp.createTempSync(
      'sylvakru_preview_test',
    );
    sourceType = .cassette;
    isStreamSource = true;
    isNotStreamSource = false;
  });

  tearDown(() {
    currentSongNotifier.value = null;
  });

  test('preview identity is the server-provided subsonicId', () {
    final track = const CassetteTrack(
      platform: 'netease',
      platformId: '123',
      subsonicId: 'on-wy-abc',
      title: 'Song',
    );
    final preview = MyAudioMetadata(
      AudioMetadata(title: 'Song'),
      id: 'on-wy-abc',
      isPreview: true,
    );

    currentSongNotifier.value = preview;

    expect(cassettePreview.isActive(track), isTrue);
    expect(
      cassettePreview.isActive(
        const CassetteTrack(
          platform: 'netease',
          platformId: '123',
          subsonicId: 'different',
          title: 'Song',
        ),
      ),
      isFalse,
    );
  });

  test('missing subsonicId never starts a download fallback', () async {
    const track = CassetteTrack(
      platform: 'netease',
      platformId: '123',
      title: 'Song',
    );

    await cassettePreview.toggle(track);

    expect(cassetteDownloads.jobOf(track), isNull);
  });
}
