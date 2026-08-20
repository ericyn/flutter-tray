import 'dart:async';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter_tray/src/detents.dart';
import 'package:flutter_tray/src/dismissal.dart';
import 'package:flutter_tray/src/keyboard_dismissal.dart';
import 'package:flutter_tray/src/sheet_scaffold.dart';

/// Wraps a sheet surface around [child].
typedef FlutterTraySurfaceBuilder =
    Widget Function(BuildContext context, Widget child);

/// Wraps stationary action content such as a padded or decorated button bar.
typedef FlutterTrayActionWrapperBuilder =
    Widget Function(BuildContext context, Widget child);

/// Selects how [showFlutterTray] places the sheet surface.
enum FlutterTrayPresentation {
  /// Uses Flutter's standard edge-attached modal bottom-sheet surface.
  standard,

  /// Insets a fully rounded surface from the viewport edges.
  floating,
}

/// Reusable defaults for [FlutterTrayPresentation.floating].
abstract final class FlutterTrayDefaults {
  /// Blur applied to the route behind a modal tray.
  static const barrierBlurSigma = 0.0;

  /// Default vertical position of the handle inside a standard surface.
  static const standardDragHandleTopInset = 8.0;

  /// Default standard drag-handle size.
  static const standardDragHandleSize = Size(36, 5);

  /// Space between a floating sheet and the unobscured viewport edges.
  static const floatingMargin = EdgeInsets.all(12);

  /// Space around a floating sheet while the software keyboard is visible.
  static const floatingKeyboardMargin = EdgeInsets.fromLTRB(12, 0, 12, 32);

  /// Default fully rounded shape used by a floating sheet.
  static const floatingShape = RoundedRectangleBorder(
    borderRadius: BorderRadius.all(Radius.circular(52)),
  );

  /// Default vertical position of the handle inside a floating surface.
  static const floatingDragHandleTopInset = 8.0;

  /// Default floating drag-handle size.
  static const floatingDragHandleSize = Size(36, 5);
}

/// Stable keys exposed for integration and widget tests.
abstract final class FlutterTrayKeys {
  /// Default handle overlaid inside a standard sheet surface.
  static const standardDragHandle = ValueKey<String>(
    'animated-content-sheet-standard-drag-handle',
  );

  /// Padding that applies floating margins and follows keyboard insets.
  static const floatingRoutePadding = ValueKey<String>(
    'animated-content-sheet-floating-route-padding',
  );

  /// Material surface created for a floating sheet.
  static const floatingSurface = ValueKey<String>(
    'animated-content-sheet-floating-surface',
  );

  /// Default handle drawn inside a floating sheet.
  static const floatingDragHandle = ValueKey<String>(
    'animated-content-sheet-floating-drag-handle',
  );
}

/// A ready-made title and body layout for an [FlutterTray].
///
/// Use this for conventional sheet pages. Pass a custom widget directly to
/// [FlutterTray.child] when the package should not own page spacing or
/// title styling.
class FlutterTrayPage extends StatelessWidget {
  /// Creates an optionally titled, content-sized sheet page.
  const FlutterTrayPage({
    required this.child,
    this.title,
    this.padding = const EdgeInsets.fromLTRB(24, 32, 24, 24),
    this.titleSpacing = 16,
    this.titleStyle,
    this.crossAxisAlignment = CrossAxisAlignment.stretch,
    super.key,
  }) : assert(titleSpacing >= 0, 'titleSpacing must not be negative');

  /// Optional title displayed above [child].
  final Widget? title;

  /// Page content.
  final Widget child;

  /// Space around the title and content.
  final EdgeInsetsGeometry padding;

  /// Vertical space between [title] and [child].
  final double titleSpacing;

  /// Title text style. Defaults to the ambient `titleLarge` style.
  final TextStyle? titleStyle;

  /// Horizontal alignment for the title and content.
  final CrossAxisAlignment crossAxisAlignment;

  @override
  Widget build(BuildContext context) {
    final title = this.title;
    return Padding(
      padding: padding,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: crossAxisAlignment,
        children: [
          if (title != null) ...[
            Semantics(
              header: true,
              child: DefaultTextStyle.merge(
                style: titleStyle ?? Theme.of(context).textTheme.titleLarge,
                child: title,
              ),
            ),
            SizedBox(height: titleSpacing),
          ],
          child,
        ],
      ),
    );
  }
}

/// Adds conventional spacing around a stationary bottom action.
///
/// Supply this through
/// [FlutterTray.bottomActionWrapperBuilder]. The action remains
/// outside the moving page transition while the sheet changes content.
class FlutterTrayActionBar extends StatelessWidget {
  /// Creates a padded stationary action area.
  const FlutterTrayActionBar({
    required this.child,
    this.padding = const EdgeInsets.fromLTRB(24, 12, 24, 24),
    this.backgroundColor,
    super.key,
  });

  /// A button or custom group of actions.
  final Widget child;

  /// Space around [child].
  final EdgeInsetsGeometry padding;

  /// Optional color behind the action area.
  final Color? backgroundColor;

  @override
  Widget build(BuildContext context) {
    final content = Padding(padding: padding, child: child);
    final backgroundColor = this.backgroundColor;
    return backgroundColor == null
        ? content
        : ColoredBox(color: backgroundColor, child: content);
  }
}

/// Motion values used by [FlutterTray] and [FlutterTrayContentSwitcher].
@immutable
class FlutterTrayMotion {
  /// Creates a sheet motion specification.
  const FlutterTrayMotion({
    this.contentDuration = const Duration(milliseconds: 150),
    this.heightDuration = const Duration(milliseconds: 180),
    this.transitionCleanupDelay = const Duration(milliseconds: 200),
    this.curve = Curves.fastOutSlowIn,
    this.travel = 6,
    this.animateContentSizeChanges = true,
  }) : assert(travel >= 0, 'travel must not be negative');

  /// Duration of the incoming and outgoing content crossfade.
  final Duration contentDuration;

  /// Duration used when the sheet changes height.
  final Duration heightDuration;

  /// How long outgoing content remains available for transition cleanup.
  final Duration transitionCleanupDelay;

  /// Curve applied to content travel, opacity, and height.
  final Curve curve;

  /// Maximum vertical travel in logical pixels.
  final double travel;

  /// Whether descendant size changes animate without a
  /// [FlutterTrayContentSwitcher.stateKey] change.
  ///
  /// Keyed page changes always animate when motion is enabled.
  final bool animateContentSizeChanges;
}

/// Describes one logical page in a [FlutterTray].
@immutable
class FlutterTrayPageSpec {
  /// Creates a page specification.
  const FlutterTrayPageSpec({
    required this.builder,
    this.key,
    this.primaryActionBuilder,
    this.bottomActionBuilder,
    this.motion,
    this.actionVisibility = const FlutterTrayActionVisibility.always(),
  }) : assert(
         primaryActionBuilder == null || bottomActionBuilder == null,
         'Use primaryActionBuilder or bottomActionBuilder, not both',
       );

