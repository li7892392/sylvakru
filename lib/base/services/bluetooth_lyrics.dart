import 'package:flutter/foundation.dart';
import 'package:sylvakru/base/services/lyric.dart';

/// Where the current lyric line is written in the Bluetooth media metadata.
enum BluetoothLyricsLayout { titleLyric, artistLyric, albumLyric }

const int bluetoothLyricsMinOffsetMs = -2000;
const int bluetoothLyricsMaxOffsetMs = 2000;
const int bluetoothLyricsDefaultOffsetMs = 0;

const int bluetoothLyricsMinMaxChars = 10;
const int bluetoothLyricsMaxMaxChars = 60;
const int bluetoothLyricsDefaultMaxChars = 30;

/// Off by default so existing users see no change in their car head unit.
final bluetoothLyricsEnabledNotifier = ValueNotifier(false);
final bluetoothLyricsLayoutNotifier = ValueNotifier(
  BluetoothLyricsLayout.titleLyric,
);
final bluetoothLyricsOffsetMsNotifier = ValueNotifier(
  bluetoothLyricsDefaultOffsetMs,
);
final bluetoothLyricsMaxCharsNotifier = ValueNotifier(
  bluetoothLyricsDefaultMaxChars,
);

int clampBluetoothLyricsOffsetMs(int value) {
  return value.clamp(bluetoothLyricsMinOffsetMs, bluetoothLyricsMaxOffsetMs);
}

int clampBluetoothLyricsMaxChars(int value) {
  return value.clamp(bluetoothLyricsMinMaxChars, bluetoothLyricsMaxMaxChars);
}

/// Trims and shortens a lyric line to at most [maxChars] user-perceived
/// characters (runes), counting the trailing ellipsis in the limit.
String formatBluetoothLyricLine(String line, int maxChars) {
  final text = line.trim();
  if (maxChars <= 0) {
    return text;
  }
  final runes = text.runes.toList();
  if (runes.length <= maxChars) {
    return text;
  }
  if (maxChars == 1) {
    return '…';
  }
  return '${String.fromCharCodes(runes.take(maxChars - 1))}…';
}

/// Formats an offset for the settings UI, e.g. `+200 ms` / `-100 ms`.
String formatBluetoothOffset(int offsetMs) {
  return offsetMs > 0 ? '+$offsetMs ms' : '$offsetMs ms';
}

/// Index of the lyric line active at [position], or -1 before the first line.
/// Mirrors the line selection used for the on-screen lyrics: lines sharing a
/// start timestamp resolve to the first of the group and the last line keeps
/// showing until the song ends.
int lyricLineIndexAt(List<LyricLine> lines, Duration position) {
  if (lines.isEmpty) {
    return -1;
  }
  if (position >= lines.last.start) {
    return lines.length - 1;
  }
  var current = -1;
  for (var i = 0; i < lines.length; i++) {
    final line = lines[i];
    if (position < line.start) {
      break;
    }
    if (current == -1 || line.start > lines[current].start) {
      current = i;
    }
  }
  return current;
}

/// Builds the title/artist/album triple sent to car head units for a lyric
/// line. Empty artist/album values never leave dangling separators.
({String title, String artist, String album}) buildBluetoothLyricsMetadata({
  required BluetoothLyricsLayout layout,
  required String lyricLine,
  required String songTitle,
  required String artist,
  required String album,
}) {
  final titleArtist = [songTitle, artist]
      .where((e) => e.isNotEmpty)
      .join(' - ');
  final artistAlbum = [artist, album]
      .where((e) => e.isNotEmpty)
      .join(' - ');

  switch (layout) {
    case BluetoothLyricsLayout.titleLyric:
      return (title: lyricLine, artist: titleArtist, album: album);
    case BluetoothLyricsLayout.artistLyric:
      return (title: songTitle, artist: lyricLine, album: artistAlbum);
    case BluetoothLyricsLayout.albumLyric:
      return (title: titleArtist, artist: album, album: lyricLine);
  }
}
