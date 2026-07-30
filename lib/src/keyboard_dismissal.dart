import 'package:flutter/widgets.dart';

/// Determines when sheet gestures dismiss the software keyboard.
@immutable
sealed class FlutterTrayKeyboardDismissBehavior {
  const FlutterTrayKeyboardDismissBehavior({
    required this.isContentScrollAware,
  });

  /// Never dismisses the keyboard automatically.
  const factory FlutterTrayKeyboardDismissBehavior.manual() =
      FlutterTrayManualKeyboardDismissBehavior;

  /// Dismisses for a vertical drag in either direction.
  const factory FlutterTrayKeyboardDismissBehavior.onDrag({
    bool isContentScrollAware,
  }) = FlutterTrayDragKeyboardDismissBehavior;

  /// Dismisses only when the user drags downward.
  const factory FlutterTrayKeyboardDismissBehavior.onDragDown({
    bool isContentScrollAware,
  }) = FlutterTrayDragDownKeyboardDismissBehavior;

  /// Dismisses only when the user drags upward.
  const factory FlutterTrayKeyboardDismissBehavior.onDragUp({
    bool isContentScrollAware,
  }) = FlutterTrayDragUpKeyboardDismissBehavior;

  /// Whether scrolling content should be treated like dragging the sheet.
  final bool isContentScrollAware;

  /// Whether a user drag with vertical [delta] should dismiss the keyboard.
  ///
  /// Positive delta means the pointer moved downward.
  bool shouldDismiss(double delta);
}

/// A manual-only keyboard dismissal policy.
final class FlutterTrayManualKeyboardDismissBehavior
    extends FlutterTrayKeyboardDismissBehavior {
  /// Creates a manual-only behavior.
  const FlutterTrayManualKeyboardDismissBehavior()
    : super(isContentScrollAware: false);

  @override
  bool shouldDismiss(double delta) => false;
}

/// Dismisses for any non-zero vertical drag.
final class FlutterTrayDragKeyboardDismissBehavior
    extends FlutterTrayKeyboardDismissBehavior {
  /// Creates an any-direction drag behavior.
  const FlutterTrayDragKeyboardDismissBehavior({
    super.isContentScrollAware = false,
  });

  @override
  bool shouldDismiss(double delta) => delta != 0;
}

/// Dismisses only for downward drags.
final class FlutterTrayDragDownKeyboardDismissBehavior
    extends FlutterTrayKeyboardDismissBehavior {
  /// Creates a downward-drag behavior.
  const FlutterTrayDragDownKeyboardDismissBehavior({
    super.isContentScrollAware = false,
  });

  @override
  bool shouldDismiss(double delta) => delta > 0;
}

/// Dismisses only for upward drags.
final class FlutterTrayDragUpKeyboardDismissBehavior
    extends FlutterTrayKeyboardDismissBehavior {
  /// Creates an upward-drag behavior.
  const FlutterTrayDragUpKeyboardDismissBehavior({
    super.isContentScrollAware = false,
  });

  @override
  bool shouldDismiss(double delta) => delta < 0;
}

/// Applies a keyboard-dismiss behavior to a custom drag region.
class FlutterTrayKeyboardDismissRegion extends StatelessWidget {
  /// Creates a keyboard-aware pointer region.
  const FlutterTrayKeyboardDismissRegion({
    required this.behavior,
    required this.child,
    super.key,
  });

  /// Gesture policy applied to pointer movement in this region.
  final FlutterTrayKeyboardDismissBehavior behavior;

  /// Widget that receives pointer events normally.
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Listener(
      behavior: HitTestBehavior.translucent,
      onPointerMove: (event) {
        if (behavior.shouldDismiss(event.delta.dy)) {
          FocusManager.instance.primaryFocus?.unfocus();
        }
      },
      child: child,
    );
  }
}

/// Adds optional scroll-aware keyboard dismissal to sheet content.
class FlutterTrayKeyboardDismissible extends StatelessWidget {
  /// Creates a keyboard-aware sheet subtree.
  const FlutterTrayKeyboardDismissible({
    required this.behavior,
    required this.child,
    super.key,
  });

  /// Keyboard dismissal strategy.
  final FlutterTrayKeyboardDismissBehavior behavior;

  /// Sheet subtree.
  final Widget child;

  @override
  Widget build(BuildContext context) {
    if (!behavior.isContentScrollAware) return child;
    return NotificationListener<ScrollUpdateNotification>(
      onNotification: (notification) {
        final scrollDelta = notification.scrollDelta;
        if (scrollDelta != null && behavior.shouldDismiss(-scrollDelta)) {
          FocusManager.instance.primaryFocus?.unfocus();
        }
        return false;
      },
      child: child,
    );
  }
}
