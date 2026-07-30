import 'dart:async';

import 'package:flutter/widgets.dart';

/// Decides whether a dismissal attempt should close the sheet.
///
/// Return `true` to allow the route to pop or `false` to keep it open.
typedef FlutterTrayDismissAttemptCallback =
    FutureOr<bool> Function(BuildContext context);

/// Controls barrier, swipe, and callback-gated dismissal behavior.
@immutable
class FlutterTrayDismissPolicy {
  /// Creates a dismissal policy.
  const FlutterTrayDismissPolicy({
    this.barrierDismissible = true,
    this.swipeDismissible = true,
    this.onDismissAttempt,
  });

  /// Creates a policy that blocks every route dismissal attempt.
  const FlutterTrayDismissPolicy.locked({
    this.barrierDismissible = false,
    this.swipeDismissible = false,
  }) : onDismissAttempt = _denyDismissal;

  /// Whether tapping the modal barrier can attempt dismissal.
  final bool barrierDismissible;

  /// Whether a route-owned downward drag can attempt dismissal.
  final bool swipeDismissible;

  /// Optional asynchronous gate invoked before the route is popped.
  final FlutterTrayDismissAttemptCallback? onDismissAttempt;

  static bool _denyDismissal(BuildContext context) => false;
}
