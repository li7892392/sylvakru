/// Whether Android's system back should be allowed to pop the root route.
///
/// Detail pages live in per-tab nested navigators, not on the root navigator.
/// If the root route were allowed to pop while a detail page is open, Android
/// would close the whole app instead of returning to the list. Therefore the
/// system handles back only on a non-first root tab with no detail open; the
/// first root tab keeps the in-app double-back exit confirmation.
bool shouldUseSystemBack({
  required bool isTv,
  required bool firstLaunch,
  required bool normalViewMode,
  required String currentRootLabel,
  required String firstScreenLabel,
  required bool hasDetail,
}) {
  if (isTv || firstLaunch || !normalViewMode) return false;
  if (currentRootLabel.isEmpty) return false;
  if (hasDetail) return false;
  return currentRootLabel != firstScreenLabel;
}
