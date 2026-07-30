import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_tray/flutter_tray.dart';

void main() {
  test('keyboard dismissal behaviors are directional', () {
    const manual = FlutterTrayKeyboardDismissBehavior.manual();
    const anyDrag = FlutterTrayKeyboardDismissBehavior.onDrag();
    const down = FlutterTrayKeyboardDismissBehavior.onDragDown();
    const up = FlutterTrayKeyboardDismissBehavior.onDragUp();

    expect(manual.shouldDismiss(10), isFalse);
    expect(anyDrag.shouldDismiss(10), isTrue);
    expect(anyDrag.shouldDismiss(-10), isTrue);
    expect(down.shouldDismiss(10), isTrue);
    expect(down.shouldDismiss(-10), isFalse);
    expect(up.shouldDismiss(-10), isTrue);
    expect(up.shouldDismiss(10), isFalse);
  });

  testWidgets('page specs transition arbitrary pages and custom actions', (
    tester,
  ) async {
    await tester.pumpWidget(
      _TestApp(
        child: FlutterTray(
          primaryActionBuilder: (context) => _CustomAction(
            label: 'Next custom action',
            onTap: () => FlutterTray.of(context).pushPage(
              FlutterTrayPageSpec(
                key: const ValueKey('details'),
                builder: (_) => const SizedBox(
                  height: 220,
                  child: Text('Details page'),
                ),
                primaryActionBuilder: (detailsContext) => _CustomAction(
                  label: 'Back custom action',
                  onTap: () => FlutterTray.of(detailsContext).pop(),
                ),
              ),
            ),
          ),
          child: const SizedBox(height: 120, child: Text('Root page')),
        ),
      ),
    );

    expect(find.byType(FilledButton), findsNothing);
    await tester.tap(find.text('Next custom action'));
    await tester.pumpAndSettle();
    expect(find.text('Details page'), findsOneWidget);
    expect(find.text('Back custom action'), findsOneWidget);

    await tester.tap(find.text('Back custom action'));
    await tester.pumpAndSettle();
    expect(find.text('Root page'), findsOneWidget);
    expect(find.text('Next custom action'), findsOneWidget);
  });

  testWidgets('a root page spec owns content, action, and dismissal attempts', (
    tester,
  ) async {
    var allowDismissal = false;
    var dismissalAttempts = 0;

    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => Scaffold(
            body: TextButton(
              onPressed: () => showFlutterTray<void>(
                context: context,
                dismissPolicy: FlutterTrayDismissPolicy(
                  onDismissAttempt: (_) {
                    dismissalAttempts += 1;
                    return allowDismissal;
                  },
                ),
                page: FlutterTrayPageSpec(
                  builder: (_) => const SizedBox(
                    height: 160,
                    child: Text('Protected page'),
                  ),
                  primaryActionBuilder: (_) => const _CustomAction(
                    label: 'Custom action',
                  ),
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
    await tester.tapAt(const Offset(10, 10));
    await tester.pumpAndSettle();

    expect(dismissalAttempts, 1);
    expect(find.text('Protected page'), findsOneWidget);

    allowDismissal = true;
    await tester.tapAt(const Offset(10, 10));
    await tester.pumpAndSettle();

    expect(dismissalAttempts, 2);
    expect(find.text('Protected page'), findsNothing);
  });

  testWidgets('scaffold slots retain their visual order', (tester) async {
    await tester.pumpWidget(
      const _TestApp(
        child: FlutterTrayScaffold(
          topBar: SizedBox(height: 40, child: Text('Top slot')),
          body: SizedBox(height: 80, child: Text('Body slot')),
          bottomBar: SizedBox(height: 50, child: Text('Bottom slot')),
        ),
      ),
    );

    expect(
      tester.getTopLeft(find.text('Top slot')).dy,
      lessThan(tester.getTopLeft(find.text('Body slot')).dy),
    );
    expect(
      tester.getTopLeft(find.text('Body slot')).dy,
      lessThan(tester.getTopLeft(find.text('Bottom slot')).dy),
    );
  });

  testWidgets('keyboard-hidden action visibility preserves the action widget', (
    tester,
  ) async {
    await tester.pumpWidget(
      const _TestApp(
        child: FlutterTrayActionVisibilityRegion(
          visibility: FlutterTrayActionVisibility.keyboardHidden(),
          keyboardVisible: true,
          duration: Duration.zero,
          curve: Curves.linear,
          child: _CustomAction(label: 'Preserved action'),
        ),
      ),
    );
    await tester.pump();

    expect(find.text('Preserved action'), findsOneWidget);
    final opacity = tester.widget<Opacity>(
      find.ancestor(
        of: find.text('Preserved action'),
        matching: find.byType(Opacity),
      ),
    );
    expect(opacity.opacity, 0);
  });

  testWidgets('dragging a floating handle can dismiss the keyboard', (
    tester,
  ) async {
    final focusNode = FocusNode();
    addTearDown(focusNode.dispose);

    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => Scaffold(
            body: TextButton(
              onPressed: () => showFlutterTray<void>(
                context: context,
                presentation: FlutterTrayPresentation.floating,
                keyboardDismissBehavior:
                    const FlutterTrayDragDownKeyboardDismissBehavior(),
                builder: (_) => Padding(
                  padding: const EdgeInsets.all(32),
                  child: TextField(
                    autofocus: true,
                    focusNode: focusNode,
                  ),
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
    expect(focusNode.hasFocus, isTrue);

    await tester.drag(
      find.byKey(FlutterTrayKeys.floatingDragHandle),
      const Offset(0, 24),
    );
    await tester.pump();
    expect(focusNode.hasFocus, isFalse);
  });
}

class _CustomAction extends StatelessWidget {
  const _CustomAction({
    required this.label,
    this.onTap,
  });

  final String label;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: DecoratedBox(
          decoration: BoxDecoration(
            color: Theme.of(context).colorScheme.primaryContainer,
            borderRadius: BorderRadius.circular(18),
          ),
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Text(label, textAlign: TextAlign.center),
          ),
        ),
      ),
    );
  }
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