  /// Builds arbitrary page content.
  final WidgetBuilder builder;

  /// Logical identity used by the directional page transition.
  final LocalKey? key;

  /// Builds one stationary primary action.
  ///
  /// The returned widget is not required to be a Material button. It may be a
  /// custom brand control, Cupertino widget, gesture surface, or any other
  /// widget.
  final WidgetBuilder? primaryActionBuilder;

  /// Builds arbitrary stationary bottom content, including action groups.
  ///
  /// Prefer [primaryActionBuilder] when the page has one primary control.
  final WidgetBuilder? bottomActionBuilder;

  /// Optional motion override for transitions into this page.
  final FlutterTrayMotion? motion;

  /// Controls whether the page's stationary action occupies space.
  final FlutterTrayActionVisibility actionVisibility;

  WidgetBuilder? get _effectiveActionBuilder =>
      primaryActionBuilder ?? bottomActionBuilder;
}

/// Controls pages displayed inside an [FlutterTray].
class FlutterTrayController {
  /// Creates a tray controller.
  FlutterTrayController();

  void Function(FlutterTrayPageSpec page)? _push;
  bool Function()? _pop;
  bool Function()? _canPop;
  Future<void> Function(FlutterTrayDetent detent)? _animateToDetent;
  void Function(FlutterTrayDetent detent)? _jumpToDetent;
  FlutterTrayDetent? Function()? _currentDetent;

  /// Whether the mounted sheet has a page that can be popped.
  bool get canPop => _canPop?.call() ?? false;

  /// The selected detent, or null when detents are not configured.
  FlutterTrayDetent? get currentDetent => _currentDetent?.call();

  /// Whether this controller is attached to an interactive detent host.
  bool get hasDetents => _animateToDetent != null;

  /// Pushes a page inside the mounted sheet.
  ///
  /// [bottomActionBuilder] builds stationary action content outside the moving
  /// page. The sheet's [FlutterTray.bottomActionWrapperBuilder], if
  /// supplied, decorates that content.
  void push({
    required WidgetBuilder builder,
    WidgetBuilder? primaryActionBuilder,
    WidgetBuilder? bottomActionBuilder,
    LocalKey? key,
    FlutterTrayMotion? motion,
    FlutterTrayActionVisibility actionVisibility =
        const FlutterTrayActionVisibility.always(),
  }) {
    assert(
      primaryActionBuilder == null || bottomActionBuilder == null,
      'Use primaryActionBuilder or bottomActionBuilder, not both',
    );
    pushPage(
      FlutterTrayPageSpec(
        key: key,
        builder: builder,
        primaryActionBuilder: primaryActionBuilder,
        bottomActionBuilder: bottomActionBuilder,
        motion: motion,
        actionVisibility: actionVisibility,
      ),
    );
  }

  /// Pushes a fully configured [page].
  void pushPage(FlutterTrayPageSpec page) {
    final push = _push;
    if (push == null) {
      throw StateError('The Flutter tray is no longer mounted.');
    }
    push(page);
  }

  /// Pops the active in-sheet page.
  ///
  /// Returns false when the root page is already active or the sheet is not
  /// mounted.
  bool pop() => _pop?.call() ?? false;

  /// Animates the mounted floating sheet to [detent].
  Future<void> animateToDetent(FlutterTrayDetent detent) {
    final animate = _animateToDetent;
    if (animate == null) {
      throw StateError('The tray does not have interactive detents.');
    }
    return animate(detent);
  }

  /// Moves the mounted floating sheet to [detent] without settling motion.
  void jumpToDetent(FlutterTrayDetent detent) {
    final jump = _jumpToDetent;
    if (jump == null) {
      throw StateError('The tray does not have interactive detents.');
    }
    jump(detent);
  }
}

/// Bridges state owned by content into a sheet's stationary action area.
class FlutterTrayActionController extends ChangeNotifier {
  WidgetBuilder? _builder;
  Object? _attachmentToken;
  var _isDisposed = false;
  var _notificationPending = false;

  /// Attaches [builder] until the returned callback is invoked.
  ///
  /// Attachment tokens prevent an older content page from detaching a newer
  /// owner that reused the same controller.
  VoidCallback attach(WidgetBuilder builder) {
    if (_isDisposed) {
      throw StateError('The sheet action controller is disposed.');
    }
    final token = Object();
    _attachmentToken = token;
    _builder = builder;
    _notifyListenersSafely();

    var detached = false;
    return () {
      if (detached) return;
      detached = true;
      if (_isDisposed || !identical(_attachmentToken, token)) return;
      _attachmentToken = null;
      _builder = null;
      _notifyListenersSafely();
    };
  }

  /// Rebuilds the attached action without rebuilding the sheet's content.
  void refresh() {
    _notifyListenersSafely();
  }

  void _notifyListenersSafely() {
    if (_isDisposed || _notificationPending) return;
    if (SchedulerBinding.instance.schedulerPhase ==
        SchedulerPhase.persistentCallbacks) {
      _notificationPending = true;
      SchedulerBinding.instance.addPostFrameCallback((_) {
        _notificationPending = false;
        if (!_isDisposed) notifyListeners();
      });
      return;
    }
    notifyListeners();
  }

  /// Builds the currently attached action, or an empty box when detached.
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: this,
      builder: (context, _) {
        final builder = _builder;
        return builder == null ? const SizedBox.shrink() : builder(context);
      },
    );
  }

  @override
  void dispose() {
    _isDisposed = true;
    _notificationPending = false;
    _attachmentToken = null;
    _builder = null;
    super.dispose();
  }
}

