import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:sylvakru/base/audio_handler.dart';
import 'package:sylvakru/base/data/library.dart';
import 'package:sylvakru/base/my_audio_metadata.dart';
import 'package:sylvakru/base/services/cassette_client.dart';
import 'package:sylvakru/base/services/interaction.dart';
import 'package:sylvakru/base/services/stream_client.dart';
import 'package:sylvakru/base/utils/common_utils.dart';
import 'package:sylvakru/base/widgets/cassette_widgets.dart';
import 'package:sylvakru/base/widgets/my_navigator.dart';
import 'package:sylvakru/base/widgets/my_scaffold.dart';
import 'package:sylvakru/l10n/generated/app_localizations.dart';
import 'package:sylvakru/landscape_view/title_bar.dart';
import 'package:sylvakru/layer/layers_manager.dart';

part '../landscape_view/panels/discover_panel.dart';
part '../portrait_view/pages/discover_page.dart';

final GlobalKey<NavigatorState> discoverKey = GlobalKey();
final discoverVisibleNotifier = ValueNotifier(true);

class DiscoverLayer extends StatefulWidget {
  const DiscoverLayer({super.key});

  @override
  State<StatefulWidget> createState() => DiscoverLayerState();
}

class DiscoverLayerState extends State<DiscoverLayer> {
  bool loading = true;
  bool loadingChart = false;
  bool chartFailed = false;
  CassetteDaily? daily;
  List<CassetteChart> charts = [];
  CassetteChartDetail? openedChart;
  final Map<String, List<CassetteTrack>> chartPreviews = {};
  int _previewSeq = 0;

