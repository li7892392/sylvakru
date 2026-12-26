import 'package:material_ui/material_ui.dart';
import 'package:sylvakru/base/asset_images.dart';
import 'package:sylvakru/base/services/cassette_client.dart';
import 'package:sylvakru/base/services/cassette_downloads.dart';
import 'package:sylvakru/base/utils/common_utils.dart';
import 'package:sylvakru/l10n/generated/app_localizations.dart';

/// Cover for a catalog track. Unlike library covers these come straight from
/// the upstream platform URL, so there is no local cache involved.
class CassetteCover extends StatelessWidget {
  final String? url;
  final double size;
  final double borderRadius;

  const CassetteCover({
    super.key,
    this.url,
    this.size = 50,
    this.borderRadius = 6,
  });

  @override
  Widget build(BuildContext context) {
    final Widget fallback = SizedBox(
      width: size,
      height: size,
      child: ImageIcon(musicNoteImage, size: size * 0.6),
    );

    return ClipRRect(
      borderRadius: BorderRadius.circular(borderRadius),
      child: url == null || url!.isEmpty
          ? fallback
          : Image.network(
              url!,
              width: size,
              height: size,
              fit: BoxFit.cover,
              errorBuilder: (context, error, stackTrace) => fallback,
            ),
    );
  }
}

/// Download-to-server button that reflects the shared job state.
class CassetteDownloadButton extends StatelessWidget {
  final CassetteTrack track;

  const CassetteDownloadButton({super.key, required this.track});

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
            ),
          );
        }

        if (job.isCompleted) {
          return Tooltip(
            message: l10n.addedToLibrary,
            child: const Padding(
              padding: EdgeInsets.symmetric(horizontal: 12),
              child: Icon(
                Icons.check_circle_rounded,
                size: 22,
                color: Colors.green,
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
                  ),
                ),
                const SizedBox(width: 4),
                Text('$percent%', style: const TextStyle(fontSize: 11)),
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

  const CassetteTrackTile({
    super.key,
    required this.track,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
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
            CassetteCover(url: track.coverUrl, size: 46, borderRadius: 6),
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
            CassetteDownloadButton(track: track),
          ],
        ),
      ),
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
