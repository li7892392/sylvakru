part of '../../layer/search_layer.dart';

extension SearchPage on SearchLayerState {
  Widget pageView(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return myScaffold(
      context: context,
      body: content(context),
      title: l10n.search,
      actions: [
        MySearchField(
          hintText: l10n.searchSongs,
          textController: textController,
          rightPadding: true,
        ),
      ],
    );
  }
}
