import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:sylvakru/base/services/cassette_client.dart';
import 'package:sylvakru/base/services/interaction.dart';
import 'package:sylvakru/base/services/stream_client.dart';
import 'package:sylvakru/base/utils/common_utils.dart';

/// Tracks server-side download jobs started from Discover or online search,
/// so both pages share one poller and one progress map.
final cassetteDownloads = CassetteDownloads();

class CassetteDownloads extends ChangeNotifier {
  // track key -> latest job
  final Map<String, CassetteDownloadJob> _jobs = {};
  // jobId -> track key
  final Map<String, String> _jobIdToTrackKey = {};
  // track keys with a start request in flight
  final Set<String> _starting = {};

  Timer? _timer;
  bool _polling = false;
  int _missedPolls = 0;

  CassetteDownloadJob? jobOf(CassetteTrack track) => _jobs[track.key];

  bool get hasActiveJobs => _jobs.values.any((job) => job.isActive);

  Future<void> start(CassetteTrack track) async {
    final existing = _jobs[track.key];
    if (existing != null && (existing.isActive || existing.isCompleted)) {
      return;
    }
    // A double tap must not enqueue the same server-side download twice.
    if (!_starting.add(track.key)) {
      return;
    }

    try {
      final client = streamClient;
      if (client is! CassetteClient) {
        showCenterMessage(getAppLocalizations().cassetteRequired);
        return;
      }

      final jobId = await client.startDownload(track);
      if (jobId == null) {
        showCenterMessage(getAppLocalizations().downloadFailed);
        return;
      }

      _jobs[track.key] = CassetteDownloadJob(
        jobId: jobId,
        status: 'queued',
        progress: 0,
        title: track.title,
      );
      _jobIdToTrackKey[jobId] = track.key;
      _missedPolls = 0;
      notifyListeners();
      _startPolling();
    } finally {
      _starting.remove(track.key);
    }
  }

  void _startPolling() {
    _timer ??= Timer.periodic(const Duration(seconds: 2), (_) => _poll());
  }

  void _stopPolling() {
    _timer?.cancel();
    _timer = null;
  }

  Future<void> _poll() async {
    if (_polling) {
      return;
    }

    final client = streamClient;
    if (client is! CassetteClient) {
      _stopPolling();
      return;
    }

    _polling = true;
    final jobs = await client.getDownloads();
    _polling = false;

    final l10n = getAppLocalizations();
    var changed = false;
    var matched = false;

    if (jobs != null) {
      for (final job in jobs) {
        final key = _jobIdToTrackKey[job.jobId];
        if (key == null) {
          continue;
        }
        matched = true;
        final previous = _jobs[key];
        if (previous == null) {
          _jobs[key] = job;
          changed = true;
          continue;
        }

        final wasActive = previous.isActive;
        _jobs[key] = wasActive && job.isCompleted
            ? job.copyWith(progress: 1)
            : job;
        changed = true;

        if (wasActive && job.isCompleted) {
          showCenterMessage(l10n.addedToLibrary);
        } else if (wasActive && job.isFailed) {
          showCenterMessage(l10n.downloadFailed);
        }
      }
    }

    if (matched) {
      _missedPolls = 0;
    } else {
      _missedPolls++;
    }

    if (changed) {
      notifyListeners();
    }

    // Stop when everything finished, or when the server keeps returning
    // nothing for our jobs (catalog API not deployed yet): don't poll forever.
    if (!hasActiveJobs) {
      _stopPolling();
    } else if (_missedPolls > 30) {
      _abortPending();
      _stopPolling();
    }
  }

  /// The server stopped reporting our jobs; leave the rows retryable instead
  /// of spinning a progress indicator that can never finish.
  void _abortPending() {
    var changed = false;
    for (final entry in _jobs.entries.toList()) {
      final job = entry.value;
      if (job.isActive) {
        _jobs[entry.key] = job.copyWith(status: 'failed');
        changed = true;
      }
    }
    if (changed) {
      notifyListeners();
    }
  }
}
