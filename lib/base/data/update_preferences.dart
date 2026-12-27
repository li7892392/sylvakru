import 'package:flutter/foundation.dart';

/// Optional user-supplied latest.json URL. Empty means use the built-in chain.
final customUpdateUrlNotifier = ValueNotifier<String>('');

/// Stable id of the source that most recently succeeded, used to try it first
/// on the next check.
final lastUpdateSourceNotifier = ValueNotifier<String>('');
