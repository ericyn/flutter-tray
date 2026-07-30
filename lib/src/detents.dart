import 'package:flutter/animation.dart';
import 'package:flutter/foundation.dart';

/// Layout values used to resolve an [FlutterTrayDetent].
@immutable
class FlutterTrayDetentLayout {
  /// Creates detent layout metrics.
  const FlutterTrayDetentLayout({
    required this.viewportExtent,
    required this.contentExtent,
  }) : assert(viewportExtent >= 0, 'viewportExtent must not be negative'),
       assert(contentExtent >= 0, 'contentExtent must not be negative');

  /// Maximum height available to the sheet.
  final double viewportExtent;

  /// Natural height of the sheet's current content.
  final double contentExtent;

  /// Clamps an extent to the available viewport.
  double clampExtent(double extent) => extent.clamp(0.0, viewportExtent);
}

/// A typed height at which a Flutter tray can settle.
sealed class FlutterTrayDetent {
  const FlutterTrayDetent();

  /// A height proportional to the sheet's natural content height.
  const factory FlutterTrayDetent.content({
    double fraction,
  }) = FlutterTrayContentDetent;

  /// A fixed height in logical pixels.
  const factory FlutterTrayDetent.pixels(
    double extent,
  ) = FlutterTrayPixelDetent;

  /// A height proportional to the available viewport.
  const factory FlutterTrayDetent.viewport({
    required double fraction,
  }) = FlutterTrayViewportDetent;

  /// Resolves this detent to logical pixels for [layout].
  double resolve(FlutterTrayDetentLayout layout);
}

/// A detent proportional to the sheet's natural content height.
@immutable
final class FlutterTrayContentDetent extends FlutterTrayDetent {
  /// Creates a content-relative detent.
  const FlutterTrayContentDetent({this.fraction = 1})
    : assert(fraction >= 0, 'fraction must not be negative');

  /// Fraction of the natural content height.
  final double fraction;

  @override
  double resolve(FlutterTrayDetentLayout layout) =>
      layout.clampExtent(layout.contentExtent * fraction);

  @override
  bool operator ==(Object other) =>
      other is FlutterTrayContentDetent && other.fraction == fraction;

  @override
  int get hashCode => Object.hash(runtimeType, fraction);
}

/// A fixed-height detent.
@immutable
final class FlutterTrayPixelDetent extends FlutterTrayDetent {
  /// Creates a fixed-height detent.
  const FlutterTrayPixelDetent(this.extent)
    : assert(extent >= 0, 'extent must not be negative');

  /// Height in logical pixels.
  final double extent;

  @override
  double resolve(FlutterTrayDetentLayout layout) => layout.clampExtent(extent);

  @override
  bool operator ==(Object other) =>
      other is FlutterTrayPixelDetent && other.extent == extent;

  @override
  int get hashCode => Object.hash(runtimeType, extent);
}

/// A detent proportional to the available viewport.
@immutable
final class FlutterTrayViewportDetent extends FlutterTrayDetent {
  /// Creates a viewport-relative detent.
  const FlutterTrayViewportDetent({required this.fraction})
    : assert(fraction >= 0, 'fraction must not be negative');

  /// Fraction of the available viewport height.
  final double fraction;

  @override
  double resolve(FlutterTrayDetentLayout layout) =>
      layout.clampExtent(layout.viewportExtent * fraction);

  @override
  bool operator ==(Object other) =>
      other is FlutterTrayViewportDetent && other.fraction == fraction;

  @override
  int get hashCode => Object.hash(runtimeType, fraction);
}

/// Selects the detent at which a sheet should settle after a drag.
abstract interface class FlutterTraySnapGrid {
  /// Creates a velocity-aware grid containing one or more detents.
  const factory FlutterTraySnapGrid.detents({
    required List<FlutterTrayDetent> detents,
    double minimumFlingVelocity,
  }) = FlutterTrayDetentSnapGrid;

  /// Creates a grid that always settles at [detent].
  const factory FlutterTraySnapGrid.single({
    required FlutterTrayDetent detent,
  }) = FlutterTraySingleSnapGrid;

  /// Creates a grid that can settle anywhere between [minimum] and [maximum].
  const factory FlutterTraySnapGrid.stepless({
    FlutterTrayDetent minimum,
    FlutterTrayDetent maximum,
  }) = FlutterTraySteplessSnapGrid;

  /// Selects a detent for the current [extent] and extent [velocity].
  ///
  /// Positive velocity expands the sheet; negative velocity collapses it.
  FlutterTrayDetent selectDetent(
    FlutterTrayDetentLayout layout,
    double extent,
    double velocity,
  );

  /// Returns the minimum and maximum detents for [layout].
  ({
    FlutterTrayDetent minimum,
    FlutterTrayDetent maximum,
  })
  boundaries(FlutterTrayDetentLayout layout);
}

