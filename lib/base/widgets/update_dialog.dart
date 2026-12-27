import 'dart:async';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sylvakru/base/app.dart';
import 'package:sylvakru/base/data/setting.dart';
import 'package:sylvakru/base/services/apk_installer.dart';
import 'package:sylvakru/base/services/app_update_service.dart';
import 'package:sylvakru/base/services/interaction.dart';
import 'package:sylvakru/base/utils/media_query.dart';
import 'package:sylvakru/l10n/generated/app_localizations.dart';
import 'package:url_launcher/url_launcher.dart';

const Duration _autoCheckDelay = Duration(seconds: 5);
const Duration _autoCheckInterval = Duration(hours: 24);

/// Opens the update dialog and checks immediately. With [silent] set (used for
/// automatic startup checks), nothing is shown unless a newer release exists.
Future<void> checkForUpdates({BuildContext? context, bool silent = false}) async {
  if (!silent) {
    final dialogContext = context ?? globalNavigatorKey.currentContext;
    if (dialogContext == null || !dialogContext.mounted) return;
    await showAnimationDialog<void>(
      context: dialogContext,
      child: const UpdateDialog(),
    );
    return;
  }

  final result = await AppUpdateService.instance.check();
  lastUpdateCheckMsNotifier.value = DateTime.now().millisecondsSinceEpoch;
  setting.save();
  if (!result.updateAvailable || result.release == null) return;

  final dialogContext = globalNavigatorKey.currentContext;
  if (dialogContext == null || !dialogContext.mounted) return;
  await showAnimationDialog<void>(
    context: dialogContext,
    child: UpdateDialog(initialResult: result),
  );
}

/// Checks once shortly after startup, throttled to once per day so cold starts
/// do not hit GitHub every time. Android-only because in-app APK install is.
void scheduleAutoUpdateCheck() {
  if (!Platform.isAndroid || !autoCheckUpdatesNotifier.value) return;

  Timer(_autoCheckDelay, () async {
    if (!autoCheckUpdatesNotifier.value) return;

    final now = DateTime.now().millisecondsSinceEpoch;
    final lastCheck = lastUpdateCheckMsNotifier.value;
    if (lastCheck > 0 &&
        now - lastCheck < _autoCheckInterval.inMilliseconds) {
      return;
    }

    final result = await AppUpdateService.instance.check();
    lastUpdateCheckMsNotifier.value = now;
    setting.save();

    if (!result.updateAvailable || result.release == null) return;
    final context = globalNavigatorKey.currentContext;
    if (context == null || !context.mounted) return;
    await showAnimationDialog<void>(
      context: context,
      child: UpdateDialog(initialResult: result),
    );
  });
}

class UpdateDialog extends StatefulWidget {
  const UpdateDialog({super.key, this.initialResult});

  final AppUpdateResult? initialResult;

  @override
  State<UpdateDialog> createState() => _UpdateDialogState();
}

class _UpdateDialogState extends State<UpdateDialog> {
  final ApkDownloadService _downloader = ApkDownloadService();

  AppUpdateResult? _result;
  bool _checking = false;
  bool _downloading = false;
  bool _installPermissionNeeded = false;
  double? _progress;
  int _received = 0;
  int _total = 0;
  File? _downloadedFile;
  String? _errorMessage;

  @override
  void initState() {
    super.initState();
    _result = widget.initialResult;
    if (_result == null) {
      _check();
    }
  }

  @override
  void dispose() {
    _downloader.cancel();
    super.dispose();
  }

  Future<void> _check() async {
    setState(() {
      _checking = true;
      _errorMessage = null;
      _downloadedFile = null;
      _installPermissionNeeded = false;
    });

    final result = await AppUpdateService.instance.check();
    lastUpdateCheckMsNotifier.value = DateTime.now().millisecondsSinceEpoch;
    setting.save();

    if (!mounted) return;
    setState(() {
      _checking = false;
      _result = result;
    });
  }

