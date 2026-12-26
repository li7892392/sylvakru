import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:sylvakru/base/audio_handler.dart';
import 'package:sylvakru/base/data/library.dart';
import 'package:sylvakru/base/my_audio_metadata.dart';
import 'package:sylvakru/base/services/cassette_client.dart';
import 'package:sylvakru/base/services/cassette_downloads.dart';
import 'package:sylvakru/base/services/color_manager.dart';
import 'package:sylvakru/base/services/stream_client.dart';
import 'package:sylvakru/base/utils/common_utils.dart';
import 'package:sylvakru/base/utils/metadata_utils.dart';
import 'package:sylvakru/base/widgets/cassette_widgets.dart';
import 'package:sylvakru/base/widgets/cover_art_widget.dart';
import 'package:sylvakru/base/widgets/my_navigator.dart';
import 'package:sylvakru/base/widgets/my_scaffold.dart';
import 'package:sylvakru/l10n/generated/app_localizations.dart';
import 'package:sylvakru/landscape_view/title_bar.dart';
import 'package:sylvakru/layer/layers_manager.dart';
import 'package:sylvakru/portrait_view/my_search_field.dart';

part '../landscape_view/panels/search_panel.dart';
part '../portrait_view/pages/search_page.dart';

final GlobalKey<NavigatorState> searchKey = GlobalKey();
final searchVisibleNotifier = ValueNotifier(true);

class SearchLayer extends StatefulWidget {
  const SearchLayer({super.key});

  @override
  State<StatefulWidget> createState() => SearchLayerState();
}

class SearchLayerState extends State<SearchLayer> {
  final textController = TextEditingController();
  Timer? debounce;

  int tab = 0;

  int _searchSeq = 0;
  List<CassetteTrack> onlineResults = [];
  bool onlineLoading = false;
  bool onlineHasMore = false;
  bool onlineFailed = false;
  int onlinePage = 1;

  CassetteClient? get client {
    final tmp = streamClient;
    return tmp is CassetteClient ? tmp : null;
  }

  @override
  void initState() {
    super.initState();
    textController.addListener(onQueryChanged);
  }

  @override
  void dispose() {
    debounce?.cancel();
    textController.dispose();
    super.dispose();
  }

  void onQueryChanged() {
    debounce?.cancel();
    debounce = Timer(const Duration(milliseconds: 350), () {
      if (!mounted) {
        return;
      }
      if (tab == 0) {
        setState(() {});
      } else {
        searchOnline(reset: true);
      }
    });
  }

  void selectTab(int value) {
    if (tab == value) {
      return;
    }
    setState(() => tab = value);
    if (value == 1 &&
        textController.text.trim().isNotEmpty &&
        onlineResults.isEmpty) {
      searchOnline(reset: true);
    }
  }

  Future<void> searchOnline({required bool reset}) async {
    final keyword = textController.text.trim();
    if (keyword.isEmpty) {
      _searchSeq++;
      setState(() {
        onlineResults = [];
        onlineLoading = false;
        onlineHasMore = false;
        onlineFailed = false;
        onlinePage = 1;
      });
      return;
    }

    final cassette = client;
    if (cassette == null) {
      setState(() {
        onlineResults = [];
        onlineFailed = true;
      });
      return;
    }

    final seq = ++_searchSeq;
    final page = reset ? 1 : onlinePage;
    setState(() {
      onlineLoading = true;
      if (reset) {
        onlineResults = [];
        onlineFailed = false;
        onlineHasMore = false;
        onlinePage = 1;
      }
    });

    final result = await cassette.searchOnline(keyword, page: page);
    if (!mounted || seq != _searchSeq) {
      return;
    }

    setState(() {
      onlineLoading = false;
      if (result == null) {
        onlineFailed = true;
      } else {
        onlineFailed = false;
        onlinePage = page + 1;
        onlineHasMore = result.hasMore;
        onlineResults = reset
            ? result.items
            : [...onlineResults, ...result.items];
      }
    });
  }