/// A child-sized surface whose content and height animate together.
///
/// [child] can be any widget. Descendant size changes animate by default, and
/// pages pushed through [FlutterTray.of] crossfade directionally while
/// the sheet stays anchored to its bottom edge.
class FlutterTray extends StatefulWidget {
  /// Creates an animated, content-sized sheet.
  const FlutterTray({
    required this.child,
    this.controller,
    this.primaryActionBuilder,
    this.bottomActionBuilder,
    this.bottomActionWrapperBuilder,
    this.bottomActionVisibility = const FlutterTrayActionVisibility.always(),
    this.surfaceBuilder,
    this.backgroundColor,
    this.shape = const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
    ),
    this.clipBehavior = Clip.antiAlias,
    this.elevation = 0,
    this.motion = const FlutterTrayMotion(),
    this.useBottomSafeArea = true,
    this.pageSwitcherKey,
    this.pageSizeAnimatorKey,
    this.bottomActionKey,
    super.key,
  }) : assert(
         primaryActionBuilder == null || bottomActionBuilder == null,
         'Use primaryActionBuilder or bottomActionBuilder, not both',
       );

  /// Root sheet content. This can be any widget.
  final Widget child;

  /// Optional controller for in-sheet page navigation.
  final FlutterTrayController? controller;

  /// Builds one stationary primary action for the root page.
  ///
  /// This builder accepts any widget; the package never creates or requires a
  /// Material button.
  final WidgetBuilder? primaryActionBuilder;

  /// Builds stationary action content for the root page.
  final WidgetBuilder? bottomActionBuilder;

  /// Decorates stationary action content.
  final FlutterTrayActionWrapperBuilder? bottomActionWrapperBuilder;

  /// Controls whether the root stationary action occupies space.
  final FlutterTrayActionVisibility bottomActionVisibility;

  /// Replaces the default Material surface while retaining layout and motion.
  final FlutterTraySurfaceBuilder? surfaceBuilder;

  /// Default surface color when [surfaceBuilder] is not supplied.
  final Color? backgroundColor;

  /// Default surface shape when [surfaceBuilder] is not supplied.
  final ShapeBorder shape;

  /// Default surface clip behavior when [surfaceBuilder] is not supplied.
  final Clip clipBehavior;

  /// Default Material elevation when [surfaceBuilder] is not supplied.
  final double elevation;

  /// Motion values for content and height changes.
  final FlutterTrayMotion motion;

  /// Whether content avoids the operating system's bottom safe area.
  final bool useBottomSafeArea;

  /// Optional key for the internal page switcher.
  final Key? pageSwitcherKey;

  /// Optional key for the internal page height animator.
  final Key? pageSizeAnimatorKey;

  /// Optional key around the currently mounted stationary action.
  final Key? bottomActionKey;

  /// Returns the controller for the nearest mounted sheet.
  static FlutterTrayController of(BuildContext context) {
    final scope = context
        .dependOnInheritedWidgetOfExactType<_FlutterTrayScope>();
    assert(scope != null, 'No FlutterTray found in this context.');
    return scope!.controller;
  }

  @override
  State<FlutterTray> createState() => _FlutterTrayState();
}

enum _SheetHeightChange { grow, shrink, same }

/// Animates a keyed child change and the height occupied by that child.
class FlutterTrayContentSwitcher extends StatefulWidget {
  /// Creates an animated content switcher.
  const FlutterTrayContentSwitcher({
    required this.stateKey,
    required this.child,
    this.motion = const FlutterTrayMotion(),
    this.switcherKey,
    this.sizeAnimatorKey,
    super.key,
  });

  /// Key that identifies the current logical content state.
  final LocalKey stateKey;

  /// Current arbitrary child content.
  final Widget child;

  /// Motion values for content and height changes.
  final FlutterTrayMotion motion;

  /// Optional key for the internal [AnimatedSwitcher].
  final Key? switcherKey;

  /// Optional key for the internal [AnimatedSize].
  final Key? sizeAnimatorKey;

  @override
  State<FlutterTrayContentSwitcher> createState() =>
      _FlutterTrayContentSwitcherState();
}

class _FlutterTrayContentSwitcherState
    extends State<FlutterTrayContentSwitcher> {
  static const _inactiveHeightTransitionDuration = Duration(microseconds: 1);
  static const _heightComparisonEpsilon = 0.5;

  final Map<LocalKey, double> _childHeights = <LocalKey, double>{};
  _SheetHeightChange _heightChange = _SheetHeightChange.same;
  double? _transitionFromHeight;
  var _isTransitionActive = false;
  Timer? _transitionTimer;

  @override
  void didUpdateWidget(FlutterTrayContentSwitcher oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.stateKey == widget.stateKey) return;

    _transitionFromHeight = _childHeights[oldWidget.stateKey];
    _heightChange = _compareHeights(
      _transitionFromHeight,
      _childHeights[widget.stateKey],
    );
    _isTransitionActive = !MediaQuery.disableAnimationsOf(context);
    _scheduleTransitionEnd();
  }

  @override
  void dispose() {
    _transitionTimer?.cancel();
    super.dispose();
  }

  void _scheduleTransitionEnd() {
    _transitionTimer?.cancel();
    if (!_isTransitionActive) return;
    _transitionTimer = Timer(widget.motion.transitionCleanupDelay, () {
      if (!mounted) return;
      setState(() {
        _isTransitionActive = false;
        _transitionFromHeight = null;
      });
    });
  }

  _SheetHeightChange _compareHeights(double? fromHeight, double? toHeight) {
    if (fromHeight == null || toHeight == null) {
      return _SheetHeightChange.same;
    }
    final delta = toHeight - fromHeight;
    if (delta.abs() <= _heightComparisonEpsilon) {
      return _SheetHeightChange.same;
    }
    return delta > 0 ? _SheetHeightChange.grow : _SheetHeightChange.shrink;
  }

  void _handleChildSize(LocalKey stateKey, Size size) {
    if (!mounted) return;
    _childHeights[stateKey] = size.height;
    if (!_isTransitionActive || widget.stateKey != stateKey) return;

    final measuredChange = _compareHeights(_transitionFromHeight, size.height);
    if (measuredChange == _heightChange) return;
    setState(() => _heightChange = measuredChange);
  }

  Widget _buildTransition(Widget child, Animation<double> animation) {
    final isIncoming = child.key == widget.stateKey;
    final movingForward = _heightChange != _SheetHeightChange.shrink;
    return _buildDirectionalTransition(
      child: child,
      animation: animation,
      incoming: isIncoming,
      movingForward: movingForward,
      distance: _heightChange == _SheetHeightChange.same
          ? 0
          : widget.motion.travel,
      curve: widget.motion.curve,
    );
  }

  Widget _buildLayout(Widget? currentChild, List<Widget> previousChildren) {
    final children = <Widget>[];
    if (previousChildren.isNotEmpty) {
      final outgoing = IgnorePointer(
        child: ExcludeSemantics(
          child: ExcludeFocus(
            child: HeroMode(
              enabled: false,
              child: TickerMode(enabled: false, child: previousChildren.last),
            ),
          ),
        ),
      );
      final outgoingHeight = _transitionFromHeight;
      children.add(
        outgoingHeight == null
            ? Positioned.fill(
                child: OverflowBox(
                  alignment: Alignment.bottomCenter,
                  minHeight: 0,
                  maxHeight: double.infinity,
                  child: outgoing,
                ),
              )
            : Positioned(
                left: 0,
                right: 0,
                bottom: 0,
                height: outgoingHeight,
                child: outgoing,
              ),
      );
    }
    if (currentChild != null) children.add(currentChild);
    if (children.isEmpty) return const SizedBox.shrink();
    return Stack(
      alignment: Alignment.bottomCenter,
      clipBehavior: Clip.none,
      children: children,
    );
  }

  @override
  Widget build(BuildContext context) {
    final disableAnimations = MediaQuery.disableAnimationsOf(context);
    final stateKey = widget.stateKey;
    final contentDuration = disableAnimations
        ? Duration.zero
        : widget.motion.contentDuration;
    final switcher = AnimatedSwitcher(
      key: widget.switcherKey,
      duration: contentDuration,
      reverseDuration: contentDuration,
      transitionBuilder: (child, animation) =>
          disableAnimations ? child : _buildTransition(child, animation),
      layoutBuilder: _buildLayout,
      child: _ContentSizeReporter(
        key: stateKey,
        onSizeChanged: (size) => _handleChildSize(stateKey, size),
        child: widget.child,
      ),
    );

    if (disableAnimations) return switcher;
    return AnimatedSize(
      key: widget.sizeAnimatorKey,
      duration: _isTransitionActive || widget.motion.animateContentSizeChanges
          ? widget.motion.heightDuration
          : _inactiveHeightTransitionDuration,
      reverseDuration:
          _isTransitionActive || widget.motion.animateContentSizeChanges
          ? widget.motion.heightDuration
          : _inactiveHeightTransitionDuration,
      alignment: Alignment.bottomCenter,
      curve: widget.motion.curve,
      child: switcher,
    );
  }
}

