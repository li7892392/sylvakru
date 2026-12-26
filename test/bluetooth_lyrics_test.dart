import 'package:flutter_test/flutter_test.dart';
import 'package:sylvakru/base/services/bluetooth_lyrics.dart';
import 'package:sylvakru/base/services/lyric.dart';

List<LyricLine> lines(List<int> startMs) {
  return [
    for (final ms in startMs) LyricLine(Duration(milliseconds: ms), '', []),
  ];
}

void main() {
  group('formatBluetoothLyricLine', () {
    test('trims and leaves short lines untouched', () {
      expect(formatBluetoothLyricLine('  hello  ', 10), 'hello');
      expect(formatBluetoothLyricLine('', 10), '');
    });

    test('truncates with an ellipsis that counts toward the limit', () {
      expect(formatBluetoothLyricLine('abcdef', 4), 'abc…');
      expect(formatBluetoothLyricLine('你好世界再见', 3), '你好…');
    });

    test('a limit of one produces just the ellipsis', () {
      expect(formatBluetoothLyricLine('abc', 1), '…');
    });
  });

  group('buildBluetoothLyricsMetadata', () {
    test('title layout puts the lyric in the title', () {
      final metadata = buildBluetoothLyricsMetadata(
        layout: BluetoothLyricsLayout.titleLyric,
        lyricLine: 'hello',
        songTitle: 'Song',
        artist: 'Artist',
        album: 'Album',
      );
      expect(metadata, (
        title: 'hello',
        artist: 'Song - Artist',
        album: 'Album',
      ));
    });

    test('artist layout puts the lyric in the artist', () {
      final metadata = buildBluetoothLyricsMetadata(
        layout: BluetoothLyricsLayout.artistLyric,
        lyricLine: 'hello',
        songTitle: 'Song',
        artist: 'Artist',
        album: 'Album',
      );
      expect(metadata, (
        title: 'Song',
        artist: 'hello',
        album: 'Artist - Album',
      ));
    });

    test('album layout puts the lyric in the album', () {
      final metadata = buildBluetoothLyricsMetadata(
        layout: BluetoothLyricsLayout.albumLyric,
        lyricLine: 'hello',
        songTitle: 'Song',
        artist: 'Artist',
        album: 'Album',
      );
      expect(metadata, (
        title: 'Song - Artist',
        artist: 'Album',
        album: 'hello',
      ));
    });

    test('empty fields do not leave dangling separators', () {
      final metadata = buildBluetoothLyricsMetadata(
        layout: BluetoothLyricsLayout.titleLyric,
        lyricLine: 'hello',
        songTitle: 'Song',
        artist: '',
        album: '',
      );
      expect(metadata.title, 'hello');
      expect(metadata.artist, 'Song');
      expect(metadata.album, '');
    });
  });

  group('lyricLineIndexAt', () {
    final testLines = lines([0, 2000, 5000]);

    test('returns -1 before the first line and for empty lyrics', () {
      expect(
        lyricLineIndexAt(
          testLines,
          const Duration(milliseconds: -1),
        ),
        -1,
      );
      expect(lyricLineIndexAt([], Duration.zero), -1);
    });

    test('switches exactly on the line start', () {
      expect(lyricLineIndexAt(testLines, Duration.zero), 0);
      expect(lyricLineIndexAt(testLines, const Duration(milliseconds: 1999)), 0);
      expect(lyricLineIndexAt(testLines, const Duration(milliseconds: 2000)), 1);
    });

    test('keeps the last line active afterwards', () {
      expect(lyricLineIndexAt(testLines, const Duration(seconds: 60)), 2);
    });
  });

  group('settings', () {
    test('defaults are off with sensible values', () {
      expect(bluetoothLyricsEnabledNotifier.value, isFalse);
      expect(bluetoothLyricsLayoutNotifier.value, BluetoothLyricsLayout.titleLyric);
      expect(bluetoothLyricsOffsetMsNotifier.value, 0);
      expect(bluetoothLyricsMaxCharsNotifier.value, 30);
    });

    test('clamps offset and max characters', () {
      expect(clampBluetoothLyricsOffsetMs(-9999), bluetoothLyricsMinOffsetMs);
      expect(clampBluetoothLyricsOffsetMs(9999), bluetoothLyricsMaxOffsetMs);
      expect(clampBluetoothLyricsMaxChars(1), bluetoothLyricsMinMaxChars);
      expect(clampBluetoothLyricsMaxChars(999), bluetoothLyricsMaxMaxChars);
    });

    test('formats the offset for display', () {
      expect(formatBluetoothOffset(0), '0 ms');
      expect(formatBluetoothOffset(300), '+300 ms');
      expect(formatBluetoothOffset(-300), '-300 ms');
    });
  });
}
