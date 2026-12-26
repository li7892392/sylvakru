import 'package:material_ui/material_ui.dart';
import 'package:sylvakru/base/audio_handler.dart';
import 'package:sylvakru/base/data/library.dart';
import 'package:sylvakru/base/my_audio_metadata.dart';
import 'package:sylvakru/base/services/cassette_client.dart';
import 'package:sylvakru/base/services/color_manager.dart';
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

    setState(() {
      daily = dailyResult;
      charts = chartList ?? [];
      loading = false;
    });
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
      return Center(
        child: CircularProgressIndicator(color: iconColor.value),
      );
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
        else
          SizedBox(
            height: 225,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 20),
              itemCount: daily!.items.length,
              separatorBuilder: (context, index) => const SizedBox(width: 12),
              itemBuilder: (context, index) {
                return dailyCard(daily!.items[index]);
              },
            ),
          ),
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

  Widget dailyCard(CassetteTrack track) {
    return SizedBox(
      width: 120,
      child: InkWell(
        onTap: () => playTrack(track),
        borderRadius: BorderRadius.circular(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            CassetteCover(
              url: track.coverUrl,
              size: 120,
              borderRadius: 12,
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

  Widget chartTile(CassetteChart chart) {
    final l10n = AppLocalizations.of(context);
    final subtitle = chart.description?.isNotEmpty == true
        ? chart.description!
        : (chart.count == null ? '' : l10n.songCount(chart.count!));

    return ListTile(
      contentPadding: const EdgeInsets.symmetric(horizontal: 20),
      leading: const Icon(Icons.bar_chart_rounded),
      title: Text(chart.name),
      subtitle: subtitle.isEmpty ? null : Text(subtitle),
      trailing: const Icon(Icons.chevron_right_rounded),
      onTap: () => openChart(chart),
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
              ? Center(
                  child: CircularProgressIndicator(color: iconColor.value),
                )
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
                    );
                  },
                ),
        ),
      ],
    );
  }
}