class _SheetPageEntry {
  const _SheetPageEntry({required this.key, required this.spec});

  final LocalKey key;
  final FlutterTrayPageSpec spec;
}

class _FlutterTrayState extends State<FlutterTray> {
  static const _bottomActionPresentStateKey = ValueKey<String>(
    'animated-content-sheet-bottom-action-present',
  );
  static const _bottomActionAbsentStateKey = ValueKey<String>(
    'animated-content-sheet-bottom-action-absent',
  );

  late FlutterTrayController _controller;
  late final List<_SheetPageEntry> _pages;
  var _nextPageId = 0;

  @override
  void initState() {
    super.initState();
    _controller = widget.controller ?? FlutterTrayController();
    _pages = <_SheetPageEntry>[
      _SheetPageEntry(
        key: const ValueKey('animated-content-sheet-root-page'),
        spec: FlutterTrayPageSpec(builder: (_) => widget.child),
      ),
    ];
    _attachController();
  }

  @override
  void didUpdateWidget(FlutterTray oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.controller == widget.controller) return;
    _detachController();
    _controller = widget.controller ?? FlutterTrayController();
    _attachController();
  }

  @override
  void dispose() {
    _detachController();
    super.dispose();
  }

  void _attachController() {
    _controller
      .._push = _push
      .._pop = _pop
      .._canPop = () => _pages.length > 1;
  }

  void _detachController() {
    _controller
      .._push = null
      .._pop = null
      .._canPop = null;
  }

  void _push(FlutterTrayPageSpec spec) {
    final pageKey =
        spec.key ?? ValueKey('animated-content-sheet-page-${_nextPageId + 1}');
    setState(() {
      _nextPageId += 1;
      _pages.add(_SheetPageEntry(key: pageKey, spec: spec));
    });
  }

  bool _pop() {
    if (_pages.length == 1) return false;
    setState(() => _pages.removeLast());
    return true;
  }

  @override
  Widget build(BuildContext context) {
    final activePage = _pages.last;
    final activeSpec = activePage.spec;
    final activeBottomActionBuilder = _pages.length == 1
        ? widget.primaryActionBuilder ?? widget.bottomActionBuilder
        : activeSpec._effectiveActionBuilder;
    final activeActionVisibility = _pages.length == 1
        ? widget.bottomActionVisibility
        : activeSpec.actionVisibility;
    final activeMotion = activeSpec.motion ?? widget.motion;
    final sheetPage = FlutterTrayContentSwitcher(
      stateKey: activePage.key,
      motion: activeMotion,
      switcherKey: widget.pageSwitcherKey,
      sizeAnimatorKey: widget.pageSizeAnimatorKey,
      child: Builder(builder: activeSpec.builder),
    );
    final sheetBottomAction = FlutterTrayContentSwitcher(
      stateKey: activeBottomActionBuilder == null
          ? _bottomActionAbsentStateKey
          : _bottomActionPresentStateKey,
      motion: activeMotion,
      child: activeBottomActionBuilder == null
          ? const SizedBox.shrink()
          : KeyedSubtree(
              key: widget.bottomActionKey,
              child: Builder(
                builder: (context) {
                  final action = Builder(builder: activeBottomActionBuilder);
                  final wrapper = widget.bottomActionWrapperBuilder;
                  final wrappedAction = wrapper == null
                      ? action
                      : wrapper(context, action);
                  return FlutterTrayActionVisibilityRegion(
                    visibility: activeActionVisibility,
                    keyboardVisible:
                        _FlutterTrayKeyboardInset.maybeOf(context) > 0 ||
                        MediaQuery.viewInsetsOf(context).bottom > 0,
                    duration: activeMotion.heightDuration,
                    curve: activeMotion.curve,
                    child: wrappedAction,
                  );
                },
              ),
            ),
    );
    final content = _FlutterTrayScope(
      controller: _controller,
      child: _FlutterTrayPageLayout(
        body: sheetPage,
        bottomAction: sheetBottomAction,
      ),
    );
    final safeContent = widget.useBottomSafeArea
        ? SafeArea(top: false, child: content)
        : content;
    final surfaceBuilder = widget.surfaceBuilder;
    if (surfaceBuilder != null) {
      return surfaceBuilder(context, safeContent);
    }

    final surfaceColor =
        widget.backgroundColor ??
        Theme.of(context).bottomSheetTheme.backgroundColor ??
        Theme.of(context).colorScheme.surface;
    return SizedBox(
      width: double.infinity,
      child: Material(
        color: surfaceColor,
        elevation: widget.elevation,
        shape: widget.shape,
        clipBehavior: widget.clipBehavior,
        child: safeContent,
      ),
    );
  }
}

