import 'dart:async';

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:sylvakru/base/my_audio_metadata.dart';
import 'package:sylvakru/base/services/logger.dart';
import 'package:sylvakru/base/services/navidrome_client.dart';
import 'package:sylvakru/base/utils/server_url.dart';

/// Client for a self-hosted Cassette server: the standard Subsonic endpoints
/// (library, stream, cover, lyrics, playlists) plus Cassette's own catalog
/// endpoints used by the Discover page and online search.
class CassetteClient extends NavidromeClient {
  CassetteClient({
    required super.baseUrl,
    required super.username,
    required super.password,
  });

  /// Normalizes a base URL typed without a scheme, e.g.
  /// `192.168.6.200:3030` becomes `http://192.168.6.200:3030`.
  static String normalize(String input) => normalizeServerUrl(input);

  /// Builds an `/api/*` URL from a user-entered base URL without throwing a
  /// raw FormatException for invalid input.
  static Uri buildApiUri(String baseUrl, String path) =>
      buildServerApiUri(baseUrl, path);

  /// Subsonic auth is inherited; adding the key here covers servers that
  /// authenticate every endpoint with the member key instead of a token.
  @override
  @protected
  Map<String, String> buildParams() {
    return {...super.buildParams(), 'apiKey': password};
  }

  /// The single place where catalog (`/api/*`) requests get their credentials,
  /// so a server-side auth change only has to be made here.
  @protected
  Map<String, dynamic> apiParams([Map<String, dynamic>? extra]) {
    return {'apiKey': password, ...?extra};
  }

  @protected
  Uri apiUri(String path) => buildApiUri(baseUrl, path);

  dynamic _unwrapApi(dynamic body) {
    if (body is Map && body.containsKey('data')) {
      return body['data'];
    }
    return body;
  }

  Future<dynamic> _apiGet(String path, {Map<String, dynamic>? query}) async {
    try {
      final res = await dio.get(
        apiUri(path).toString(),
        queryParameters: apiParams(query),
      );
      return _unwrapApi(res.data);
    } on DioException catch (e) {
      logger.output(
        '\n[$runtimeType]\n[request]$path\n[query]$query\n[error]Dio: ${e.message} (${e.response?.statusCode})\n[data]${e.response?.data}',
      );
      return null;
    } catch (e) {
      logger.output(
        '\n[$runtimeType]\n[request]$path\n[query]$query\n[error]$e',
      );
      return null;
    }
  }

  Future<dynamic> _apiPost(
    String path, {
    Map<String, dynamic>? data,
    Map<String, dynamic>? query,
  }) async {
    try {
      final res = await dio.post(
        apiUri(path).toString(),
        data: data,
        queryParameters: apiParams(query),
      );
      return _unwrapApi(res.data);
    } on DioException catch (e) {
      logger.output(
        '\n[$runtimeType]\n[request]$path\n[data]$data\n[error]Dio: ${e.message} (${e.response?.statusCode})\n[response]${e.response?.data}',
      );
      return null;
    } catch (e) {
      logger.output(
        '\n[$runtimeType]\n[request]$path\n[data]$data\n[error]$e',
      );
      return null;
    }
  }

  Future<CassetteSearchResult?> searchOnline(
    String keyword, {
    String platforms = '',
    int page = 1,
  }) async {
    final data = await _apiGet(
      'api/online/search',
      query: {'keyword': keyword, 'platforms': platforms, 'page': page},
    );

    if (data is List) {
      return CassetteSearchResult(
        items: CassetteTrack.listFrom(data),
        hasMore: false,
      );
    }
    if (data is! Map) {
      return null;
    }
    return CassetteSearchResult(
      items: CassetteTrack.listFrom(data['items']),
      hasMore: data['hasMore'] == true,
    );
  }

  Future<String?> startDownload(CassetteTrack track) async {
    final data = await _apiPost(
      'api/online/download',
      data: {'platform': track.platform, 'platformId': track.platformId},
    );

    if (data is String && data.isNotEmpty) {
      return data;
    }
    if (data is Map) {
      final jobId = data['jobId']?.toString();
      if (jobId != null && jobId.isNotEmpty) {
        return jobId;
      }
    }
    return null;
  }

