import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:sylvakru/base/asset_images.dart';
import 'package:sylvakru/base/services/cassette_client.dart';
import 'package:sylvakru/base/services/cassette_downloads.dart';
import 'package:sylvakru/base/services/cassette_preview.dart';
import 'package:sylvakru/base/services/stream_client.dart';
import 'package:sylvakru/base/utils/common_utils.dart';
import 'package:sylvakru/l10n/generated/app_localizations.dart';

String? cassetteCoverProxyUrl(CassetteTrack track) {
  final client = streamClient;
  if (client is! CassetteClient) return null;
  return client.coverProxyUrl(track.platform, track.platformId);
}

/// Cover for a catalog track. URLs should be Cassette's authenticated image
/// proxy; direct platform CDN URLs may be blocked by Android's network policy.
class CassetteCover extends StatelessWidget {
  final String? url;
  final double size;
  final double? width;
  final double? height;
  final double borderRadius;
  final BoxFit fit;

  const CassetteCover({
    super.key,
    this.url,
    this.size = 50,
    this.width,
    this.height,
    this.borderRadius = 6,
    this.fit = BoxFit.cover,
  });

  @override
  Widget build(BuildContext context) {
    final coverWidth = width ?? size;
    final coverHeight = height ?? size;
    final fallback = Container(
      width: coverWidth,
      height: coverHeight,
      color: Colors.grey.withAlpha(38),
      child: Center(
        child: ImageIcon(
          musicNoteImage,
          size: math.min(coverWidth, coverHeight) * 0.52,
          color: Colors.grey,
        ),
      ),
    );

    final raw = url?.trim();
    final uri = raw == null ? null : Uri.tryParse(raw);
    final isValidCoverUrl =
        uri != null &&
        uri.hasAuthority &&
        (uri.scheme == 'http' || uri.scheme == 'https');

    return ClipRRect(
      borderRadius: BorderRadius.circular(borderRadius),
      child: !isValidCoverUrl
          ? fallback
          : Image.network(
              raw!,
              width: coverWidth,
              height: coverHeight,
              fit: fit,
              filterQuality: FilterQuality.low,
              gaplessPlayback: true,
              loadingBuilder: (context, child, progress) {
                return progress == null ? child : fallback;
              },
              errorBuilder: (context, error, stackTrace) => fallback,
            ),
    );
  }
}

/// Download-to-server button that reflects the shared job state.
class CassetteDownloadButton extends StatelessWidget {
  final CassetteTrack track;
  final Color? color;

  const CassetteDownloadButton({
    super.key,
    required this.track,
    this.color,
  });

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);

    return ListenableBuilder(
      listenable: cassetteDownloads,
      builder: (context, child) {
        final job = cassetteDownloads.jobOf(track);

        if (job == null || job.isFailed) {
          return IconButton(
            tooltip: l10n.downloadToServer,
            onPressed: () => cassetteDownloads.start(track),
            icon: Icon(
              job == null ? Icons.download_rounded : Icons.refresh_rounded,
              size: 22,
              color: color,
            ),
          );
        }

        if (job.isCompleted) {
          return Tooltip(
            message: l10n.addedToLibrary,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12),
              child: Icon(
                Icons.check_circle_rounded,
                size: 22,
                color: color ?? Colors.green,
              ),
            ),
          );
        }

        final percent = (job.fraction * 100).round();
        return Tooltip(
          message: l10n.downloading,
          child: SizedBox(
            width: 62,
            child: Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                SizedBox(
                  width: 16,
                  height: 16,
                  child: CircularProgressIndicator(
                    value: job.fraction <= 0 ? null : job.fraction,
                    strokeWidth: 2,
                    color: color,
                  ),
                ),
                const SizedBox(width: 4),
                Text(
                  '$percent%',
                  style: TextStyle(fontSize: 11, color: color),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}

class CassetteTrackTile extends StatelessWidget {
  final CassetteTrack track;
  final VoidCallback onTap;
  final VoidCallback? onPlay;
  final bool previewable;

  const CassetteTrackTile({
    super.key,
    required this.track,
    required this.onTap,
    this.onPlay,
    this.previewable = false,
  });

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final subtitle = [
      track.artist,
      track.album,
    ].whereType<String>().where((e) => e.isNotEmpty).join(' - ');

    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(10),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 6),
        child: Row(
          children: [
            CassetteCover(
              url: cassetteCoverProxyUrl(track),
              size: 52,
              borderRadius: 6,
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    track.title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontSize: 15),
                  ),
                  if (subtitle.isNotEmpty) ...[
                    const SizedBox(height: 2),
                    Text(
                      subtitle,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontSize: 12),
                    ),
                  ],
                ],
              ),
            ),
            if (track.durationSec != null) ...[
              const SizedBox(width: 8),
              Text(
                formatDuration(Duration(seconds: track.durationSec!)),
                style: const TextStyle(fontSize: 12),
              ),
            ],
            if (previewable)
              CassettePreviewButton(track: track)
            else if (onPlay != null)
              IconButton(
                tooltip: l10n.play,
                onPressed: onPlay,
                icon: const Icon(Icons.play_arrow_rounded, size: 24),
              ),
            CassetteDownloadButton(track: track),
          ],
        ),
      ),
    );
  }
}