/// Shows a [FlutterTray] using Flutter's modal bottom-sheet route.
///
/// With [FlutterTrayPresentation.standard], Flutter's route owns the
/// Material surface while the package overlays its drag handle without
/// reserving space above the child. With
/// [FlutterTrayPresentation.floating], the package insets a fully
/// rounded surface and keeps it above the keyboard. In both modes, the child
/// sheet owns content and height transitions. Set [barrierBlurSigma] above zero
/// to opt into blurring the route behind the tray.
Future<T?> showFlutterTray<T>({
  required BuildContext context,
  WidgetBuilder? builder,
  FlutterTrayPageSpec? page,
  FlutterTrayController? controller,
  WidgetBuilder? primaryActionBuilder,
  WidgetBuilder? bottomActionBuilder,
  FlutterTrayActionWrapperBuilder? bottomActionWrapperBuilder,
  FlutterTrayActionVisibility bottomActionVisibility =
      const FlutterTrayActionVisibility.always(),
  FlutterTrayMotion motion = const FlutterTrayMotion(),
  FlutterTrayPresentation presentation = FlutterTrayPresentation.standard,
  FlutterTrayDismissPolicy dismissPolicy = const FlutterTrayDismissPolicy(),
  FlutterTrayKeyboardDismissBehavior keyboardDismissBehavior =
      const FlutterTrayKeyboardDismissBehavior.manual(),
  FlutterTrayDetentConfiguration? detents,
  bool isDismissible = true,
  bool enableDrag = true,
  bool useRootNavigator = false,
  bool useSafeArea = true,
  bool? useBottomSafeArea,
  bool isScrollControlled = true,
  bool showDragHandle = true,
  WidgetBuilder? floatingDragHandleBuilder,
  double floatingDragHandleTopInset =
      FlutterTrayDefaults.floatingDragHandleTopInset,
  EdgeInsetsGeometry floatingMargin = FlutterTrayDefaults.floatingMargin,
  EdgeInsetsGeometry floatingKeyboardMargin =
      FlutterTrayDefaults.floatingKeyboardMargin,
  Color? backgroundColor,
  Color? barrierColor,
  double barrierBlurSigma = FlutterTrayDefaults.barrierBlurSigma,
  ShapeBorder? shape,
  Clip clipBehavior = Clip.antiAlias,
  double elevation = 0,
  BoxConstraints? constraints,
  AnimationStyle? sheetAnimationStyle,
}) {
  assert(
    (builder == null) != (page == null),
    'Provide exactly one of builder or page',
  );
  assert(
    floatingDragHandleTopInset >= 0,
    'floatingDragHandleTopInset must not be negative',
  );
  assert(barrierBlurSigma >= 0, 'barrierBlurSigma must not be negative');
  assert(
    page == null ||
        (primaryActionBuilder == null && bottomActionBuilder == null),
    'A page owns its primary and bottom action builders',
  );
  final resolvedPrimaryActionBuilder =
      page?.primaryActionBuilder ?? primaryActionBuilder;
  final resolvedBottomActionBuilder =
      page?.bottomActionBuilder ?? bottomActionBuilder;
  assert(
    resolvedPrimaryActionBuilder == null || resolvedBottomActionBuilder == null,
    'Use primaryActionBuilder or bottomActionBuilder, not both',
  );
  final resolvedBuilder = page?.builder ?? builder!;
  final resolvedMotion = page?.motion ?? motion;
  final resolvedActionVisibility =
      page?.actionVisibility ?? bottomActionVisibility;
  final isFloating = presentation == FlutterTrayPresentation.floating;
  assert(
    detents == null || isFloating,
    'Interactive detents require the floating presentation',
  );
  final disableAnimations = MediaQuery.disableAnimationsOf(context);
  final resolvedAnimationStyle = disableAnimations
      ? AnimationStyle.noAnimation
      : sheetAnimationStyle ??
            (isFloating
                ? const AnimationStyle(
                    duration: Duration(milliseconds: 280),
                    reverseDuration: Duration(milliseconds: 220),
                  )
                : null);
  final resolvedShape = isFloating
      ? shape ?? FlutterTrayDefaults.floatingShape
      : shape;

  final navigator = Navigator.of(context, rootNavigator: useRootNavigator);
  final localizations = MaterialLocalizations.of(context);
  return navigator.push(
    _FlutterTrayModalBottomSheetRoute<T>(
      barrierFilter: barrierBlurSigma == 0
          ? null
          : ui.ImageFilter.blur(
              sigmaX: barrierBlurSigma,
              sigmaY: barrierBlurSigma,
            ),
      capturedThemes: InheritedTheme.capture(
        from: context,
        to: navigator.context,
      ),
      barrierLabel: localizations.scrimLabel,
      barrierOnTapHint: localizations.scrimOnTapHint(
        localizations.bottomSheetLabel,
      ),
      useSafeArea: useSafeArea,
      isScrollControlled: isScrollControlled,
      isDismissible: isDismissible && dismissPolicy.barrierDismissible,
      enableDrag:
          detents == null && enableDrag && dismissPolicy.swipeDismissible,
      showDragHandle: false,
      elevation: isFloating ? 0 : elevation,
      clipBehavior: isFloating ? Clip.none : clipBehavior,
      backgroundColor: isFloating ? Colors.transparent : backgroundColor,
      modalBarrierColor:
          barrierColor ??
          (isFloating
              ? Colors.black.withValues(alpha: 0.32)
              : Theme.of(context).bottomSheetTheme.modalBarrierColor),
      shape: isFloating ? null : resolvedShape,
      constraints: constraints,
      sheetAnimationStyle: resolvedAnimationStyle,
      builder: (routeContext) {
        final routeBody = _FlutterTrayRouteBody(
          builder: resolvedBuilder,
          controller: controller,
          primaryActionBuilder: resolvedPrimaryActionBuilder,
          bottomActionBuilder: resolvedBottomActionBuilder,
          bottomActionWrapperBuilder: bottomActionWrapperBuilder,
          bottomActionVisibility: resolvedActionVisibility,
          motion: resolvedMotion,
          presentation: presentation,
          keyboardDismissBehavior: keyboardDismissBehavior,
          detents: detents,
          useBottomSafeArea: useBottomSafeArea ?? !isFloating,
          showDragHandle: showDragHandle,
          floatingDragHandleBuilder: floatingDragHandleBuilder,
          floatingDragHandleTopInset: floatingDragHandleTopInset,
          floatingMargin: floatingMargin,
          floatingKeyboardMargin: floatingKeyboardMargin,
          backgroundColor: backgroundColor,
          shape: resolvedShape,
          clipBehavior: clipBehavior,
          elevation: elevation,
        );
        final onDismissAttempt = dismissPolicy.onDismissAttempt;
        return onDismissAttempt == null
            ? routeBody
            : _FlutterTrayDismissScope<T>(
                onDismissAttempt: onDismissAttempt,
                child: routeBody,
              );
      },
    ),
  );
}

class _FlutterTrayModalBottomSheetRoute<T> extends ModalBottomSheetRoute<T> {
  _FlutterTrayModalBottomSheetRoute({
    required this.barrierFilter,
    required super.builder,
    required super.isScrollControlled,
    super.capturedThemes,
    super.barrierLabel,
    super.barrierOnTapHint,
    super.backgroundColor,
    super.elevation,
    super.shape,
    super.clipBehavior,
    super.constraints,
    super.modalBarrierColor,
    super.isDismissible,
    super.enableDrag,
    super.showDragHandle,
    super.settings,
    super.requestFocus,
    super.anchorPoint,
    super.useSafeArea,
    super.sheetAnimationStyle,
  });

  final ui.ImageFilter? barrierFilter;

  @override
  ui.ImageFilter? get filter => barrierFilter;
}

class _FlutterTrayRouteBody extends StatefulWidget {
  const _FlutterTrayRouteBody({
    required this.builder,
    required this.motion,
    required this.presentation,
    required this.keyboardDismissBehavior,
    required this.useBottomSafeArea,
    required this.showDragHandle,
    required this.bottomActionVisibility,
    required this.floatingDragHandleTopInset,
    required this.floatingMargin,
    required this.floatingKeyboardMargin,
    required this.clipBehavior,
    required this.elevation,
    this.controller,
    this.primaryActionBuilder,
    this.bottomActionBuilder,
    this.bottomActionWrapperBuilder,
    this.detents,
    this.floatingDragHandleBuilder,
    this.backgroundColor,
    this.shape,
  });

