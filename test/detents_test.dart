import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_tray/flutter_tray.dart';

void main() {
  const layout = FlutterTrayDetentLayout(
    viewportExtent: 800,
    contentExtent: 300,
  );

  test('typed detents resolve against content, pixels, and viewport', () {
    expect(
      const FlutterTrayDetent.content(fraction: 0.5).resolve(layout),
      150,
    );
    expect(const FlutterTrayDetent.pixels(240).resolve(layout), 240);
    expect(
      const FlutterTrayDetent.viewport(fraction: 0.5).resolve(layout),
      400,
    );
    expect(
      const FlutterTrayDetent.viewport(fraction: 2).resolve(layout),
      800,
    );
  });

  test('snap grids select nearest and velocity-directed detents', () {
    const collapsed = FlutterTrayDetent.pixels(200);
    const expanded = FlutterTrayDetent.pixels(500);
    const grid = FlutterTraySnapGrid.detents(
      detents: [expanded, collapsed],
    );

    expect(grid.selectDetent(layout, 260, 0), collapsed);
    expect(grid.selectDetent(layout, 260, 900), expanded);
    expect(grid.selectDetent(layout, 440, -900), collapsed);

    const stepless = FlutterTraySnapGrid.stepless(
      minimum: FlutterTrayDetent.pixels(100),
      maximum: FlutterTrayDetent.pixels(600),
    );
    expect(
      stepless.selectDetent(layout, 375, 0),
      const FlutterTrayDetent.pixels(375),
    );
  });

  testWidgets(
    'floating detents can be controlled and dragged from the handle',
    (
      tester,
    ) async {
      tester.view
        ..physicalSize = const Size(400, 800)
        ..devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final controller = FlutterTrayController();
      await tester.pumpWidget(
        MaterialApp(
          home: Builder(
            builder: (context) => Scaffold(
              body: TextButton(
                onPressed: () => showFlutterTray<void>(
                  context: context,
                  controller: controller,
                  presentation: FlutterTrayPresentation.floating,
                  detents: const FlutterTrayDetentConfiguration(
                    initialDetent: FlutterTrayDetent.pixels(200),
                    snapGrid: FlutterTraySnapGrid.detents(
                      detents: [
                        FlutterTrayDetent.pixels(200),
                        FlutterTrayDetent.pixels(400),
                      ],
                    ),
                  ),
                  builder: (_) => const SizedBox(
                    height: 520,
                    child: Center(child: Text('Detent content')),
                  ),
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
      expect(tester.getSize(surface).height, moreOrLessEquals(200));
      expect(controller.hasDetents, isTrue);
      expect(
        controller.currentDetent,
        const FlutterTrayDetent.pixels(200),
      );

      final animation = controller.animateToDetent(
        const FlutterTrayDetent.pixels(320),
      );
      await tester.pump();
      await tester.pumpAndSettle();
      await animation;
      expect(tester.getSize(surface).height, moreOrLessEquals(320));

      controller.jumpToDetent(const FlutterTrayDetent.pixels(200));
      await tester.pump();
      expect(tester.getSize(surface).height, moreOrLessEquals(200));

      await tester.drag(
        find.byKey(FlutterTrayKeys.floatingDragHandle),
        const Offset(0, -170),
      );
      await tester.pumpAndSettle();
      expect(tester.getSize(surface).height, moreOrLessEquals(400));
      expect(
        controller.currentDetent,
        const FlutterTrayDetent.pixels(400),
      );
    },
  );
}
