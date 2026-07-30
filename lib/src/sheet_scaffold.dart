import 'package:flutter/material.dart';

/// Controls whether a stationary action occupies space in the sheet.
@immutable
sealed class FlutterTrayActionVisibility {
  const FlutterTrayActionVisibility();

  /// Keeps the action visible.
  const factory FlutterTrayActionVisibility.always() =
      FlutterTrayAlwaysActionVisibility;

  /// Hides the action while the software keyboard is visible.
  const factory FlutterTrayActionVisibility.keyboardHidden() =
      FlutterTrayKeyboardHiddenActionVisibility;

  /// Uses an animation whose value ranges from hidden at 0 to visible at 1.
  const factory FlutterTrayActionVisibility.controlled({
    required Animation<double> animation,
  }) = FlutterTrayControlledActionVisibility;

  /// Uses [isVisible] when the sheet rebuilds.
  const factory FlutterTrayActionVisibility.conditional({
    required bool Function(BuildContext context) isVisible,
  }) = FlutterTrayConditionalActionVisibility;
}

/// An always-visible stationary action.
final class FlutterTrayAlwaysActionVisibility
    extends FlutterTrayActionVisibility {
  /// Creates an always-visible policy.
  const FlutterTrayAlwaysActionVisibility();
}

/// Hides a stationary action while the keyboard is visible.
final class FlutterTrayKeyboardHiddenActionVisibility
    extends FlutterTrayActionVisibility {
  /// Creates a keyboard-sensitive policy.
  const FlutterTrayKeyboardHiddenActionVisibility();
}

/// Drives stationary-action visibility with an animation.
final class FlutterTrayControlledActionVisibility
    extends FlutterTrayActionVisibility {
  /// Creates an animation-controlled policy.
  const FlutterTrayControlledActionVisibility({
    required this.animation,
  });

  /// Visibility animation from 0 to 1.
  final Animation<double> animation;
}

/// Resolves stationary-action visibility from the current build context.
final class FlutterTrayConditionalActionVisibility
    extends FlutterTrayActionVisibility {
  /// Creates a conditional policy.
  const FlutterTrayConditionalActionVisibility({
    required this.isVisible,
  });

  /// Called whenever the action region rebuilds.
  final bool Function(BuildContext context) isVisible;
}

/// A content-sized scaffold with optional top and bottom slots.
///
/// All slots accept arbitrary widgets. They move together as one logical page.
/// Use the sheet's primary action builder for an action that remains stationary
/// while pages transition.
class FlutterTrayScaffold extends StatelessWidget {
  /// Creates a sheet scaffold.
  const FlutterTrayScaffold({
    required this.body,
    this.topBar,
    this.bottomBar,
    this.backgroundColor,
    super.key,
  });

  /// Optional widget above [body].
  final Widget? topBar;

  /// Main page content.
  final Widget body;

  /// Optional page-local widget below [body].
  final Widget? bottomBar;

  /// Optional background behind all slots.
  final Color? backgroundColor;

  @override
  Widget build(BuildContext context) {
    final content = LayoutBuilder(
      builder: (context, constraints) {
        final isTight =
            constraints.hasBoundedHeight &&
            constraints.minHeight == constraints.maxHeight;
        return Column(
          mainAxisSize: isTight ? MainAxisSize.max : MainAxisSize.min,
          children: [
            ?topBar,
            if (isTight) Expanded(child: body) else body,
            ?bottomBar,
          ],
        );
      },
    );
    final backgroundColor = this.backgroundColor;
    return backgroundColor == null
        ? content
        : ColoredBox(color: backgroundColor, child: content);
  }
}

/// Applies [visibility] while preserving the action widget's identity.
class FlutterTrayActionVisibilityRegion extends StatelessWidget {
  /// Creates a stationary-action visibility region.
  const FlutterTrayActionVisibilityRegion({
    required this.visibility,
    required this.keyboardVisible,
    required this.duration,
    required this.curve,
    required this.child,
    super.key,
  });

  /// Visibility policy.
  final FlutterTrayActionVisibility visibility;

  /// Whether the route currently has a non-zero keyboard inset.
  final bool keyboardVisible;

  /// Duration for boolean visibility changes.
  final Duration duration;

  /// Curve for boolean visibility changes.
  final Curve curve;

  /// Arbitrary action widget.
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final visibility = this.visibility;
    if (visibility is FlutterTrayControlledActionVisibility) {
      return AnimatedBuilder(
        animation: visibility.animation,
        child: child,
        builder: (context, child) => _VisibilityFactor(
          value: visibility.animation.value,
          child: child!,
        ),
      );
    }

    final isVisible = switch (visibility) {
      FlutterTrayAlwaysActionVisibility() => true,
      FlutterTrayKeyboardHiddenActionVisibility() => !keyboardVisible,
      FlutterTrayConditionalActionVisibility(:final isVisible) => isVisible(
        context,
      ),
      FlutterTrayControlledActionVisibility() => true,
    };
    return TweenAnimationBuilder<double>(
      duration: duration,
      curve: curve,
      tween: Tween<double>(end: isVisible ? 1 : 0),
      child: child,
      builder: (context, value, child) =>
          _VisibilityFactor(value: value, child: child!),
    );
  }
}

class _VisibilityFactor extends StatelessWidget {
  const _VisibilityFactor({required this.value, required this.child});

  final double value;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final clampedValue = value.clamp(0.0, 1.0);
    return IgnorePointer(
      ignoring: clampedValue < 1,
      child: ExcludeSemantics(
        excluding: clampedValue == 0,
        child: Opacity(
          opacity: clampedValue,
          child: Align(heightFactor: clampedValue, child: child),
        ),
      ),
    );
  }
}