  final WidgetBuilder builder;
  final FlutterTrayController? controller;
  final WidgetBuilder? primaryActionBuilder;
  final WidgetBuilder? bottomActionBuilder;
  final FlutterTrayActionWrapperBuilder? bottomActionWrapperBuilder;
  final FlutterTrayActionVisibility bottomActionVisibility;
  final FlutterTrayMotion motion;
  final FlutterTrayPresentation presentation;
  final FlutterTrayKeyboardDismissBehavior keyboardDismissBehavior;
  final FlutterTrayDetentConfiguration? detents;
  final bool useBottomSafeArea;
  final bool showDragHandle;
  final WidgetBuilder? floatingDragHandleBuilder;
  final double floatingDragHandleTopInset;
  final EdgeInsetsGeometry floatingMargin;
  final EdgeInsetsGeometry floatingKeyboardMargin;
  final Color? backgroundColor;
  final ShapeBorder? shape;
  final Clip clipBehavior;
  final double elevation;

  @override
  State<_FlutterTrayRouteBody> createState() => _FlutterTrayRouteBodyState();
}

class _FlutterTrayRouteBodyState extends State<_FlutterTrayRouteBody> {
  late FlutterTrayController _controller;
  late Widget _sheet;

  @override
  void initState() {
    super.initState();
    _controller = widget.controller ?? FlutterTrayController();
    _sheet = _buildSheet();
  }