  CassetteClient? get client {
    final tmp = streamClient;
    return tmp is CassetteClient ? tmp : null;
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => load());
  }

  Future<void> load() async {
    if (!mounted) {
      return;
    }

    final cassette = client;
    if (cassette == null) {
      if (mounted) {
        setState(() => loading = false);
      }
      return;
    }

    setState(() {
      loading = true;
      chartFailed = false;
    });

    final dailyResult = await cassette.getDaily();
    final chartList = await cassette.getCharts();
    if (!mounted) {
      return;
    }

    final chartItems = chartList ?? [];
    setState(() {
      daily = dailyResult;
      charts = chartItems;
      chartPreviews.clear();
      loading = false;
    });
    final seq = ++_previewSeq;
    unawaited(loadChartPreviews(chartItems, seq));
  }

  Future<void> loadChartPreviews(
    List<CassetteChart> chartItems,
    int seq,
  ) async {
    final cassette = client;
    if (cassette == null) {
      return;
    }
    for (final chart in chartItems) {
      if (!mounted || seq != _previewSeq) {
        return;
      }
      final detail = await cassette.getChart(chart.id);
      if (!mounted || seq != _previewSeq) {
        return;
      }
      if (detail != null && detail.items.isNotEmpty) {
        setState(() => chartPreviews[chart.id] = detail.items);
      }
    }
  }

  Future<void> openChart(CassetteChart chart) async {
    final cassette = client;
    if (cassette == null) {
      return;
    }

    setState(() {
      loadingChart = true;
      chartFailed = false;
      openedChart = CassetteChartDetail(id: chart.id, name: chart.name);
    });

    final detail = await cassette.getChart(chart.id);
    if (!mounted) {
      return;
    }

    setState(() {
      loadingChart = false;
      if (detail == null) {
        chartFailed = true;
      } else {
        openedChart = detail;
        if (detail.items.isNotEmpty) {
          chartPreviews[detail.id] = detail.items;
        }
      }
    });
  }

  void closeChart() {
    setState(() {
      openedChart = null;
      chartFailed = false;
    });
  }

  Future<void> playTrack(CassetteTrack track) async {
    final local = _findLocal(track);
    if (local != null) {
      audioHandler.setPlayQueue([local], 0);
      return;
    }

    final cassette = client;
    final song = cassette == null
        ? null
        : await cassette.findLibrarySong(track.title, track.artist ?? '');
    if (!mounted) {
      return;
    }
    if (song == null) {
      showCenterMessage(getAppLocalizations().trackNotInLibrary);
      return;
    }
    audioHandler.setPlayQueue([song], 0);
  }

  MyAudioMetadata? _findLocal(CassetteTrack track) {
    final title = track.title.trim().toLowerCase();
    if (title.isEmpty) {
      return null;
    }
    final artist = (track.artist ?? '').trim().toLowerCase();

    MyAudioMetadata? containsTitle;
    for (final song in library.songList) {
      final songTitle = (song.title ?? '').trim().toLowerCase();
      if (songTitle == title) {
        if (artist.isEmpty ||
            (song.artist ?? '').toLowerCase().contains(artist)) {
          return song;
        }
        containsTitle ??= song;
      } else if (containsTitle == null && songTitle.contains(title)) {
        containsTitle = song;
      }
    }
    return containsTitle;
  }

  @override
  Widget build(BuildContext context) {
    return myNavigator(
      key: discoverKey,
      visibleNotifier: discoverVisibleNotifier,
      pageViewBuilder: () => pageView(context),
      panelViewBuilder: () => panelView(context),
    );
  }

  Widget content(BuildContext context) {
    final l10n = AppLocalizations.of(context);

    if (client == null) {
      return CassetteHint(
        message: l10n.cassetteRequired,
        onRetry: () => layersManager.switchRootLayer('settings'),
      );
    }

    if (loading) {
      return loadingContent();
    }

    if (openedChart != null) {
      return chartContent(context);
    }

    if (daily == null && charts.isEmpty) {
      return CassetteHint(message: l10n.loadFailed, onRetry: load);
    }

    return ListView(
      padding: const EdgeInsets.only(top: 5, bottom: 90),
      children: [
        sectionHeader(
          daily?.date == null
              ? l10n.dailyRecommend
              : '${l10n.dailyRecommend} · ${daily!.date}',
        ),
        if (daily == null || daily!.items.isEmpty)
          SizedBox(
            height: 120,
            child: CassetteHint(message: l10n.nothingHere),
          )
        else ...[
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 20),
            child: CassetteDailyBanner(
              track: daily!.items.first,
              onPlay: () => playTrack(daily!.items.first),
            ),
          ),
          if (daily!.items.length > 1)
            SizedBox(
              height: 225,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.fromLTRB(20, 12, 20, 0),
                itemCount: daily!.items.length - 1,
                separatorBuilder: (context, index) => const SizedBox(width: 12),
                itemBuilder: (context, index) {
                  final track = daily!.items[index + 1];
                  return CassetteTrackCard(
                    track: track,
                    onPlay: () => playTrack(track),
                  );
                },
              ),
            ),
        ],
        const SizedBox(height: 10),
        sectionHeader(l10n.charts),
        if (charts.isEmpty)
          SizedBox(
            height: 120,
            child: CassetteHint(message: l10n.nothingHere),
          )
        else
          ...charts.map(chartTile),
      ],
    );
  }

  Widget sectionHeader(String text) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 10, 20, 10),
      child: Text(
        text,
        style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 20),
      ),
    );
  }

  Widget loadingContent() {
    return ListView(
      padding: const EdgeInsets.only(top: 5, bottom: 90),
      children: [
        const Padding(
          padding: EdgeInsets.fromLTRB(20, 10, 20, 10),
          child: CassetteSkeletonBox(width: 130, height: 22),
        ),
        const Padding(
          padding: EdgeInsets.symmetric(horizontal: 20),
          child: CassetteSkeletonBox(height: 190, borderRadius: 16),
        ),
        const SizedBox(height: 10),
        const Padding(
          padding: EdgeInsets.fromLTRB(20, 10, 20, 10),
          child: CassetteSkeletonBox(width: 90, height: 22),
        ),
        SizedBox(
          height: 210,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            physics: const NeverScrollableScrollPhysics(),
            padding: const EdgeInsets.symmetric(horizontal: 20),
            itemCount: 4,
            separatorBuilder: (context, index) => const SizedBox(width: 12),
            itemBuilder: (context, index) {
              return const SizedBox(
                width: 128,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    CassetteSkeletonBox(width: 128, height: 128, borderRadius: 12),
                    SizedBox(height: 7),
                    CassetteSkeletonBox(width: 105, height: 14),
                    SizedBox(height: 7),
                    CassetteSkeletonBox(width: 75, height: 11),
                  ],
                ),
              );
            },
          ),
        ),
        const SizedBox(height: 12),
        for (var i = 0; i < 3; i++)
          const Padding(
            padding: EdgeInsets.symmetric(horizontal: 20, vertical: 8),
            child: Row(
              children: [
                CassetteSkeletonBox(width: 128, height: 40, borderRadius: 6),
                SizedBox(width: 12),
                Expanded(child: CassetteSkeletonBox(height: 16)),
                SizedBox(width: 12),
                CassetteSkeletonBox(width: 18, height: 18),
              ],
            ),
          ),
      ],
    );
  }

  Widget chartTile(CassetteChart chart) {
    final l10n = AppLocalizations.of(context);
    final subtitle = chart.description?.isNotEmpty == true
        ? chart.description!
        : (chart.count == null ? '' : l10n.songCount(chart.count!));
    final previews = chartPreviews[chart.id] ?? const <CassetteTrack>[];

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 4),
      child: InkWell(
        onTap: () => openChart(chart),
        borderRadius: BorderRadius.circular(12),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 8),
          child: Row(
            children: [
              CassetteChartCoverStrip(
                covers: [for (final track in previews) track.coverUrl],
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      chart.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w600,
                      ),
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
              const Icon(Icons.chevron_right_rounded),
            ],
          ),
        ),
      ),
    );
  }

  Widget chartContent(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final chart = openedChart!;

    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
          child: Row(
            children: [
              IconButton(
                onPressed: closeChart,
                icon: const Icon(Icons.arrow_back_ios_new_rounded, size: 20),
              ),
              Expanded(
                child: Text(
                  chart.name.isEmpty ? l10n.charts : chart.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontWeight: FontWeight.bold,
                    fontSize: 18,
                  ),
                ),
              ),
            ],
          ),
        ),
        Expanded(
          child: loadingChart
              ? const CassetteTrackListSkeleton()
              : chartFailed
              ? CassetteHint(
                  message: l10n.loadFailed,
                  onRetry: () =>
                      openChart(CassetteChart(id: chart.id, name: chart.name)),
                )
              : chart.items.isEmpty
              ? CassetteHint(message: l10n.nothingHere)
              : ListView.builder(
                  padding: const EdgeInsets.only(bottom: 90),
                  itemCount: chart.items.length,
                  itemBuilder: (context, index) {
                    final track = chart.items[index];
                    return CassetteTrackTile(
                      track: track,
                      onTap: () => playTrack(track),
                      onPlay: () => playTrack(track),
                    );
                  },
                ),
        ),
      ],
    );
  }
}
