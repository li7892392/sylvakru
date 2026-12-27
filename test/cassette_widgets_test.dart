import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sylvakru/base/widgets/cassette_widgets.dart';

void main() {
  testWidgets('CassetteCover shows a placeholder without a usable URL', (
    tester,
  ) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(body: CassetteCover(url: null, size: 50)),
      ),
    );

    expect(find.byType(ImageIcon), findsOneWidget);
    expect(
      find.byWidgetPredicate(
        (widget) => widget is Image && widget.image is NetworkImage,
      ),
      findsNothing,
    );

    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(body: CassetteCover(url: 'ftp://host/cover.jpg')),
      ),
    );

    expect(find.byType(ImageIcon), findsOneWidget);
    expect(
      find.byWidgetPredicate(
        (widget) => widget is Image && widget.image is NetworkImage,
      ),
      findsNothing,
    );
  });
}