  Future<List<CassetteDownloadJob>?> getDownloads() async {
    final data = await _apiGet('api/online/downloads');
    final raw = data is Map
        ? data['items'] ?? data['downloads'] ?? data['list']
        : data;

    if (raw is! List) {
      return null;
    }
    return raw
        .whereType<Map>()
        .map(
          (e) => CassetteDownloadJob.fromMap(Map<String, dynamic>.from(e)),
        )
        .toList();
  }

  Future<CassetteDaily?> getDaily() async {
    final data = await _apiGet('api/discover/daily');
    if (data is! Map) {
      return null;
    }
    return CassetteDaily(
      date: data['date']?.toString(),
      items: CassetteTrack.listFrom(data['items']),
    );
  }

  Future<List<CassetteChart>?> getCharts() async {
    final data = await _apiGet('api/discover/charts');
    final raw = data is Map ? data['items'] ?? data['charts'] : data;

    if (raw is! List) {
      return null;
    }
    return raw
        .whereType<Map>()
        .map((e) => CassetteChart.fromMap(Map<String, dynamic>.from(e)))
        .toList();
  }

  Future<CassetteChartDetail?> getChart(String id) async {
    final data = await _apiGet(
      'api/discover/charts/${Uri.encodeComponent(id)}',
    );
    if (data is! Map) {
      return null;
    }
    return CassetteChartDetail(
      id: data['id']?.toString() ?? id,
      name: data['name']?.toString() ?? '',
      items: CassetteTrack.listFrom(data['items']),
    );
  }

  /// Builds the authenticated `/api/online/cover` proxy URL for a catalog
  /// track. Android only allows cleartext for this cassette server, so catalog
  /// images must go through the proxy instead of the platform's direct URL.
  String? coverProxyUrl(String platform, String platformId) {
    final normalizedPlatform = platform.trim();
    final normalizedPlatformId = platformId.trim();
    if (normalizedPlatform.isEmpty || normalizedPlatformId.isEmpty) {
      return null;
    }

    try {
      return apiUri('api/online/cover').replace(
        queryParameters: apiParams({
          'platform': normalizedPlatform,
          'id': normalizedPlatformId,
        }),
      ).toString();
    } on ServerUrlException {
      return null;
    }
  }

  /// Looks up an already-downloaded track in the Subsonic library so a
  /// Discover/chart row can play it. Returns null when it has not been
  /// downloaded yet.
  Future<MyAudioMetadata?> findLibrarySong(String title, String artist) async {
    final query = [title, artist.trim()]
        .where((e) => e.isNotEmpty)
        .join(' ');
    if (query.isEmpty) {
      return null;
    }

    final response = await safeRequest(
      '/rest/search3.view',
      query: {
        'query': query,
        'songCount': 20,
        'albumCount': 0,
        'artistCount': 0,
      },
    );
    if (response == null) {
      return null;
    }

    final searchResult = response['searchResult3'];
    final songs = searchResult is Map
        ? normalizeList(searchResult['song']) ?? []
        : <Map<String, dynamic>>[];
    if (songs.isEmpty) {
      return null;
    }

    final lowerTitle = title.trim().toLowerCase();
    final lowerArtist = artist.trim().toLowerCase();
    Map<String, dynamic>? best;
    for (final song in songs) {
      final songTitle = (song['title'] ?? '').toString().toLowerCase();
      final songArtist = (song['artist'] ?? '').toString().toLowerCase();
      if (songTitle == lowerTitle &&
          (lowerArtist.isEmpty || songArtist.contains(lowerArtist))) {
        best = song;
        break;
      }
      best ??= song;
    }

    if (best == null) {
      return null;
    }
    return MyAudioMetadata.fromMap(best, .navidrome);
  }
}

class CassetteTrack {
  final String platform;
  final String platformId;
  final String? subsonicId;
  final String title;
  final String? artist;
  final String? album;
  final String? coverUrl;
  final int? durationSec;
  final List<String> qualitys;

  const CassetteTrack({
    this.platform = '',
    this.platformId = '',
    this.subsonicId,
    this.title = '',
    this.artist,
    this.album,
    this.coverUrl,
    this.durationSec,
    this.qualitys = const [],
  });

  /// Stable identity across search results, daily list and chart rows.
  String get key => platformId.isNotEmpty
      ? '$platform:$platformId'
      : '$platform:$title:${artist ?? ''}';