class CassettePreviewButton extends StatelessWidget {
  final CassetteTrack track;
  final Color? color;
  final double iconSize;

  const CassettePreviewButton({
    super.key,
    required this.track,
    this.color,
    this.iconSize = 26,
  });

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return ListenableBuilder(
      listenable: cassettePreview,
      builder: (context, child) {
        final active = cassettePreview.isActive(track);
        return IconButton(
          tooltip: active ? l10n.stop : l10n.play,
          onPressed: () => cassettePreview.toggle(track),
          icon: Icon(
            active
                ? Icons.stop_circle_rounded
                : Icons.play_circle_fill_rounded,
            size: iconSize,
            color: color,
          ),
        );
      },
    );
  }
}

/// Non-interactive play/stop badge for cover overlays.
class CassettePreviewStatus extends StatelessWidget {
  final CassetteTrack track;
  final Color? color;
  final double size;

  const CassettePreviewStatus({
    super.key,
    required this.track,
    this.color = Colors.white,
    this.size = 16,
  });

  @override
  Widget build(BuildContext context) {
    return IgnorePointer(
      child: ListenableBuilder(
        listenable: cassettePreview,
        builder: (context, child) {
          final active = cassettePreview.isActive(track);
          return Container(
            padding: const EdgeInsets.all(4),
            decoration: const BoxDecoration(
              color: Colors.black45,
              shape: BoxShape.circle,
            ),
            child: Icon(
              active ? Icons.stop_rounded : Icons.play_arrow_rounded,
              size: size,
              color: color,
            ),
          );
        },
      ),
    );
  }
}

/// Compact cover + title + artist card used by the daily recommendation row.
class CassetteTrackCard extends StatelessWidget {
  final CassetteTrack track;
  final VoidCallback onPlay;
  final double width;
  final double coverSize;

  const CassetteTrackCard({
    super.key,
    required this.track,
    required this.onPlay,
    this.width = 128,
    this.coverSize = 128,
  });

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: width,
      child: InkWell(
        onTap: onPlay,
        borderRadius: BorderRadius.circular(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Stack(
              children: [
                CassetteCover(
                  url: cassetteCoverProxyUrl(track),
                  size: coverSize,
                  borderRadius: 12,
                ),
                Positioned(
                  right: 4,
                  bottom: 4,
                  child: CassettePreviewStatus(track: track),
                ),
              ],
            ),
            const SizedBox(height: 5),
            Text(
              track.title,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontSize: 14),
            ),
            Text(
              track.artist ?? '',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontSize: 12),
            ),
            CassetteDownloadButton(track: track),
          ],
        ),
      ),
    );
  }
}

/// Large first daily card with the cover as the background.
class CassetteDailyBanner extends StatelessWidget {
  final CassetteTrack track;
  final VoidCallback onPlay;

