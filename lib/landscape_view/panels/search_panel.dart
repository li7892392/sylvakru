part of '../../layer/search_layer.dart';

extension SearchPanel on SearchLayerState {
  Widget panelView(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return Column(
      children: [
        TitleBar(hintText: l10n.searchSongs, textController: textController),
        Expanded(child: content(context)),
      ],
    );
  }
}
