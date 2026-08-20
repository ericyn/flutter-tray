import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_tray/flutter_tray.dart';

void main() {
  const surfaceKey = ValueKey('surface');

  testWidgets('accepts arbitrary child widgets and custom surface chrome', (
    tester,
  ) async {
    await tester.pumpWidget(
      _TestApp(
        child: FlutterTray(
          backgroundColor: Colors.red,
          bottomActionBuilder: (_) => const Text('Action'),
          bottomActionWrapperBuilder: (_, child) => Padding(
            key: const ValueKey('action-wrapper'),
            padding: const EdgeInsets.all(12),
            child: child,
          ),
          child: const Column(
            mainAxisSize: MainAxisSize.min,
            children: [Icon(Icons.route), Text('Arbitrary content')],
          ),
        ),
      ),
    );

    expect(find.byIcon(Icons.route), findsOneWidget);
    expect(find.text('Arbitrary content'), findsOneWidget);
    expect(find.text('Action'), findsOneWidget);
    expect(find.byKey(const ValueKey('action-wrapper')), findsOneWidget);
    expect(
      tester.widget<Material>(find.byType(Material).last).color,
      Colors.red,
    );
  });

  testWidgets('offers an optional titled page and stationary action layout', (
    tester,
  ) async {
    await tester.pumpWidget(
      _TestApp(
        child: FlutterTray(
          bottomActionBuilder: (_) => const FilledButton(
            onPressed: null,
            child: Text('Continue'),
          ),
          bottomActionWrapperBuilder: (_, child) => FlutterTrayActionBar(
            key: const ValueKey('action-bar'),
            child: child,
          ),
          child: const FlutterTrayPage(
            title: Text('Choose a vehicle'),
            child: Text('Page content'),
          ),
        ),
      ),
    );

    expect(find.text('Choose a vehicle'), findsOneWidget);
    expect(find.text('Page content'), findsOneWidget);
    expect(find.text('Continue'), findsOneWidget);
    expect(find.byKey(const ValueKey('action-bar')), findsOneWidget);
    expect(
      tester.getTopLeft(find.text('Choose a vehicle')).dy,
      lessThan(tester.getTopLeft(find.text('Page content')).dy),
    );
    expect(
      tester.getTopLeft(find.text('Page content')).dy,
      lessThan(tester.getTopLeft(find.text('Continue')).dy),
    );
  });

  testWidgets('animates height when descendant content changes', (
    tester,
  ) async {
    var expanded = false;
    late StateSetter updateContent;

    await tester.pumpWidget(
      _TestApp(
        child: FlutterTray(
          surfaceBuilder: (_, child) =>
              KeyedSubtree(key: surfaceKey, child: child),
          child: StatefulBuilder(
            builder: (context, setState) {
              updateContent = setState;
              return SizedBox(height: expanded ? 300 : 120);
            },
          ),
        ),
      ),
    );
    await tester.pump();
    expect(tester.getSize(find.byKey(surfaceKey)).height, 120);

    updateContent(() => expanded = true);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 90));

    expect(
      tester.getSize(find.byKey(surfaceKey)).height,
      allOf(greaterThan(120), lessThan(300)),
    );

    await tester.pumpAndSettle();
    expect(tester.getSize(find.byKey(surfaceKey)).height, 300);
  });

  testWidgets('pushes and pops keyed pages while resizing from the bottom', (
    tester,
  ) async {
    final controller = FlutterTrayController();

    await tester.pumpWidget(
      _TestApp(
        child: FlutterTray(
          controller: controller,
          surfaceBuilder: (_, child) =>
              KeyedSubtree(key: surfaceKey, child: child),
          child: const SizedBox(height: 120, child: Text('Root')),
        ),
      ),
    );
    await tester.pump();
    final initialBottom = tester.getBottomLeft(find.byKey(surfaceKey)).dy;

    controller.push(
      key: const ValueKey('details'),
      builder: (_) => const SizedBox(height: 300, child: Text('Details')),
    );
    await tester.pump();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 90));

    expect(controller.canPop, isTrue);
    expect(find.text('Root'), findsOneWidget);
    expect(find.text('Details'), findsOneWidget);
    expect(
      tester.getSize(find.byKey(surfaceKey)).height,
      allOf(greaterThan(120), lessThan(300)),
    );
    expect(
      tester.getBottomLeft(find.byKey(surfaceKey)).dy,
      moreOrLessEquals(initialBottom),
    );

    await tester.pumpAndSettle();
    expect(find.text('Root'), findsNothing);
    expect(tester.getSize(find.byKey(surfaceKey)).height, 300);

    expect(controller.pop(), isTrue);
    await tester.pumpAndSettle();
    expect(controller.canPop, isFalse);
    expect(find.text('Root'), findsOneWidget);
    expect(find.text('Details'), findsNothing);
    expect(tester.getSize(find.byKey(surfaceKey)).height, 120);
  });

  testWidgets(
    'removes content and height motion when animations are disabled',
    (tester) async {
      var expanded = false;
      late StateSetter updateContent;

      await tester.pumpWidget(
        MediaQuery(
          data: const MediaQueryData(disableAnimations: true),
          child: _TestApp(
            child: FlutterTray(
              surfaceBuilder: (_, child) =>
                  KeyedSubtree(key: surfaceKey, child: child),
              child: StatefulBuilder(
                builder: (context, setState) {
                  updateContent = setState;
                  return SizedBox(height: expanded ? 300 : 120);
                },
              ),
            ),
          ),
        ),
      );

      updateContent(() => expanded = true);
      await tester.pump();

      expect(find.byType(AnimatedSize), findsNothing);
      expect(tester.getSize(find.byKey(surfaceKey)).height, 300);
    },
  );

  testWidgets('modal helper presents and returns arbitrary content', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => Scaffold(
            body: TextButton(
              onPressed: () => showFlutterTray<void>(
                context: context,
                builder: (_) =>
                    const SizedBox(height: 160, child: Text('Modal content')),
              ),
              child: const Text('Open'),
            ),
          ),
        ),
      ),
    );

    await tester.tap(find.text('Open'));
    await tester.pumpAndSettle();

    expect(find.text('Modal content'), findsOneWidget);
    expect(find.byType(FlutterTray), findsOneWidget);
    expect(find.byType(BackdropFilter), findsNothing);
    expect(find.byKey(FlutterTrayKeys.standardDragHandle), findsOneWidget);

    final bottomSheetTop = tester.getTopLeft(find.byType(BottomSheet)).dy;
    final trayTop = tester.getTopLeft(find.byType(FlutterTray)).dy;
    expect(trayTop, bottomSheetTop);
  });

  testWidgets('modal helper can opt into a full-screen barrier blur', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => Scaffold(
            body: TextButton(
              onPressed: () => showFlutterTray<void>(
                context: context,
                barrierBlurSigma: 14,
                builder: (_) => const SizedBox(height: 160),
              ),
              child: const Text('Open'),
            ),
          ),
        ),
      ),
    );

    await tester.tap(find.text('Open'));
    await tester.pumpAndSettle();

    expect(find.byType(BackdropFilter), findsOneWidget);
  });

  testWidgets('floating presentation is fully rounded and inset', (
    tester,
  ) async {
    tester.view
      ..physicalSize = const Size(400, 800)
      ..devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => Scaffold(
            body: TextButton(
              onPressed: () => showFlutterTray<void>(
                context: context,
                presentation: FlutterTrayPresentation.floating,
                builder: (_) =>
                    const SizedBox(height: 160, child: Text('Floating')),
              ),
              child: const Text('Open'),
            ),
          ),
        ),
      ),
    );

    await tester.tap(find.text('Open'));
    await tester.pumpAndSettle();

    final surface = find.byKey(FlutterTrayKeys.floatingSurface);
    final surfaceRect = tester.getRect(surface);
    final material = tester.widget<Material>(surface);
    expect(
      surfaceRect.left,
      FlutterTrayDefaults.floatingMargin.left,
    );
    expect(
      surfaceRect.right,
      400 - FlutterTrayDefaults.floatingMargin.right,
    );
    expect(
      surfaceRect.bottom,
      800 - FlutterTrayDefaults.floatingMargin.bottom,
    );
    expect(
      material.shape,
      const RoundedRectangleBorder(
        borderRadius: BorderRadius.all(Radius.circular(52)),
      ),
    );
    expect(
      find.byKey(FlutterTrayKeys.floatingDragHandle),
      findsOneWidget,
    );
  });

  testWidgets('floating margins, shape, surface, and handle are configurable', (
    tester,
  ) async {
    tester.view
      ..physicalSize = const Size(400, 800)
      ..devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    const margin = EdgeInsets.fromLTRB(20, 0, 24, 28);
    const shape = RoundedRectangleBorder(
      borderRadius: BorderRadius.all(Radius.circular(18)),
    );
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => Scaffold(
            body: TextButton(
              onPressed: () => showFlutterTray<void>(
                context: context,
                presentation: FlutterTrayPresentation.floating,
                floatingMargin: margin,
                shape: shape,
                backgroundColor: Colors.teal,
                showDragHandle: false,
                builder: (_) => const SizedBox(height: 160),
              ),
              child: const Text('Open'),
            ),
          ),
        ),
      ),
    );

    await tester.tap(find.text('Open'));
    await tester.pumpAndSettle();

    final surface = find.byKey(FlutterTrayKeys.floatingSurface);
    final surfaceRect = tester.getRect(surface);
    final material = tester.widget<Material>(surface);
    expect(surfaceRect.left, margin.left);
    expect(surfaceRect.right, 400 - margin.right);
    expect(surfaceRect.bottom, 800 - margin.bottom);
    expect(material.shape, shape);
    expect(material.color, Colors.teal);
    expect(
      find.byKey(FlutterTrayKeys.floatingDragHandle),
      findsNothing,
    );
  });

  testWidgets('floating sheet follows the keyboard with separate margins', (
    tester,
  ) async {
    tester.view
      ..physicalSize = const Size(400, 800)
      ..devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetViewInsets);

    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => Scaffold(
            body: TextButton(
              onPressed: () => showFlutterTray<void>(
                context: context,
                presentation: FlutterTrayPresentation.floating,
                builder: (_) => const SizedBox(height: 160),
              ),
              child: const Text('Open'),
            ),
          ),
        ),
      ),
    );

    await tester.tap(find.text('Open'));
    await tester.pumpAndSettle();
    tester.view.viewInsets = const FakeViewPadding(bottom: 300);
    await tester.pump();

    final surfaceRect = tester.getRect(
      find.byKey(FlutterTrayKeys.floatingSurface),
    );
    expect(
      surfaceRect.bottom,
      800 - 300 - FlutterTrayDefaults.floatingKeyboardMargin.bottom,
    );
  });
}

class _TestApp extends StatelessWidget {
  const _TestApp({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      home: Scaffold(
        body: Align(alignment: Alignment.bottomCenter, child: child),
      ),
    );
  }
}