  @override
  void didUpdateWidget(_FlutterTrayRouteBody oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.controller != widget.controller) {
      _controller = widget.controller ?? FlutterTrayController();
    }
    if (oldWidget.builder != widget.builder ||
        oldWidget.controller != widget.controller ||
        oldWidget.primaryActionBuilder != widget.primaryActionBuilder ||
        oldWidget.bottomActionBuilder != widget.bottomActionBuilder ||
        oldWidget.bottomActionWrapperBuilder !=
            widget.bottomActionWrapperBuilder ||
        oldWidget.motion != widget.motion ||
        oldWidget.presentation != widget.presentation ||
        oldWidget.keyboardDismissBehavior != widget.keyboardDismissBehavior ||
        oldWidget.detents != widget.detents ||
        oldWidget.bottomActionVisibility != widget.bottomActionVisibility ||
        oldWidget.useBottomSafeArea != widget.useBottomSafeArea ||
        oldWidget.showDragHandle != widget.showDragHandle ||
        oldWidget.floatingDragHandleBuilder !=
            widget.floatingDragHandleBuilder ||
        oldWidget.floatingDragHandleTopInset !=
            widget.floatingDragHandleTopInset ||
        oldWidget.floatingMargin != widget.floatingMargin ||
        oldWidget.floatingKeyboardMargin != widget.floatingKeyboardMargin ||
        oldWidget.backgroundColor != widget.backgroundColor ||
        oldWidget.shape != widget.shape ||
        oldWidget.clipBehavior != widget.clipBehavior ||
        oldWidget.elevation != widget.elevation) {
      _sheet = _buildSheet();
    }
  }

  Widget _buildSheet() {
    final isFloating = widget.presentation == FlutterTrayPresentation.floating;
    return FlutterTray(
      controller: _controller,
      primaryActionBuilder: widget.primaryActionBuilder,
      bottomActionBuilder: widget.bottomActionBuilder,
      bottomActionWrapperBuilder: widget.bottomActionWrapperBuilder,
      bottomActionVisibility: widget.bottomActionVisibility,
      surfaceBuilder: isFloating
          ? _buildFloatingSurface
          : _buildStandardSurface,
      backgroundColor: widget.backgroundColor,
      shape: widget.shape ?? FlutterTrayDefaults.floatingShape,
      clipBehavior: widget.clipBehavior,
      elevation: widget.elevation,
      motion: widget.motion,
      useBottomSafeArea: widget.useBottomSafeArea,
      child: FlutterTrayKeyboardDismissible(
        behavior: widget.keyboardDismissBehavior,
        child: Builder(builder: widget.builder),
      ),
    );
  }

  Widget _buildStandardSurface(BuildContext context, Widget child) {
    return Stack(
      alignment: Alignment.topCenter,
      children: [
        child,
        if (widget.showDragHandle)
          const Positioned(
            top: FlutterTrayDefaults.standardDragHandleTopInset,
            child: IgnorePointer(
              child: ExcludeSemantics(child: _DefaultStandardDragHandle()),
            ),
          ),
      ],
    );
  }

  Widget _buildFloatingSurface(BuildContext context, Widget child) {
    final surfaceColor =
        widget.backgroundColor ??
        Theme.of(context).bottomSheetTheme.backgroundColor ??
        Theme.of(context).colorScheme.surface;
    final handleBuilder = widget.floatingDragHandleBuilder;
    final detentScope = _FlutterTrayDetentDragScope.maybeOf(context);
    var handle =
        handleBuilder?.call(context) ?? const _DefaultFloatingDragHandle();
    handle = FlutterTrayKeyboardDismissRegion(
      behavior: widget.keyboardDismissBehavior,
      child: handle,
    );
    if (detentScope != null && widget.detents?.dragEnabled == true) {
      handle = GestureDetector(
        behavior: HitTestBehavior.opaque,
        onVerticalDragStart: detentScope.onDragStart,
        onVerticalDragUpdate: detentScope.onDragUpdate,
        onVerticalDragEnd: detentScope.onDragEnd,
        child: handle,
      );
    }
    return SizedBox(
      width: double.infinity,
      child: Material(
        key: FlutterTrayKeys.floatingSurface,
        color: surfaceColor,
        elevation: widget.elevation,
        shape: widget.shape ?? FlutterTrayDefaults.floatingShape,
        clipBehavior: widget.clipBehavior,
        child: Stack(
          alignment: Alignment.topCenter,
          children: [
            child,
            if (widget.showDragHandle)
              Positioned(
                top: widget.floatingDragHandleTopInset,
                child: ExcludeSemantics(child: handle),
              ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final mediaQuery = MediaQuery.of(context);
    final contentMediaQuery = mediaQuery.copyWith(
      viewInsets: mediaQuery.viewInsets.copyWith(bottom: 0),
    );
    final isFloating = widget.presentation == FlutterTrayPresentation.floating;
    final routeMargin = mediaQuery.viewInsets.bottom > 0
        ? widget.floatingKeyboardMargin
        : widget.floatingMargin;
    final keyboardInset = EdgeInsets.only(
      bottom: mediaQuery.viewInsets.bottom,
    );
    Widget content = _FlutterTrayKeyboardInset(
      inset: mediaQuery.viewInsets.bottom,
      child: MediaQuery(data: contentMediaQuery, child: _sheet),
    );
    final detents = widget.detents;
    if (detents != null) {
      content = _FlutterTrayDetentHost(
        controller: _controller,
        configuration: detents,
        child: content,
      );
    }
    return Padding(
      key: isFloating ? FlutterTrayKeys.floatingRoutePadding : null,
      padding: isFloating ? routeMargin.add(keyboardInset) : keyboardInset,
      child: content,
    );
  }
}

class _FlutterTrayDismissScope<T> extends StatefulWidget {
  const _FlutterTrayDismissScope({
    required this.onDismissAttempt,
    required this.child,
  });

  final FlutterTrayDismissAttemptCallback onDismissAttempt;
  final Widget child;

  @override
  State<_FlutterTrayDismissScope<T>> createState() =>
      _FlutterTrayDismissScopeState<T>();
}

class _FlutterTrayDismissScopeState<T>
    extends State<_FlutterTrayDismissScope<T>> {
  var _allowNextPop = false;
  var _isCheckingDismissal = false;

  void _onPopInvoked(bool didPop, T? result) {
    unawaited(_handlePopAttempt(didPop, result));
  }

  Future<void> _handlePopAttempt(bool didPop, T? result) async {
    if (didPop || _allowNextPop || _isCheckingDismissal) return;
    _isCheckingDismissal = true;
    final bool shouldDismiss;
    try {
      shouldDismiss = await widget.onDismissAttempt(context);
    } finally {
      if (mounted) _isCheckingDismissal = false;
    }
    if (!mounted) return;
    if (!shouldDismiss) return;

    setState(() => _allowNextPop = true);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) Navigator.of(context).pop(result);
    });
  }

  @override
  Widget build(BuildContext context) {
    return PopScope<T>(
      canPop: _allowNextPop,
      onPopInvokedWithResult: _onPopInvoked,
      child: widget.child,
    );
  }
}

class _FlutterTrayKeyboardInset extends InheritedWidget {
  const _FlutterTrayKeyboardInset({
    required this.inset,
    required super.child,
  });

  final double inset;

  static double maybeOf(BuildContext context) {
    return context
            .dependOnInheritedWidgetOfExactType<_FlutterTrayKeyboardInset>()
            ?.inset ??
        0;
  }

  @override
  bool updateShouldNotify(_FlutterTrayKeyboardInset oldWidget) =>
      inset != oldWidget.inset;
}

class _FlutterTrayDetentDragScope extends InheritedWidget {
  const _FlutterTrayDetentDragScope({
    required this.onDragStart,
    required this.onDragUpdate,
    required this.onDragEnd,
    required super.child,
  });

  final GestureDragStartCallback onDragStart;
  final GestureDragUpdateCallback onDragUpdate;
  final GestureDragEndCallback onDragEnd;

  static _FlutterTrayDetentDragScope? maybeOf(BuildContext context) {
    return context
        .dependOnInheritedWidgetOfExactType<_FlutterTrayDetentDragScope>();
  }

  @override
  bool updateShouldNotify(_FlutterTrayDetentDragScope oldWidget) =>
      onDragStart != oldWidget.onDragStart ||
      onDragUpdate != oldWidget.onDragUpdate ||
      onDragEnd != oldWidget.onDragEnd;
}

class _FlutterTrayDetentHost extends StatefulWidget {
  const _FlutterTrayDetentHost({
    required this.controller,
    required this.configuration,
    required this.child,
  });

  final FlutterTrayController controller;
  final FlutterTrayDetentConfiguration configuration;
  final Widget child;

  @override
  State<_FlutterTrayDetentHost> createState() => _FlutterTrayDetentHostState();
}

class _FlutterTrayDetentHostState extends State<_FlutterTrayDetentHost> {
  static const _inactiveDuration = Duration(microseconds: 1);

  final GlobalKey _hostKey = GlobalKey();
  late final Future<void> Function(FlutterTrayDetent) _animateController =
      _animateToDetent;
  late final void Function(FlutterTrayDetent) _jumpController = _jumpToDetent;
  late final FlutterTrayDetent? Function() _currentController =
      _getCurrentDetent;

  late FlutterTrayDetent _selectedDetent;
  FlutterTrayDetentLayout? _layout;
  double? _contentExtent;
  double? _dragExtent;
  var _skipNextAnimation = false;

  @override
  void initState() {
    super.initState();
    _selectedDetent = widget.configuration.initialDetent;
    _attachController(widget.controller);
  }

  @override
  void didUpdateWidget(_FlutterTrayDetentHost oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.controller != widget.controller) {
      _detachController(oldWidget.controller);
      _attachController(widget.controller);
    }
    if (oldWidget.configuration != widget.configuration) {
      _selectedDetent = widget.configuration.initialDetent;
      _dragExtent = null;
    }
  }

  @override
  void dispose() {
    _detachController(widget.controller);
    super.dispose();
  }

  void _attachController(FlutterTrayController controller) {
    controller
      .._animateToDetent = _animateController
      .._jumpToDetent = _jumpController
      .._currentDetent = _currentController;
  }

  void _detachController(FlutterTrayController controller) {
    if (identical(controller._animateToDetent, _animateController)) {
      controller._animateToDetent = null;
    }
    if (identical(controller._jumpToDetent, _jumpController)) {
      controller._jumpToDetent = null;
    }
    if (identical(controller._currentDetent, _currentController)) {
      controller._currentDetent = null;
    }
  }

  bool get _usesNaturalContentHeight =>
      _selectedDetent is FlutterTrayContentDetent &&
      (_selectedDetent as FlutterTrayContentDetent).fraction == 1 &&
      _dragExtent == null;

  FlutterTrayDetent _getCurrentDetent() => _selectedDetent;

  void _handleContentSize(Size size) {
    final isFirstMeasurement = _contentExtent == null;
    if (isFirstMeasurement || _usesNaturalContentHeight) {
      final nextExtent = size.height;
      if (_contentExtent != nextExtent && mounted) {
        setState(() => _contentExtent = nextExtent);
      }
    }
  }

  double _currentRenderedExtent(
    FlutterTrayDetentLayout layout,
  ) {
    final renderObject = _hostKey.currentContext?.findRenderObject();
    if (renderObject is RenderBox && renderObject.hasSize) {
      return layout.clampExtent(renderObject.size.height);
    }
    return _selectedDetent.resolve(layout);
  }

  void _handleDragStart(DragStartDetails details) {
    final layout = _layout;
    if (layout == null) return;
    setState(() => _dragExtent = _currentRenderedExtent(layout));
  }

  void _handleDragUpdate(DragUpdateDetails details) {
    final layout = _layout;
    final currentExtent = _dragExtent;
    if (layout == null || currentExtent == null) return;
    final boundaries = widget.configuration.snapGrid.boundaries(layout);
    final minimum = boundaries.minimum.resolve(layout);
    final maximum = boundaries.maximum.resolve(layout);
    final nextExtent = (currentExtent - (details.primaryDelta ?? 0)).clamp(
      minimum,
      maximum,
    );
    setState(() => _dragExtent = nextExtent);
  }

  void _handleDragEnd(DragEndDetails details) {
    final layout = _layout;
    final extent = _dragExtent;
    if (layout == null || extent == null) return;
    final extentVelocity = -(details.primaryVelocity ?? 0);
    final selected = widget.configuration.snapGrid.selectDetent(
      layout,
      extent,
      extentVelocity,
    );
    setState(() {
      _selectedDetent = selected;
      _dragExtent = null;
    });
  }

  Future<void> _animateToDetent(
    FlutterTrayDetent detent,
  ) async {
    if (!mounted) return;
    setState(() {
      _selectedDetent = detent;
      _dragExtent = null;
    });
    final disableAnimations = MediaQuery.disableAnimationsOf(context);
    if (!disableAnimations) {
      await Future<void>.delayed(widget.configuration.animationDuration);
    }
  }

  void _jumpToDetent(FlutterTrayDetent detent) {
    if (!mounted) return;
    _skipNextAnimation = true;
    setState(() {
      _selectedDetent = detent;
      _dragExtent = null;
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _skipNextAnimation = false;
    });
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final mediaQuery = MediaQuery.of(context);
        final viewportExtent = constraints.maxHeight.isFinite
            ? constraints.maxHeight
            : mediaQuery.size.height;
        final contentExtent = _contentExtent;
        final layout = FlutterTrayDetentLayout(
          viewportExtent: viewportExtent,
          contentExtent: contentExtent ?? 0,
        );
        _layout = layout;

        final resolvedExtent = contentExtent == null
            ? null
            : _dragExtent ??
                  (_usesNaturalContentHeight
                      ? null
                      : _selectedDetent.resolve(layout));
        final disableAnimations = MediaQuery.disableAnimationsOf(context);
        final duration =
            disableAnimations || _skipNextAnimation || _dragExtent != null
            ? _inactiveDuration
            : widget.configuration.animationDuration;
        final constrainedChild = resolvedExtent == null
            ? widget.child
            : SizedBox(
                width: double.infinity,
                height: resolvedExtent,
                child: widget.child,
              );
        final measuredChild = _ContentSizeReporter(
          onSizeChanged: _handleContentSize,
          child: constrainedChild,
        );
        return _FlutterTrayDetentDragScope(
          onDragStart: _handleDragStart,
          onDragUpdate: _handleDragUpdate,
          onDragEnd: _handleDragEnd,
          child: AnimatedSize(
            key: _hostKey,
            alignment: Alignment.bottomCenter,
            duration: duration,
            reverseDuration: duration,
            curve: widget.configuration.animationCurve,
            child: measuredChild,
          ),
        );
      },
    );
  }
}

