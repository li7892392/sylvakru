import 'package:audio_tags_lofty/audio_tags_lofty.dart';
import 'package:flutter/foundation.dart';
import 'package:sylvakru/base/audio_handler.dart';
import 'package:sylvakru/base/my_audio_metadata.dart';
import 'package:sylvakru/base/services/cassette_client.dart';
import 'package:sylvakru/base/services/interaction.dart';
import 'package:sylvakru/base/services/stream_client.dart';
import 'package:sylvakru/base/utils/common_utils.dart';

/// Plays catalog tracks directly through the Cassette Subsonic proxy.
///
/// This is deliberately separate from library playback: previews are temporary
/// metadata, never enter the local library/history, and never start a download.
final cassettePreview = CassettePreview();

class CassettePreview extends ChangeNotifier {
  CassettePreview() {
    currentSongNotifier.addListener(notifyListeners);
    isPlayingNotifier.addListener(notifyListeners);
  }

  bool isActive(CassetteTrack track) {
    final subsonicId = track.subsonicId?.trim();
    final song = currentSongNotifier.value;
    return subsonicId != null &&
        subsonicId.isNotEmpty &&
        song?.isPreview == true &&
        song?.id == subsonicId;
  }

  /// Starts a stream preview, or stops the current one when the same row is
  /// tapped again. A missing subsonicId is a server capability issue and must
  /// never fall back to downloading.
  Future<void> toggle(CassetteTrack track) async {
    final subsonicId = track.subsonicId?.trim();
    if (subsonicId == null || subsonicId.isEmpty) {
      showCenterMessage(
        getAppLocalizations().cassetteServerUpgradeRequired,
      );
      return;
    }

    if (isActive(track)) {
      await audioHandler.clear();
      return;
    }

    final client = streamClient;
    final coverUrl = client is CassetteClient
        ? client.coverProxyUrl(track.platform, track.platformId)
        : null;

    final metadata = MyAudioMetadata(
      AudioMetadata(
        title: track.title,
        artist: track.artist,
        album: track.album,
        duration: track.durationSec == null
            ? null
            : Duration(seconds: track.durationSec!),
      ),
      id: subsonicId,
      isPreview: true,
      pictureUrl: coverUrl,
    );

    await audioHandler.setPlayQueue([metadata], 0);
  }
}