  factory CassetteTrack.fromMap(Map<String, dynamic> map) {
    return CassetteTrack(
      platform: map['platform']?.toString() ?? '',
      platformId: map['platformId']?.toString() ?? '',
      subsonicId: _stringOrNull(map['subsonicId']),
      title: map['title']?.toString() ?? '',
      artist: _stringOrNull(map['artist']),
      album: _stringOrNull(map['album']),
      // Cassette's online/discover APIs call this field `cover`; keep the
      // legacy `coverUrl` spelling as a fallback for older servers.
      coverUrl:
          _stringOrNull(map['cover']) ?? _stringOrNull(map['coverUrl']),
      durationSec: _intOrNull(map['durationSec']),
      qualitys: _stringList(map['qualitys']),
    );
  }

  static List<CassetteTrack> listFrom(dynamic raw) {
    if (raw is! List) {
      return const [];
    }
    return raw
        .whereType<Map>()
        .map((e) => CassetteTrack.fromMap(Map<String, dynamic>.from(e)))
        .where((track) => track.title.isNotEmpty || track.platformId.isNotEmpty)
        .toList();
  }
}

class CassetteChart {
  final String id;
  final String name;
  final String? description;
  final int? count;

  const CassetteChart({
    this.id = '',
    this.name = '',
    this.description,
    this.count,
  });

  factory CassetteChart.fromMap(Map<String, dynamic> map) {
    return CassetteChart(
      id: map['id']?.toString() ?? '',
      name: map['name']?.toString() ?? '',
      description: _stringOrNull(map['description']),
      count: _intOrNull(map['count']),
    );
  }
}

class CassetteChartDetail {
  final String id;
  final String name;
  final List<CassetteTrack> items;

  const CassetteChartDetail({
    this.id = '',
    this.name = '',
    this.items = const [],
  });
}

class CassetteDaily {
  final String? date;
  final List<CassetteTrack> items;

  const CassetteDaily({this.date, this.items = const []});
}

class CassetteSearchResult {
  final List<CassetteTrack> items;
  final bool hasMore;

  const CassetteSearchResult({this.items = const [], this.hasMore = false});
}

class CassetteDownloadJob {
  final String jobId;
  final String status;
  final double progress;
  final String? title;

  const CassetteDownloadJob({
    this.jobId = '',
    this.status = '',
    this.progress = 0,
    this.title,
  });

  factory CassetteDownloadJob.fromMap(Map<String, dynamic> map) {
    return CassetteDownloadJob(
      jobId: map['jobId']?.toString() ?? '',
      status: map['status']?.toString() ?? '',
      progress: _doubleOrNull(map['progress']) ?? 0,
      title: _stringOrNull(map['title']),
    );
  }

  bool get isCompleted => const {
    'completed',
    'complete',
    'success',
    'succeeded',
    'done',
    'finished',
  }.contains(status.toLowerCase());

  bool get isFailed => const {
    'failed',
    'error',
    'cancelled',
    'canceled',
  }.contains(status.toLowerCase());

  bool get isActive => !isCompleted && !isFailed;

  /// Servers report either 0..1 or 0..100; both end up as a 0..1 fraction.
  double get fraction {
    if (progress.isNaN) {
      return 0;
    }
    final value = progress > 1 ? progress / 100 : progress;
    return value.clamp(0.0, 1.0).toDouble();
  }

  CassetteDownloadJob copyWith({String? status, double? progress}) {
    return CassetteDownloadJob(
      jobId: jobId,
      status: status ?? this.status,
      progress: progress ?? this.progress,
      title: title,
    );
  }
}

String? _stringOrNull(dynamic value) {
  final result = value?.toString().trim();
  return result == null || result.isEmpty ? null : result;
}

int? _intOrNull(dynamic value) {
  if (value is num) {
    return value.toInt();
  }
  return double.tryParse(value?.toString() ?? '')?.toInt();
}

double? _doubleOrNull(dynamic value) {
  if (value is num) {
    return value.toDouble();
  }
  final raw = value?.toString().replaceAll('%', '').trim();
  return double.tryParse(raw ?? '');
}

List<String> _stringList(dynamic raw) {
  if (raw is List) {
    return raw
        .map((e) {
          if (e is Map) {
            final named = e['name'] ?? e['quality'] ?? e['label'] ?? e['text'];
            return named?.toString() ?? '';
          }
          return e?.toString() ?? '';
        })
        .where((e) => e.isNotEmpty)
        .toList();
  }
  if (raw is String && raw.trim().isNotEmpty) {
    return [raw.trim()];
  }
  return const [];
}
