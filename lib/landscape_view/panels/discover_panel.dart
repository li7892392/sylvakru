part of '../../layer/discover_layer.dart';

extension DiscoverPanel on DiscoverLayerState {
  Widget panelView(BuildContext context) {
    return Column(
      children: [
        TitleBar(),
        Expanded(child: content(context)),
      ],
    );
  }
}