  const CassetteDailyBanner({
    super.key,
    required this.track,
    required this.onPlay,
  });

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        const height = 190.0;
        return SizedBox(
          height: height,
          child: Material(
            color: Colors.transparent,
            child: InkWell(
              onTap: onPlay,
              borderRadius: BorderRadius.circular(16),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(16),
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    CassetteCover(
                      url: cassetteCoverProxyUrl(track),
                      width: constraints.maxWidth,
                      height: height,
                      borderRadius: 0,
                    ),
                    const DecoratedBox(
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          begin: Alignment.topCenter,
                          end: Alignment.bottomCenter,
                          colors: [Colors.transparent, Colors.black87],
                          stops: [0.35, 1],
                        ),
                      ),
                    ),
                    Positioned(
                      left: 16,
                      right: 10,
                      bottom: 10,
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.end,
                        children: [
                          Expanded(
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  track.title,
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    fontSize: 22,
                                    fontWeight: FontWeight.bold,
                                    color: Colors.white,
                                    shadows: [
                                      Shadow(
                                        blurRadius: 8,
                                        color: Colors.black54,
                                      ),
                                    ],
                                  ),
                                ),
                                if (track.artist?.isNotEmpty == true) ...[
                                  const SizedBox(height: 2),
                                  Text(
                                    track.artist!,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(
                                      fontSize: 13,
                                      color: Colors.white70,
                                    ),
                                  ),
                                ],
                              ],
                            ),
                          ),
                          const SizedBox(width: 4),
                          CassettePreviewStatus(
                            track: track,
                            size: 18,
                          ),
                          CassetteDownloadButton(
                            track: track,
                            color: Colors.white,
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}

/// A horizontally scrollable strip of the first few chart covers, loaded via
/// Cassette's image proxy.
class CassetteChartCoverStrip extends StatelessWidget {
  final List<CassetteTrack> tracks;
  final double size;
  final int visibleCount;
  final int maxCount;

  const CassetteChartCoverStrip({
    super.key,
    this.tracks = const [],
    this.size = 40,
    this.visibleCount = 3,
    this.maxCount = 5,
  });

  @override
  Widget build(BuildContext context) {
    final display = tracks.isEmpty
        ? List<CassetteTrack?>.filled(visibleCount, null)
        : tracks.take(maxCount).cast<CassetteTrack?>().toList();

    return SizedBox(
      width: visibleCount * size + (visibleCount - 1) * 4,
      height: size,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        physics: const BouncingScrollPhysics(),
        padding: EdgeInsets.zero,
        itemCount: display.length,
        separatorBuilder: (context, index) => const SizedBox(width: 4),
        itemBuilder: (context, index) {
          final track = display[index];
          return CassetteCover(
            url: track == null ? null : cassetteCoverProxyUrl(track),
            size: size,
            borderRadius: 6,
          );
        },
      ),
    );
  }
}

class CassetteSkeletonBox extends StatelessWidget {
  final double? width;
  final double? height;
  final double borderRadius;

  const CassetteSkeletonBox({
    super.key,
    this.width,
    this.height,
    this.borderRadius = 8,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      width: width,
      height: height,
      decoration: BoxDecoration(
        color: Colors.grey.withAlpha(28),
        borderRadius: BorderRadius.circular(borderRadius),
      ),
    );
  }
}

/// Placeholder rows used while a catalog list is loading.
class CassetteTrackListSkeleton extends StatelessWidget {
  final int count;

  const CassetteTrackListSkeleton({super.key, this.count = 6});

  @override
  Widget build(BuildContext context) {
    return ListView.builder(
      physics: const NeverScrollableScrollPhysics(),
      padding: const EdgeInsets.only(bottom: 90),
      itemCount: count,
      itemBuilder: (context, index) {
        return Padding(
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 8),
          child: Row(
            children: [
              const CassetteSkeletonBox(width: 52, height: 52, borderRadius: 6),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    CassetteSkeletonBox(
                      width: index.isEven ? 170 : 140,
                      height: 14,
                    ),
                    const SizedBox(height: 8),
                    CassetteSkeletonBox(
                      width: index.isEven ? 110 : 90,
                      height: 11,
                    ),
                  ],
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

class CassetteHint extends StatelessWidget {
  final String message;
  final VoidCallback? onRetry;

  const CassetteHint({super.key, required this.message, this.onRetry});

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(30),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              message,
              textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 15),
            ),
            if (onRetry != null) ...[
              const SizedBox(height: 10),
              TextButton(
                onPressed: onRetry,
                child: Text(AppLocalizations.of(context).reload),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
