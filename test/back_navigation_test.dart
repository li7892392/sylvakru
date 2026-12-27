import 'package:flutter_test/flutter_test.dart';
import 'package:sylvakru/base/utils/back_navigation.dart';

void main() {
  bool canPop({
    String currentRootLabel = 'albums',
    String firstScreenLabel = 'home',
    bool hasDetail = false,
    bool normalViewMode = true,
    bool firstLaunch = false,
    bool isTv = false,
  }) {
    return shouldUseSystemBack(
      currentRootLabel: currentRootLabel,
      firstScreenLabel: firstScreenLabel,
      hasDetail: hasDetail,
      normalViewMode: normalViewMode,
      firstLaunch: firstLaunch,
      isTv: isTv,
    );
  }

  group('shouldUseSystemBack', () {
    test('first root tab keeps in-app double-back confirmation', () {
      expect(canPop(currentRootLabel: 'home'), isFalse);
    });

    test('non-first root tab without detail is handled by the system', () {
      expect(canPop(currentRootLabel: 'albums'), isTrue);
    });

    test('a detail layer is always popped by the app', () {
      expect(canPop(currentRootLabel: 'albums', hasDetail: true), isFalse);
    });

    test('mini and big picture modes keep the existing in-app handling', () {
      expect(canPop(normalViewMode: false), isFalse);
    });

    test('first launch, TV and empty root never use system back', () {
      expect(canPop(firstLaunch: true), isFalse);
      expect(canPop(isTv: true), isFalse);
      expect(canPop(currentRootLabel: ''), isFalse);
    });
  });
}
