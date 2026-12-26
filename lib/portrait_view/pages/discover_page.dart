part of '../../layer/discover_layer.dart';

extension DiscoverPage on DiscoverLayerState {
  Widget pageView(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return myScaffold(
      context: context,
      body: content(context),
      title: l10n.discover,
    );
  }
}