/// A grid containing one fixed detent.
final class FlutterTraySingleSnapGrid implements FlutterTraySnapGrid {
  /// Creates a single-detent grid.
  const FlutterTraySingleSnapGrid({required this.detent});

  /// The only available detent.
  final FlutterTrayDetent detent;

  @override
  ({
    FlutterTrayDetent minimum,
    FlutterTrayDetent maximum,
  })
  boundaries(FlutterTrayDetentLayout layout) =>
      (minimum: detent, maximum: detent);

  @override
  FlutterTrayDetent selectDetent(
    FlutterTrayDetentLayout layout,
    double extent,
    double velocity,
  ) => detent;
}

/// A velocity-aware grid containing multiple detents.
final class FlutterTrayDetentSnapGrid implements FlutterTraySnapGrid {
  /// Creates a multi-detent grid.
  const FlutterTrayDetentSnapGrid({
    required this.detents,
    this.minimumFlingVelocity = 700,
  }) : assert(
         minimumFlingVelocity >= 0,
         'minimumFlingVelocity must not be negative',
       );

  /// Available detents.
  ///
  /// Provide at least one; declaration order does not matter.
  final List<FlutterTrayDetent> detents;

  /// Minimum absolute velocity that selects the next directional detent.
  final double minimumFlingVelocity;

  List<FlutterTrayDetent> _sorted(
    FlutterTrayDetentLayout layout,
  ) {
    if (detents.isEmpty) {
      throw StateError('A detent snap grid must contain at least one detent.');
    }
    return List<FlutterTrayDetent>.of(detents)
      ..sort((a, b) => a.resolve(layout).compareTo(b.resolve(layout)));
  }

  @override
  ({
    FlutterTrayDetent minimum,
    FlutterTrayDetent maximum,
  })
  boundaries(FlutterTrayDetentLayout layout) {
    final sorted = _sorted(layout);
    return (minimum: sorted.first, maximum: sorted.last);
  }

  @override
  FlutterTrayDetent selectDetent(
    FlutterTrayDetentLayout layout,
    double extent,
    double velocity,
  ) {
    final sorted = _sorted(layout);
    var nearest = sorted.first;
    var nearestDistance = (nearest.resolve(layout) - extent).abs();
    for (final detent in sorted.skip(1)) {
      final distance = (detent.resolve(layout) - extent).abs();
      if (distance < nearestDistance) {
        nearest = detent;
        nearestDistance = distance;
      }
    }

    if (velocity.abs() < minimumFlingVelocity) return nearest;
    if (velocity > 0) {
      for (final detent in sorted) {
        if (detent.resolve(layout) > extent) return detent;
      }
      return sorted.last;
    }

    for (final detent in sorted.reversed) {
      if (detent.resolve(layout) < extent) return detent;
    }
    return sorted.first;
  }
}

/// A grid that settles at any height between two boundaries.
final class FlutterTraySteplessSnapGrid implements FlutterTraySnapGrid {
  /// Creates a stepless grid.
  const FlutterTraySteplessSnapGrid({
    this.minimum = const FlutterTrayDetent.pixels(0),
    this.maximum = const FlutterTrayDetent.viewport(fraction: 1),
  });

  /// Minimum allowed height.
  final FlutterTrayDetent minimum;

  /// Maximum allowed height.
  final FlutterTrayDetent maximum;

  @override
  ({
    FlutterTrayDetent minimum,
    FlutterTrayDetent maximum,
  })
  boundaries(FlutterTrayDetentLayout layout) {
    final minimumExtent = minimum.resolve(layout);
    final maximumExtent = maximum.resolve(layout);
    return minimumExtent <= maximumExtent
        ? (minimum: minimum, maximum: maximum)
        : (minimum: maximum, maximum: minimum);
  }

  @override
  FlutterTrayDetent selectDetent(
    FlutterTrayDetentLayout layout,
    double extent,
    double velocity,
  ) {
    final bounds = boundaries(layout);
    final resolved = extent.clamp(
      bounds.minimum.resolve(layout),
      bounds.maximum.resolve(layout),
    );
    return FlutterTrayDetent.pixels(resolved);
  }
}

/// Configures interactive detents for a floating Flutter tray.
@immutable
class FlutterTrayDetentConfiguration {
  /// Creates a detent configuration.
  const FlutterTrayDetentConfiguration({
    required this.snapGrid,
    this.initialDetent = const FlutterTrayDetent.content(),
    this.animationDuration = const Duration(milliseconds: 260),
    this.animationCurve = Curves.easeOutCubic,
    this.dragEnabled = true,
  });

  /// Grid used after drags and programmatic detent changes.
  final FlutterTraySnapGrid snapGrid;

  /// Detent selected after the natural content height is first measured.
  final FlutterTrayDetent initialDetent;

  /// Duration used to settle at a selected detent.
  final Duration animationDuration;

  /// Curve used to settle at a selected detent.
  final Curve animationCurve;

  /// Whether the floating handle changes detents through vertical drags.
  final bool dragEnabled;
}