class _DefaultFloatingDragHandle extends StatelessWidget {
  const _DefaultFloatingDragHandle();

  @override
  Widget build(BuildContext context) {
    return SizedBox.fromSize(
      key: FlutterTrayKeys.floatingDragHandle,
      size: FlutterTrayDefaults.floatingDragHandleSize,
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: Theme.of(
            context,
          ).colorScheme.onSurface.withValues(alpha: 0.18),
          borderRadius: BorderRadius.circular(999),
        ),
      ),
    );
  }
}

class _DefaultStandardDragHandle extends StatelessWidget {
  const _DefaultStandardDragHandle();

  @override
  Widget build(BuildContext context) {
    return SizedBox.fromSize(
      key: FlutterTrayKeys.standardDragHandle,
      size: FlutterTrayDefaults.standardDragHandleSize,
      child: DecoratedBox(
        decoration: BoxDecoration(
          color:
              Theme.of(context).bottomSheetTheme.dragHandleColor ??
              Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.18),
          borderRadius: BorderRadius.circular(999),
        ),
      ),
    );
  }
}

/// Gives the body its natural height in a shrink-wrapped sheet while reserving
/// the action's measured height before expanding body content in a tight sheet.
class _FlutterTrayPageLayout extends StatelessWidget {
  const _FlutterTrayPageLayout({
    required this.body,
    required this.bottomAction,
  });

  final Widget body;
  final Widget bottomAction;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        if (!constraints.hasBoundedHeight) {
          return Column(
            mainAxisSize: MainAxisSize.min,
            children: [body, bottomAction],
          );
        }

        final hasTightHeight = constraints.minHeight == constraints.maxHeight;
        return Column(
          mainAxisSize: hasTightHeight ? MainAxisSize.max : MainAxisSize.min,
          children: [
            Flexible(
              fit: hasTightHeight ? FlexFit.tight : FlexFit.loose,
              child: body,
            ),
            bottomAction,
          ],
        );
      },
    );
  }
}

class _ContentSizeReporter extends SingleChildRenderObjectWidget {
  const _ContentSizeReporter({
    required this.onSizeChanged,
    required super.child,
    super.key,
  });

  final ValueChanged<Size> onSizeChanged;

  @override
  RenderObject createRenderObject(BuildContext context) =>
      _RenderContentSizeReporter(onSizeChanged);

  @override
  void updateRenderObject(
    BuildContext context,
    _RenderContentSizeReporter renderObject,
  ) {
    renderObject.onSizeChanged = onSizeChanged;
  }
}

class _RenderContentSizeReporter extends RenderProxyBox {
  _RenderContentSizeReporter(this.onSizeChanged);

  ValueChanged<Size> onSizeChanged;
  Size? _lastReportedSize;
  Size? _pendingSize;
  var _callbackScheduled = false;

  @override
  void performLayout() {
    super.performLayout();
    if (size == _lastReportedSize) return;
    _lastReportedSize = size;
    _pendingSize = size;
    if (_callbackScheduled) return;
    _callbackScheduled = true;
    SchedulerBinding.instance.addPostFrameCallback((_) {
      _callbackScheduled = false;
      final reportedSize = _pendingSize;
      _pendingSize = null;
      if (!attached || reportedSize == null) return;
      onSizeChanged(reportedSize);
    });
  }
}

class _FlutterTrayScope extends InheritedWidget {
  const _FlutterTrayScope({
    required this.controller,
    required super.child,
  });

  final FlutterTrayController controller;

  @override
  bool updateShouldNotify(_FlutterTrayScope oldWidget) =>
      controller != oldWidget.controller;
}

Widget _buildDirectionalTransition({
  required Widget child,
  required Animation<double> animation,
  required bool incoming,
  required bool movingForward,
  required double distance,
  required Curve curve,
}) {
  final signedDistance = movingForward ? distance : -distance;
  final travel = Offset(0, signedDistance);
  final progress = incoming ? animation : ReverseAnimation(animation);
  final curvedProgress = CurvedAnimation(parent: progress, curve: curve);
  final position = Tween<Offset>(
    begin: incoming ? travel : Offset.zero,
    end: incoming ? Offset.zero : -travel,
  ).animate(curvedProgress);
  final opacityProgress = CurvedAnimation(
    parent: progress,
    curve: Interval(0, 0.8, curve: curve),
  );
  final opacity = Tween<double>(
    begin: incoming ? 0 : 1,
    end: incoming ? 1 : 0,
  ).animate(opacityProgress);

  return FadeTransition(
    opacity: opacity,
    child: MatrixTransition(
      animation: progress,
      onTransform: (_) {
        final offset = position.value;
        return Matrix4.translationValues(offset.dx, offset.dy, 0);
      },
      child: child,
    ),
  );
}