  List<MyAudioMetadata> localResults() {
    final query = textController.text.trim().toLowerCase();
    if (query.isEmpty) {
      return const [];
    }
    return library.songList.where((song) {
      return (song.title ?? '').toLowerCase().contains(query) ||
          (song.artist ?? '').toLowerCase().contains(query) ||
          (song.album ?? '').toLowerCase().contains(query);
    }).toList();
  }

  @override
  Widget build(BuildContext context) {
    return myNavigator(
      key: searchKey,
      visibleNotifier: searchVisibleNotifier,
      pageViewBuilder: () => pageView(context),
      panelViewBuilder: () => panelView(context),
    );
  }

  Widget content(BuildContext context) {
    final l10n = AppLocalizations.of(context);

    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 5, 20, 5),
          child: Row(
            children: [
              tabButton(l10n.library, 0),
              const SizedBox(width: 10),
              tabButton(l10n.online, 1),
            ],
          ),
        ),
        Expanded(
          child: tab == 0 ? localContent(context) : onlineContent(context),
        ),
      ],
    );
  }

  Widget tabButton(String text, int value) {
    final selected = tab == value;

    return ListenableBuilder(
      listenable: selectedItemColor.valueNotifier,
      builder: (context, child) {
        return Material(
          color: selected ? selectedItemColor.value : Colors.transparent,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(10),
          ),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: () => selectTab(value),
            child: Padding(
              padding: const EdgeInsets.symmetric(
                horizontal: 16,
                vertical: 7,
              ),
              child: Text(text, style: const TextStyle(fontSize: 14)),
            ),
          ),
        );
      },
    );
  }

  Widget localContent(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final songs = localResults();

    if (textController.text.trim().isEmpty) {
      return CassetteHint(message: l10n.searchSongs);
    }
    if (songs.isEmpty) {
      return CassetteHint(message: l10n.nothingHere);
    }

    return ListView.builder(
      padding: const EdgeInsets.only(top: 5, bottom: 90),
      itemCount: songs.length,
      itemBuilder: (context, index) {
        final song = songs[index];
        final subtitle = '${getArtist(song)} - ${getAlbum(song)}';

        return InkWell(
          onTap: () {
            audioHandler.setPlayQueue(songs, 0, targetIndex: index);
          },
          borderRadius: BorderRadius.circular(10),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 6),
            child: Row(
              children: [
                CoverArtWidget(
                  size: 46,
                  borderRadius: 6,
                  picture: song.picture,
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        getTitle(song),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontSize: 15),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        subtitle,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontSize: 12),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                Text(
                  formatDuration(getDuration(song)),
                  style: const TextStyle(fontSize: 12),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget onlineContent(BuildContext context) {
    final l10n = AppLocalizations.of(context);

    if (client == null) {
      return CassetteHint(
        message: l10n.cassetteRequired,
        onRetry: () => layersManager.switchRootLayer('settings'),
      );
    }
    if (textController.text.trim().isEmpty) {
      return CassetteHint(message: l10n.onlineSearchHint);
    }
    if (onlineLoading && onlineResults.isEmpty) {
      return Center(
        child: CircularProgressIndicator(color: iconColor.value),
      );
    }
    if (onlineFailed && onlineResults.isEmpty) {
      return CassetteHint(
        message: l10n.loadFailed,
        onRetry: () => searchOnline(reset: true),
      );
    }
    if (onlineResults.isEmpty) {
      return CassetteHint(message: l10n.nothingHere);
    }

    final showFooter = onlineHasMore || onlineLoading;
    return ListView.builder(
      padding: const EdgeInsets.only(top: 5, bottom: 90),
      itemCount: onlineResults.length + (showFooter ? 1 : 0),
      itemBuilder: (context, index) {
        if (index >= onlineResults.length) {
          return Padding(
            padding: const EdgeInsets.symmetric(vertical: 15),
            child: Center(
              child: onlineLoading
                  ? SizedBox(
                      width: 20,
                      height: 20,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: iconColor.value,
                      ),
                    )
                  : TextButton(
                      onPressed: () => searchOnline(reset: false),
                      child: Text(l10n.loadMore),
                    ),
            ),
          );
        }

        final track = onlineResults[index];
        return CassetteTrackTile(
          track: track,
          onTap: () => cassetteDownloads.start(track),
        );
      },
    );
  }
}