  Future<void> _startDownload() async {
    final release = _result?.release;
    if (release == null) return;

    final l10n = AppLocalizations.of(context);
    setState(() {
      _downloading = true;
      _progress = null;
      _received = 0;
      _total = 0;
      _errorMessage = null;
      _downloadedFile = null;
      _installPermissionNeeded = false;
    });

    try {
      final file = await _downloader.download(
        release,
        baseDirectory: tmpDir,
        onProgress: (received, total) {
          if (!mounted) return;
          setState(() {
            _received = received;
            _total = total;
            _progress = total > 0 ? received / total : null;
          });
        },
      );
      if (!mounted) return;
      setState(() {
        _downloading = false;
        _downloadedFile = file;
        _progress = 1;
      });
      await _installDownloaded();
    } on UpdateDownloadCancelled {
      if (!mounted) return;
      setState(() {
        _downloading = false;
        _progress = null;
        _errorMessage = l10n.downloadCancelled;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _downloading = false;
        _progress = null;
        _errorMessage = l10n.updateDownloadFailed(_shortError(e));
      });
    }
  }

  Future<void> _installDownloaded() async {
    final file = _downloadedFile;
    if (file == null) return;

    final l10n = AppLocalizations.of(context);
    if (!Platform.isAndroid) {
      await _openReleasePage();
      if (mounted) Navigator.pop(context);
      return;
    }

    try {
      final canInstall = await ApkInstaller.canRequestPackageInstalls();
      if (!mounted) return;
      if (!canInstall) {
        final opened = await _openInstallSettings();
        if (!mounted) return;
        setState(() {
          _installPermissionNeeded = true;
          if (opened) {
            _errorMessage = l10n.installPermissionHint;
          }
        });
        return;
      }

      await ApkInstaller.installApk(file.path);
      if (!mounted) return;
      showCenterMessage(l10n.installerOpening);
      Navigator.pop(context);
    } on PlatformException catch (e) {
      if (!mounted) return;
      if (e.code == 'install_permission') {
        final opened = await _openInstallSettings();
        if (!mounted) return;
        setState(() {
          _installPermissionNeeded = true;
          if (opened) {
            _errorMessage = l10n.installPermissionHint;
          }
        });
      } else {
        setState(() {
          _errorMessage = l10n.installFailed(_shortError(e));
        });
      }
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _errorMessage = l10n.installFailed(_shortError(e));
      });
    }
  }

  Future<bool> _openInstallSettings() async {
    try {
      await ApkInstaller.openUnknownSourcesSettings();
      return true;
    } catch (e) {
      if (!mounted) return false;
      setState(() {
        _errorMessage = AppLocalizations.of(
          context,
        ).installFailed(_shortError(e));
      });
      return false;
    }
  }

  Future<void> _openReleasePage() async {
    final release = _result?.release;
    final url = release == null
        ? 'https://github.com/$appUpdateRepository/releases/latest'
        : 'https://github.com/$appUpdateRepository/releases/tag/${release.tag}';
    await launchUrl(Uri.parse(url), mode: LaunchMode.externalApplication);
  }

  String _shortError(Object error) {
    final text = error.toString();
    return text.length > 160 ? '${text.substring(0, 160)}…' : text;
  }

  @override
  Widget build(BuildContext context) {
    return ConstrainedBox(
      constraints: BoxConstraints(
        maxWidth: isTooNarrow(context) ? 320 : 430,
        maxHeight: MediaQuery.heightOf(context) * 0.78,
      ),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 18, 20, 12),
        child: _buildBody(context),
      ),
    );
  }

  Widget _buildBody(BuildContext context) {
    final l10n = AppLocalizations.of(context);

    if (_checking) {
      return SizedBox(
        height: 160,
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const CircularProgressIndicator(),
            const SizedBox(height: 16),
            Text(l10n.checkingUpdates),
          ],
        ),
      );
    }

    final result = _result;
    if (result == null) {
      return _buildMessage(
        l10n.updateInvalidResponse,
        action: _closeButton(l10n),
      );
    }

    if (result.error != null) {
      return _buildFailure(l10n);
    }

    if (!result.updateAvailable || result.release == null) {
      return _buildMessage(
        l10n.alreadyLatest,
        icon: Icons.check_circle_outline_rounded,
        action: _closeButton(l10n),
      );
    }

    return _buildUpdate(context, l10n, result);
  }

  Widget _buildFailure(AppLocalizations l10n) {
    return SizedBox(
      height: 240,
      child: Column(
        children: [
          const Spacer(),
          const Icon(Icons.cloud_off_rounded, size: 36),
          const SizedBox(height: 12),
          Text(l10n.updateAllSourcesFailed, textAlign: TextAlign.center),
          const Spacer(),
          Align(
            alignment: Alignment.centerRight,
            child: Wrap(
              alignment: WrapAlignment.end,
              spacing: 8,
              runSpacing: 4,
              children: [
                TextButton(onPressed: _close, child: Text(l10n.cancel)),
                TextButton(
                  onPressed: _openReleasePage,
                  child: Text(l10n.openReleasePage),
                ),
                ElevatedButton(onPressed: _check, child: Text(l10n.retry)),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildMessage(
    String message, {
    IconData icon = Icons.info_outline_rounded,
    Widget? action,
  }) {
    return SizedBox(
      height: 180,
      child: Column(
        children: [
          const Spacer(),
          Icon(icon, size: 36),
          const SizedBox(height: 12),
          Text(message, textAlign: TextAlign.center),
          const Spacer(),
          if (action != null) Align(alignment: Alignment.centerRight, child: action),
        ],
      ),
    );
  }

  Widget _closeButton(AppLocalizations l10n) {
    return TextButton(onPressed: _close, child: Text(l10n.close));
  }

  Widget _buildUpdate(
    BuildContext context,
    AppLocalizations l10n,
    AppUpdateResult result,
  ) {
    final release = result.release!;
    final progress = _progress;
    final percent = progress == null ? null : (progress * 100).clamp(0, 100);

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            const Icon(Icons.system_update_alt_rounded, size: 28),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                l10n.updateAvailableTitle,
                style: const TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        Text(
          '${release.tag}  ·  ${l10n.currentVersion(result.currentVersion)}',
          style: const TextStyle(fontSize: 12),
        ),
        if (release.changelog.isNotEmpty) ...[
          const SizedBox(height: 14),
          Text(
            l10n.updateNotes,
            style: const TextStyle(fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 4),
          ConstrainedBox(
            constraints: const BoxConstraints(maxHeight: 150),
            child: SingleChildScrollView(child: Text(release.changelog)),
          ),
        ],
        if (release.size > 0) ...[
          const SizedBox(height: 10),
          Text(
            l10n.updateSize(formatUpdateSize(release.size)),
            style: const TextStyle(fontSize: 12),
          ),
        ],
        if (_errorMessage != null) ...[
          const SizedBox(height: 12),
          Text(
            _errorMessage!,
            style: TextStyle(color: Theme.of(context).colorScheme.error),
          ),
        ],
        if (_downloading) ...[
          const SizedBox(height: 16),
          LinearProgressIndicator(value: progress),
          const SizedBox(height: 8),
          Text(
            percent == null
                ? l10n.downloadingUpdate
                : l10n.downloadingProgress(percent.round()),
            style: const TextStyle(fontSize: 12),
          ),
          if (_total > 0)
            Text(
              '${formatUpdateSize(_received)} / ${formatUpdateSize(_total)}',
              style: const TextStyle(fontSize: 12),
            ),
        ],
        const SizedBox(height: 18),
        Align(
          alignment: Alignment.centerRight,
          child: _buildActions(l10n, release),
        ),
      ],
    );
  }

  Widget _buildActions(AppLocalizations l10n, AppRelease release) {
    if (_downloading) {
      return TextButton(
        onPressed: _downloader.cancel,
        child: Text(l10n.cancelDownload),
      );
    }

    if (_downloadedFile != null) {
      if (_installPermissionNeeded) {
        return Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextButton(
              onPressed: () => _openInstallSettings(),
              child: Text(l10n.openSettings),
            ),
            const SizedBox(width: 12),
            ElevatedButton(
              onPressed: _installDownloaded,
              child: Text(l10n.installNow),
            ),
          ],
        );
      }
      return Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          TextButton(onPressed: _close, child: Text(l10n.cancel)),
          const SizedBox(width: 12),
          ElevatedButton(
            onPressed: _installDownloaded,
            child: Text(l10n.installNow),
          ),
        ],
      );
    }

    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        TextButton(onPressed: _close, child: Text(l10n.cancel)),
        const SizedBox(width: 12),
        ElevatedButton(
          onPressed: Platform.isAndroid ? _startDownload : _openReleasePage,
          child: Text(
            Platform.isAndroid ? l10n.updateNow : l10n.go2Download,
          ),
        ),
      ],
    );
  }

  void _close() {
    Navigator.pop(context);
  }
}
